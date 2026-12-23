// MoonCSV —— 一个可解释的 CSV 数据清洗库（MoonBit 实现）
//
// 设计原则（参赛者需要能向评委讲清的三件事）：
// 1. 不静默丢数据：解析不了的日期只标记（flagged），原样保留在输出里，
//    由人决定怎么处理；只有"整行空白"和"完全重复"两种行会被删除，
//    且删除数量都写进报告。
// 2. 规则可预测：清洗流水线固定为
//    解析 -> 去空白 -> 删空行 -> 日期统一为 ISO -> 按清洗后内容去重 -> 标记坏日期。
//    先统一日期再去重，是为了让 "2026/01/02" 和 "2026-01-02" 这种
//    只是写法不同的同一行也能被识别为重复。
// 3. 零依赖、单文件：只用 MoonBit 标准库，方便逐行讲解和移植。

///|
/// 一个被标记的问题单元格：日期列里解析不了的非空值。
/// row 是原始文件中的行号（表头通常是第 1 行），column 从 1 开始数。
pub struct FlaggedCell {
  row : Int32
  column : Int32
  column_name : String
  value : String
}

///|
/// 清洗报告：每一次改动都有计数，方便人工复核。
pub struct Report {
  rows_in : Int32 // 输入数据行数（不含表头，含空行与重复行）
  rows_out : Int32 // 输出数据行数（不含表头）
  empty_rows_removed : Int32
  duplicates_removed : Int32
  dates_normalized : Int32 // 被改写为 ISO 格式的日期单元格数
  flagged : Array[FlaggedCell]
}

///|
/// clean_csv 的返回值：清洗后的 CSV 文本 + 报告。
pub struct CleanResult {
  csv : String
  report : Report
}

// 内部行表示：保留原始行号，这样删行之后标记问题单元格时
// 仍能指回原始文件的位置。

///|
priv struct Row {
  number : Int32
  cells : Array[String]
}

// ---------- 基础字符串工具 ----------

///|
fn chars_of(s : String) -> Array[Char] {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  chars
}

///|
fn string_of(chars : Array[Char]) -> String {
  let sb = StringBuilder()
  for c in chars {
    sb.write_char(c)
  }
  sb.to_string()
}

///|
/// 去掉首尾空白。清洗时对每个单元格都做 trim：
/// 导出数据里字段前后的空格几乎都是噪声，统一去掉能让去重更可靠。
fn trim(s : String) -> String {
  let chars = chars_of(s)
  let mut start = 0
  let mut end = chars.length()
  while start < end && chars[start].is_whitespace() {
    start += 1
  }
  while end > start && chars[end - 1].is_whitespace() {
    end -= 1
  }
  let kept : Array[Char] = []
  for i in start..<end {
    kept.push(chars[i])
  }
  string_of(kept)
}

///|
fn lower_ascii(s : String) -> String {
  let out : Array[Char] = []
  for c in s {
    if 'A' <= c && c <= 'Z' {
      // 已确认在 A-Z 范围内，+32 即对应小写字母
      out.push((c.to_int() + 32).unsafe_to_char())
    } else {
      out.push(c)
    }
  }
  string_of(out)
}

///|
/// 子串查找（朴素算法）。表头很短，不需要 KMP 这类优化，
/// 简单实现更容易讲清。
fn contains_sub(haystack : String, needle : String) -> Bool {
  let h = chars_of(haystack)
  let n = chars_of(needle)
  if n.length() == 0 {
    return true
  }
  if n.length() > h.length() {
    return false
  }
  for start in 0..<=(h.length() - n.length()) {
    let mut matched = true
    for i in 0..<n.length() {
      if h[start + i] != n[i] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

// ---------- CSV 解析与输出 ----------

///|
/// 解析 CSV 文本为行列数组。
/// 支持：引号字段内含逗号、换行；双写引号 "" 表示一个引号字符；
/// CRLF 与 LF 两种换行；文件开头的 UTF-8 BOM。
/// 引号只在字段开头（忽略前导空格）时才有特殊含义，
/// 字段中间的引号按普通字符处理，这是最常见的宽容解析方式。
pub fn parse_csv(input : String) -> Array[Array[String]] {
  let chars = chars_of(input)
  let rows : Array[Array[String]] = []
  let mut row : Array[String] = []
  let mut field : Array[Char] = []
  let mut in_quotes = false
  let mut i = 0
  // 跳过 BOM
  if chars.length() > 0 && chars[0] == '\u{FEFF}' {
    i = 1
  }
  while i < chars.length() {
    let c = chars[i]
    if in_quotes {
      if c == '"' {
        if i + 1 < chars.length() && chars[i + 1] == '"' {
          field.push('"')
          i += 2
        } else {
          in_quotes = false
          i += 1
        }
      } else {
        field.push(c)
        i += 1
      }
    } else if c == '"' && is_all_whitespace(field) {
      // 字段开头（前面只有空格）的引号：进入引号模式，丢弃前导空格
      field = []
      in_quotes = true
      i += 1
    } else if c == ',' {
      row.push(string_of(field))
      field = []
      i += 1
    } else if c == '\n' {
      row.push(string_of(field))
      field = []
      rows.push(row)
      row = []
      i += 1
    } else if c == '\r' {
      // CRLF 时 \r 只是陪衬，跳过即可；单独的 \r 当作换行
      if i + 1 < chars.length() && chars[i + 1] == '\n' {
        i += 1
      } else {
        row.push(string_of(field))
        field = []
        rows.push(row)
        row = []
        i += 1
      }
    } else {
      field.push(c)
      i += 1
    }
  }
  // 文件不以换行结尾时，最后一行还留在缓冲区里
  if field.length() > 0 || row.length() > 0 {
    row.push(string_of(field))
    rows.push(row)
  }
  rows
}

///|
fn is_all_whitespace(chars : Array[Char]) -> Bool {
  for c in chars {
    if !c.is_whitespace() {
      return false
    }
  }
  true
}

///|
/// 把行列数组写回 CSV 文本。含逗号、引号或换行的字段会加引号，
/// 字段内的引号双写——与 parse_csv 互为逆操作。
pub fn to_csv(rows : Array[Array[String]]) -> String {
  let sb = StringBuilder()
  for r in 0..<rows.length() {
    let row = rows[r]
    for c in 0..<row.length() {
      if c > 0 {
        sb.write_char(',')
      }
      sb.write_string(escape_field(row[c]))
    }
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
fn escape_field(s : String) -> String {
  let mut needs_quotes = false
  for c in s {
    if c == ',' || c == '"' || c == '\n' || c == '\r' {
      needs_quotes = true
      break
    }
  }
  if !needs_quotes {
    return s
  }
  let sb = StringBuilder()
  sb.write_char('"')
  for c in s {
    if c == '"' {
      sb.write_string("\"\"")
    } else {
      sb.write_char(c)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

// ---------- 日期识别与统一 ----------

///|
fn is_digit(c : Char) -> Bool {
  '0' <= c && c <= '9'
}

///|
/// 纯数字字符串转整数；含非数字字符或为空时返回 None。
fn parse_uint(s : String) -> Int32? {
  if s == "" {
    return None
  }
  let mut value = 0
  for c in s {
    if !is_digit(c) {
      return None
    }
    value = value * 10 + (c.to_int() - '0'.to_int())
  }
  Some(value)
}

///|
fn is_leap_year(year : Int32) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
fn is_valid_date(year : Int32, month : Int32, day : Int32) -> Bool {
  year >= 1900 &&
  year <= 2099 &&
  month >= 1 &&
  month <= 12 &&
  day >= 1 &&
  day <= days_in_month(year, month)
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn format_iso(year : Int32, month : Int32, day : Int32) -> String {
  "\{year}-\{pad2(month)}-\{pad2(day)}"
}

///|
/// 按分隔符切分；分隔符不存在时返回单元素数组。
fn split_by(s : String, sep : Char) -> Array[String] {
  let parts : Array[String] = []
  let mut current : Array[Char] = []
  for c in s {
    if c == sep {
      parts.push(string_of(current))
      current = []
    } else {
      current.push(c)
    }
  }
  parts.push(string_of(current))
  parts
}

///|
/// 把常见日期写法统一为 ISO 格式 YYYY-MM-DD；解析不了返回 None。
/// 支持：YYYY/MM/DD、YYYY.MM.DD、YYYY-MM-DD（已是 ISO）、
/// DD-MM-YYYY、YYYYMMDD。月份和日期允许一位数（如 2026/1/2）。
/// 也支持带时间的写法：日期后跟空格与 HH:mm（或 HH:mm:ss），
/// 如 "2026/01/02 13:45" 统一为 "2026-01-02 13:45"；
/// 时间部分做范围校验（时 0-23、分/秒 0-59），不合法整体返回 None。
/// 不支持 DD/MM/YYYY 这类与 MM/DD/YYYY 无法区分的写法——
/// 猜错比标记更糟，这类值会进 flagged 报告交给人判断。
/// 日期合法性会校验，包括闰年（如 2023/02/29 不合法）。
pub fn normalize_date(raw : String) -> String? {
  let s = trim(raw)
  // 带时间的写法：空格分隔日期与时间两部分，分别校验后拼回
  let space_parts : Array[String] = []
  for part in split_by(s, ' ') {
    if part != "" {
      space_parts.push(part)
    }
  }
  if space_parts.length() == 2 {
    match (normalize_date(space_parts[0]), normalize_time(space_parts[1])) {
      (Some(date), Some(time)) => return Some("\{date} \{time}")
      _ => return None
    }
  } else if space_parts.length() > 2 {
    return None
  }
  let chars = chars_of(s)
  // YYYYMMDD：恰好 8 位数字
  if chars.length() == 8 {
    match parse_uint(s) {
      Some(_) => {
        let year = parse_uint(substring(s, 0, 4)).unwrap()
        let month = parse_uint(substring(s, 4, 6)).unwrap()
        let day = parse_uint(substring(s, 6, 8)).unwrap()
        if is_valid_date(year, month, day) {
          return Some(format_iso(year, month, day))
        } else {
          return None
        }
      }
      None => ()
    }
  }
  // 带分隔符的三种写法
  for sep in ['/', '.', '-'] {
    let parts = split_by(s, sep)
    if parts.length() == 3 {
      let a = parse_uint(parts[0])
      let b = parse_uint(parts[1])
      let c = parse_uint(parts[2])
      match (a, b, c) {
        (Some(x), Some(y), Some(z)) =>
          if parts[0].length() == 4 {
            // 年在前：YYYY<sep>MM<sep>DD
            if is_valid_date(x, y, z) {
              return Some(format_iso(x, y, z))
            } else {
              return None
            }
          } else if sep == '-' && parts[2].length() == 4 {
            // 日在前只认 DD-MM-YYYY（见函数注释）
            if is_valid_date(z, y, x) {
              return Some(format_iso(z, y, x))
            } else {
              return None
            }
          } else {
            return None
          }
        _ => return None
      }
    }
  }
  None
}

///|
/// 校验并统一时间部分：HH:mm 或 HH:mm:ss，时/分/秒补零到两位。
/// 小时允许一位数（如 9:05）；范围不合法返回 None。
fn normalize_time(raw : String) -> String? {
  let parts = split_by(raw, ':')
  if parts.length() != 2 && parts.length() != 3 {
    return None
  }
  let hour = parse_uint(parts[0])
  let minute = parse_uint(parts[1])
  let second = if parts.length() == 3 { parse_uint(parts[2]) } else { Some(0) }
  match (hour, minute, second) {
    (Some(h), Some(m), Some(sec)) =>
      if h <= 23 && m <= 59 && sec <= 59 {
        if parts.length() == 3 {
          Some("\{pad2(h)}:\{pad2(m)}:\{pad2(sec)}")
        } else {
          Some("\{pad2(h)}:\{pad2(m)}")
        }
      } else {
        None
      }
    _ => None
  }
}

///|
fn substring(s : String, start : Int32, end : Int32) -> String {
  let chars = chars_of(s)
  let kept : Array[Char] = []
  for i in start..<end {
    if i < chars.length() {
      kept.push(chars[i])
    }
  }
  string_of(kept)
}

///|
/// 表头是否暗示这一列是日期：含 date（不分大小写）或中文的日期/时间。
fn header_looks_like_date(header : String) -> Bool {
  contains_sub(lower_ascii(header), "date") ||
  contains_sub(header, "日期") ||
  contains_sub(header, "时间")
}

// ---------- 清洗流水线 ----------

///|
fn is_empty_row(cells : Array[String]) -> Bool {
  for cell in cells {
    if trim(cell) != "" {
      return false
    }
  }
  true
}

///|
/// 清洗一份 CSV 文本，返回清洗结果与改动报告。
/// 默认第一个非空行视为表头；传 `has_header=false` 进入无表头模式，
/// 第一行也当数据行处理，输出不带表头，标记报告中的列名用
/// 「列1、列2……」代替。日期列的判定：表头暗示是日期，
/// 或该列非空单元格中至少一半能解析为日期——这样没有规范表头
/// 的导出文件也能处理，同时普通文本列不会被误伤。
/// 无表头模式下没有表头可暗示，完全靠多数可解析判定日期列。
pub fn clean_csv(input : String, has_header~ : Bool = true) -> CleanResult {
  let parsed = parse_csv(input)
  // 找第一个非空行（有表头时它是表头）；它之前的空行计入删除数
  let mut header_index = -1
  let mut empty_removed = 0
  for i in 0..<parsed.length() {
    if is_empty_row(parsed[i]) {
      empty_removed += 1
    } else {
      header_index = i
      break
    }
  }
  if header_index < 0 {
    return {
      csv: "",
      report: {
        rows_in: 0,
        rows_out: 0,
        empty_rows_removed: empty_removed,
        duplicates_removed: 0,
        dates_normalized: 0,
        flagged: [],
      },
    }
  }
  // 列名：有表头时用表头文本；无表头时按最大行宽生成「列1、列2……」，
  // 只用于标记报告定位，不出现在输出里
  let header : Array[String] = []
  if has_header {
    for cell in parsed[header_index] {
      header.push(trim(cell))
    }
  } else {
    let mut width = 0
    for i in header_index..<parsed.length() {
      if parsed[i].length() > width {
        width = parsed[i].length()
      }
    }
    for col in 0..<width {
      header.push("列\{col + 1}")
    }
  }
  // 数据行：trim 后删空行，保留原始行号。
  // 有表头时从表头下一行开始；无表头时第一行也是数据
  let data_start = if has_header { header_index + 1 } else { header_index }
  let rows_in = parsed.length() - data_start
  let rows : Array[Row] = []
  for i in data_start..<parsed.length() {
    let cells : Array[String] = []
    for cell in parsed[i] {
      cells.push(trim(cell))
    }
    if is_empty_row(cells) {
      empty_removed += 1
    } else {
      rows.push({ number: i + 1, cells, })
    }
  }
  // 判定日期列
  let date_columns : Array[Bool] = []
  for col in 0..<header.length() {
    if header_looks_like_date(header[col]) {
      date_columns.push(true)
    } else {
      let mut non_empty = 0
      let mut parseable = 0
      for row in rows {
        if col < row.cells.length() && row.cells[col] != "" {
          non_empty += 1
          match normalize_date(row.cells[col]) {
            Some(_) => parseable += 1
            None => ()
          }
        }
      }
      date_columns.push(parseable > 0 && parseable * 2 >= non_empty)
    }
  }
  // 统一日期格式；解析不了的先原样保留，去重后再标记
  let mut dates_normalized = 0
  for row in rows {
    for col in 0..<header.length() {
      if date_columns[col] && col < row.cells.length() && row.cells[col] != "" {
        match normalize_date(row.cells[col]) {
          Some(iso) =>
            if iso != row.cells[col] {
              row.cells[col] = iso
              dates_normalized += 1
            }
          None => ()
        }
      }
    }
  }
  // 去重：以清洗后的整行内容为键，用哈希集合判重，整体 O(n)。
  // 集合只用来回答「见过没有」，输出仍按输入顺序逐行保留首次出现，
  // 所以语义与顺序和线性查找版完全一致，只是大数据量时快得多。
  let seen : @hashset.HashSet[String] = HashSet([], capacity=rows.length())
  let kept : Array[Row] = []
  let mut duplicates_removed = 0
  for row in rows {
    let key = join_cells(row.cells)
    if seen.contains(key) {
      duplicates_removed += 1
    } else {
      seen.insert(key)
      kept.push(row)
    }
  }
  // 标记坏日期：只标记最终保留下来的行，位置指回原始文件
  let flagged : Array[FlaggedCell] = []
  for row in kept {
    for col in 0..<header.length() {
      if date_columns[col] && col < row.cells.length() && row.cells[col] != "" {
        match normalize_date(row.cells[col]) {
          Some(_) => ()
          None =>
            flagged.push({
              row: row.number,
              column: col + 1,
              column_name: header[col],
              value: row.cells[col],
            })
        }
      }
    }
  }
  let out_rows : Array[Array[String]] = []
  if has_header {
    out_rows.push(header)
  }
  for row in kept {
    out_rows.push(row.cells)
  }
  {
    csv: to_csv(out_rows),
    report: {
      rows_in,
      rows_out: kept.length(),
      empty_rows_removed: empty_removed,
      duplicates_removed,
      dates_normalized,
      flagged,
    },
  }
}

///|
fn join_cells(cells : Array[String]) -> String {
  // 用控制字符作分隔，避免 ["a,b"] 与 ["a", "b"] 撞键
  let sb = StringBuilder()
  for i in 0..<cells.length() {
    if i > 0 {
      sb.write_char('\u{1}')
    }
    sb.write_string(cells[i])
  }
  sb.to_string()
}

///|
/// 把报告渲染成给人看的中文文本（CLI 与 README 示例共用）。
pub fn render_report(report : Report) -> String {
  let sb = StringBuilder()
  sb.write_string("清洗报告\n")
  sb.write_string("  输入数据行：\{report.rows_in}\n")
  sb.write_string("  输出数据行：\{report.rows_out}\n")
  sb.write_string("  删除空行：\{report.empty_rows_removed}\n")
  sb.write_string("  删除重复行：\{report.duplicates_removed}\n")
  sb.write_string(
    "  日期统一为 ISO：\{report.dates_normalized} 个单元格\n",
  )
  sb.write_string(
    "  标记的问题日期：\{report.flagged.length()} 个（原样保留，未删除）\n",
  )
  for cell in report.flagged {
    sb.write_string(
      "    - 原始文件第 \{cell.row} 行，第 \{cell.column} 列（\{cell.column_name}）：\"\{cell.value}\"\n",
    )
  }
  sb.to_string()
}

///|
/// 把报告渲染成 Markdown（计数表 + 标记清单表），
/// 方便贴进文档、工单或 PR 描述。数据与 render_report 同源。
/// 单元格里的竖线会被转义，避免破坏表格结构。
pub fn render_report_markdown(report : Report) -> String {
  let sb = StringBuilder()
  sb.write_string("## 清洗报告\n\n")
  sb.write_string("| 指标 | 数量 |\n")
  sb.write_string("| --- | ---: |\n")
  sb.write_string("| 输入数据行 | \{report.rows_in} |\n")
  sb.write_string("| 输出数据行 | \{report.rows_out} |\n")
  sb.write_string("| 删除空行 | \{report.empty_rows_removed} |\n")
  sb.write_string("| 删除重复行 | \{report.duplicates_removed} |\n")
  sb.write_string("| 日期统一为 ISO（单元格） | \{report.dates_normalized} |\n")
  sb.write_string(
    "| 标记的问题日期（原样保留） | \{report.flagged.length()} |\n",
  )
  if report.flagged.length() > 0 {
    sb.write_string("\n### 标记的问题日期\n\n")
    sb.write_string("| 原始行 | 列 | 列名 | 原值 |\n")
    sb.write_string("| ---: | ---: | --- | --- |\n")
    for cell in report.flagged {
      sb.write_string(
        "| \{cell.row} | \{cell.column} | \{escape_markdown_cell(cell.column_name)} | \{escape_markdown_cell(cell.value)} |\n",
      )
    }
  }
  sb.to_string()
}

///|
fn escape_markdown_cell(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    if c == '|' {
      sb.write_string("\\|")
    } else if c == '\n' {
      sb.write_string("<br>")
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}
