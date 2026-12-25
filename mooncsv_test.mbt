// 黑盒测试：只通过公开 API 验证行为（moon test 运行）

///|
test "parse_csv: 引号字段含逗号与双写引号" {
  let rows = @mooncsv.parse_csv("name,note\n\"Li, Wei\",\"said \"\"hi\"\"\"\n")
  assert_eq(rows.length(), 2)
  assert_eq(rows[1][0], "Li, Wei")
  assert_eq(rows[1][1], "said \"hi\"")
}

///|
test "parse_csv: CRLF 与无结尾换行" {
  let rows = @mooncsv.parse_csv("a,b\r\n1,2")
  assert_eq(rows.length(), 2)
  assert_eq(rows[1][1], "2")
}

///|
test "normalize_date: 四种混合格式统一为 ISO" {
  assert_eq(@mooncsv.normalize_date("2026/01/02"), Some("2026-01-02"))
  assert_eq(@mooncsv.normalize_date("02-01-2026"), Some("2026-01-02"))
  assert_eq(@mooncsv.normalize_date("2026.01.02"), Some("2026-01-02"))
  assert_eq(@mooncsv.normalize_date("20260102"), Some("2026-01-02"))
  assert_eq(@mooncsv.normalize_date("2026-01-02"), Some("2026-01-02"))
  assert_eq(@mooncsv.normalize_date("2026/1/2"), Some("2026-01-02"))
}

///|
test "normalize_date: 不合法日期返回 None（含闰年校验）" {
  assert_eq(@mooncsv.normalize_date("2026/02/30"), None)
  assert_eq(@mooncsv.normalize_date("2026/13/01"), None)
  assert_eq(@mooncsv.normalize_date("2023/02/29"), None)
  assert_eq(@mooncsv.normalize_date("2024/02/29"), Some("2024-02-29"))
  assert_eq(@mooncsv.normalize_date("待定"), None)
  assert_eq(@mooncsv.normalize_date(""), None)
}

///|
test "clean_csv: 删空行、去空白、去重并计数" {
  let input = "id,name,signup_date\n" +
    "1, Alice ,2026/01/02\n" +
    "\n" +
    "2,Bob,03-01-2026\n" +
    "1,Alice,2026-01-02\n" +
    ",,\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(
    result.csv,
    "id,name,signup_date\n1,Alice,2026-01-02\n2,Bob,2026-01-03\n",
  )
  assert_eq(result.report.rows_in, 5)
  assert_eq(result.report.rows_out, 2)
  assert_eq(result.report.empty_rows_removed, 2)
  // Alice 两行日期写法不同、清洗后相同，所以算重复
  assert_eq(result.report.duplicates_removed, 1)
  assert_eq(result.report.dates_normalized, 2)
  assert_eq(result.report.flagged.length(), 0)
}

///|
test "clean_csv: 解析不了的日期被标记且原样保留" {
  let input = "id,signup_date\n" +
    "1,2026/01/02\n" +
    "2,2026/02/30\n" +
    "3,待定\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(
    result.csv,
    "id,signup_date\n1,2026-01-02\n2,2026/02/30\n3,待定\n",
  )
  assert_eq(result.report.rows_out, 3)
  assert_eq(result.report.flagged.length(), 2)
  assert_eq(result.report.flagged[0].row, 3)
  assert_eq(result.report.flagged[0].column, 2)
  assert_eq(result.report.flagged[0].column_name, "signup_date")
  assert_eq(result.report.flagged[0].value, "2026/02/30")
  assert_eq(result.report.flagged[1].row, 4)
  assert_eq(result.report.flagged[1].value, "待定")
}

///|
test "clean_csv: 表头不含 date 时靠多数可解析判定日期列" {
  let input = "id,when\n1,2026/01/02\n2,20260103\n3,unknown\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, "id,when\n1,2026-01-02\n2,2026-01-03\n3,unknown\n")
  assert_eq(result.report.dates_normalized, 2)
  assert_eq(result.report.flagged.length(), 1)
}

///|
test "clean_csv: 普通文本列不被误判为日期列" {
  let input = "id,note\n1,2026/01/02\n2,hello\n3,world\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, input)
  assert_eq(result.report.dates_normalized, 0)
  assert_eq(result.report.flagged.length(), 0)
}

///|
test "clean_csv: 中文日期表头" {
  let input = "编号,注册日期\n1,2026.01.02\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, "编号,注册日期\n1,2026-01-02\n")
}

///|
test "clean_csv: 空输入与只有表头" {
  let empty = @mooncsv.clean_csv("")
  assert_eq(empty.csv, "")
  assert_eq(empty.report.rows_out, 0)
  let header_only = @mooncsv.clean_csv("a,b\n")
  assert_eq(header_only.csv, "a,b\n")
  assert_eq(header_only.report.rows_in, 0)
}

///|
test "to_csv: 输出时正确加引号，与 parse_csv 互逆" {
  let rows = [["name", "note"], ["Li, Wei", "said \"hi\""]]
  let text = @mooncsv.to_csv(rows)
  assert_eq(text, "name,note\n\"Li, Wei\",\"said \"\"hi\"\"\"\n")
  let back = @mooncsv.parse_csv(text)
  assert_eq(back[1][0], "Li, Wei")
  assert_eq(back[1][1], "said \"hi\"")
}

///|
test "render_report: 报告文本包含计数与标记位置" {
  let result = @mooncsv.clean_csv("id,signup_date\n1,待定\n")
  let text = @mooncsv.render_report(result.report)
  assert_eq(
    text,
    "清洗报告\n" +
    "  输入数据行：1\n" +
    "  输出数据行：1\n" +
    "  删除空行：0\n" +
    "  删除重复行：0\n" +
    "  日期统一为 ISO：0 个单元格\n" +
    "  数值规范化：0 个单元格\n" +
    "  缺失值统一为空：0 个单元格\n" +
    "  标记的问题日期：1 个（原样保留，未删除）\n" +
    "    - 原始文件第 2 行，第 2 列（signup_date）：\"待定\"\n" +
    "  列画像（清洗后）：\n" +
    "    - id：类型 number，完整率 100%，唯一值 1，缺失 0\n" +
    "    - signup_date：类型 date，完整率 100%，唯一值 1，缺失 0\n",
  )
}

///|
test "clean_csv: 边界——全是空行时输出为空且计数正确" {
  let result = @mooncsv.clean_csv("\n\n,,\n   \n")
  assert_eq(result.csv, "")
  assert_eq(result.report.rows_in, 0)
  assert_eq(result.report.rows_out, 0)
  assert_eq(result.report.empty_rows_removed, 4)
  assert_eq(result.report.flagged.length(), 0)
}

///|
test "clean_csv: 边界——只有表头加空行" {
  let result = @mooncsv.clean_csv("a,b\n\n,,\n")
  assert_eq(result.csv, "a,b\n")
  assert_eq(result.report.rows_in, 2)
  assert_eq(result.report.rows_out, 0)
  assert_eq(result.report.empty_rows_removed, 2)
}

///|
test "clean_csv: 边界——单列数据去空白与去重" {
  let result = @mooncsv.clean_csv("name\n Alice \nBob\nAlice\n\n")
  assert_eq(result.csv, "name\nAlice\nBob\n")
  assert_eq(result.report.rows_in, 4)
  assert_eq(result.report.rows_out, 2)
  assert_eq(result.report.duplicates_removed, 1)
  assert_eq(result.report.empty_rows_removed, 1)
}

///|
test "clean_csv: 边界——单列日期列统一与标记" {
  let result = @mooncsv.clean_csv("signup_date\n2026/01/02\n待定\n")
  assert_eq(result.csv, "signup_date\n2026-01-02\n待定\n")
  assert_eq(result.report.dates_normalized, 1)
  assert_eq(result.report.flagged.length(), 1)
  assert_eq(result.report.flagged[0].row, 3)
  assert_eq(result.report.flagged[0].column, 1)
}

///|
test "clean_csv: 边界——表头前有空行时标记行号仍指回原始文件" {
  let result = @mooncsv.clean_csv("\n\nid,signup_date\n1,待定\n")
  assert_eq(result.csv, "id,signup_date\n1,待定\n")
  assert_eq(result.report.empty_rows_removed, 2)
  assert_eq(result.report.rows_in, 1)
  assert_eq(result.report.flagged.length(), 1)
  assert_eq(result.report.flagged[0].row, 4)
}

///|
test "parse_csv: 边界——空字符串与单个逗号" {
  assert_eq(@mooncsv.parse_csv("").length(), 0)
  let rows = @mooncsv.parse_csv(",")
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].length(), 2)
  assert_eq(rows[0][0], "")
  assert_eq(rows[0][1], "")
}

///|
test "normalize_date: 日期时间统一为 ISO 日期加时间" {
  assert_eq(
    @mooncsv.normalize_date("2026/01/02 13:45"),
    Some("2026-01-02 13:45"),
  )
  assert_eq(
    @mooncsv.normalize_date("2026-01-02 9:05"),
    Some("2026-01-02 09:05"),
  )
  assert_eq(
    @mooncsv.normalize_date("02-01-2026 23:59:58"),
    Some("2026-01-02 23:59:58"),
  )
  assert_eq(
    @mooncsv.normalize_date("20260102 00:00"),
    Some("2026-01-02 00:00"),
  )
}

///|
test "normalize_date: 时间不合法时整体返回 None" {
  assert_eq(@mooncsv.normalize_date("2026/01/02 24:00"), None)
  assert_eq(@mooncsv.normalize_date("2026/01/02 13:60"), None)
  assert_eq(@mooncsv.normalize_date("2026/01/02 13:45:61"), None)
  assert_eq(@mooncsv.normalize_date("2026/02/30 13:45"), None)
  assert_eq(@mooncsv.normalize_date("2026/01/02 下午"), None)
}

///|
test "clean_csv: 日期时间列清洗与坏时间标记" {
  let input = "id,created_at\n" +
    "1,2026/01/02 13:45\n" +
    "2,2026-01-03 25:00\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(
    result.csv,
    "id,created_at\n1,2026-01-02 13:45\n2,2026-01-03 25:00\n",
  )
  assert_eq(result.report.dates_normalized, 1)
  assert_eq(result.report.flagged.length(), 1)
  assert_eq(result.report.flagged[0].value, "2026-01-03 25:00")
}

///|
test "clean_csv: 无表头模式第一行也当数据" {
  let input = "1,Alice,2026/01/02\n2,Bob,03-01-2026\n1,Alice,2026-01-02\n"
  let result = @mooncsv.clean_csv(input, has_header=false)
  assert_eq(result.csv, "1,Alice,2026-01-02\n2,Bob,2026-01-03\n")
  assert_eq(result.report.rows_in, 3)
  assert_eq(result.report.rows_out, 2)
  assert_eq(result.report.duplicates_removed, 1)
  assert_eq(result.report.dates_normalized, 2)
}

///|
test "clean_csv: 无表头模式坏日期标记列名用列号" {
  let input = "1,2026/01/02\n2,待定\n3,20260104\n"
  let result = @mooncsv.clean_csv(input, has_header=false)
  assert_eq(result.csv, "1,2026-01-02\n2,待定\n3,2026-01-04\n")
  assert_eq(result.report.flagged.length(), 1)
  assert_eq(result.report.flagged[0].row, 2)
  assert_eq(result.report.flagged[0].column, 2)
  assert_eq(result.report.flagged[0].column_name, "列2")
}

///|
test "clean_csv: 无表头模式空输入与只有一行" {
  let empty = @mooncsv.clean_csv("", has_header=false)
  assert_eq(empty.csv, "")
  assert_eq(empty.report.rows_out, 0)
  let one = @mooncsv.clean_csv(" Alice ,2026/01/02\n", has_header=false)
  assert_eq(one.csv, "Alice,2026-01-02\n")
  assert_eq(one.report.rows_in, 1)
  assert_eq(one.report.rows_out, 1)
}

///|
test "render_report_markdown: 计数表与标记清单表" {
  let input = "id,signup_date\n1,2026/01/02\n2,待定\n\n1,2026-01-02\n"
  let result = @mooncsv.clean_csv(input)
  let text = @mooncsv.render_report_markdown(result.report)
  assert_eq(
    text,
    "## 清洗报告\n\n" +
    "| 指标 | 数量 |\n" +
    "| --- | ---: |\n" +
    "| 输入数据行 | 4 |\n" +
    "| 输出数据行 | 2 |\n" +
    "| 删除空行 | 1 |\n" +
    "| 删除重复行 | 1 |\n" +
    "| 日期统一为 ISO（单元格） | 1 |\n" +
    "| 数值规范化（单元格） | 0 |\n" +
    "| 缺失值统一为空（单元格） | 0 |\n" +
    "| 标记的问题日期（原样保留） | 1 |\n" +
    "\n### 标记的问题日期\n\n" +
    "| 原始行 | 列 | 列名 | 原值 |\n" +
    "| ---: | ---: | --- | --- |\n" +
    "| 3 | 2 | signup_date | 待定 |\n" +
    "\n### 列画像（清洗后）\n\n" +
    "| 列名 | 推断类型 | 完整率 | 唯一值 | 缺失 |\n" +
    "| --- | --- | ---: | ---: | ---: |\n" +
    "| id | number | 100% | 2 | 0 |\n" +
    "| signup_date | date | 100% | 2 | 0 |\n",
  )
}

///|
test "render_report_markdown: 无标记时不输出清单表，竖线被转义" {
  let clean = @mooncsv.clean_csv("id,signup_date\n1,2026/01/02\n")
  let text = @mooncsv.render_report_markdown(clean.report)
  assert_eq(
    text,
    "## 清洗报告\n\n" +
    "| 指标 | 数量 |\n" +
    "| --- | ---: |\n" +
    "| 输入数据行 | 1 |\n" +
    "| 输出数据行 | 1 |\n" +
    "| 删除空行 | 0 |\n" +
    "| 删除重复行 | 0 |\n" +
    "| 日期统一为 ISO（单元格） | 1 |\n" +
    "| 数值规范化（单元格） | 0 |\n" +
    "| 缺失值统一为空（单元格） | 0 |\n" +
    "| 标记的问题日期（原样保留） | 0 |\n" +
    "\n### 列画像（清洗后）\n\n" +
    "| 列名 | 推断类型 | 完整率 | 唯一值 | 缺失 |\n" +
    "| --- | --- | ---: | ---: | ---: |\n" +
    "| id | number | 100% | 1 | 0 |\n" +
    "| signup_date | date | 100% | 1 | 0 |\n",
  )
  // 原值里的竖线转义后不会破坏 Markdown 表格
  let weird = @mooncsv.clean_csv("id,signup_date\n1,a|b\n")
  let text2 = @mooncsv.render_report_markdown(weird.report)
  assert_eq(
    text2,
    "## 清洗报告\n\n" +
    "| 指标 | 数量 |\n" +
    "| --- | ---: |\n" +
    "| 输入数据行 | 1 |\n" +
    "| 输出数据行 | 1 |\n" +
    "| 删除空行 | 0 |\n" +
    "| 删除重复行 | 0 |\n" +
    "| 日期统一为 ISO（单元格） | 0 |\n" +
    "| 数值规范化（单元格） | 0 |\n" +
    "| 缺失值统一为空（单元格） | 0 |\n" +
    "| 标记的问题日期（原样保留） | 1 |\n" +
    "\n### 标记的问题日期\n\n" +
    "| 原始行 | 列 | 列名 | 原值 |\n" +
    "| ---: | ---: | --- | --- |\n" +
    "| 2 | 2 | signup_date | a\\|b |\n" +
    "\n### 列画像（清洗后）\n\n" +
    "| 列名 | 推断类型 | 完整率 | 唯一值 | 缺失 |\n" +
    "| --- | --- | ---: | ---: | ---: |\n" +
    "| id | number | 100% | 1 | 0 |\n" +
    "| signup_date | date | 100% | 1 | 0 |\n",
  )
}

///|
async test "samples/orders.csv: 清洗输出与期望文件一致" {
  // 直接读仓库里的示例文件校验，示例与实现不一致时测试会失败，
  // 避免文档示例悄悄过期。路径相对于项目根目录。
  let input = @fs.read_text("samples/orders.csv")
  let expected = @fs.read_text("samples/orders.expected.csv")
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, expected)
  assert_eq(result.report.rows_in, 9)
  assert_eq(result.report.rows_out, 6)
  assert_eq(result.report.empty_rows_removed, 2)
  assert_eq(result.report.duplicates_removed, 1)
  assert_eq(result.report.dates_normalized, 4)
  assert_eq(result.report.flagged.length(), 2)
  assert_eq(result.report.flagged[0].value, "2026/02/30")
  assert_eq(result.report.flagged[1].value, "待确认")
}

///|
test "clean_csv: 大量行去重保持顺序与计数" {
  // 1000 行唯一数据 + 同样 1000 行重复，验证哈希去重在量大时
  // 仍保持首次出现顺序、计数准确
  let sb = StringBuilder()
  sb.write_string("id,signup_date\n")
  for i in 0..<1000 {
    sb.write_string("\{i},2026/01/02\n")
  }
  for i in 0..<1000 {
    sb.write_string("\{i},2026-01-02\n")
  }
  let result = @mooncsv.clean_csv(sb.to_string())
  assert_eq(result.report.rows_in, 2000)
  assert_eq(result.report.rows_out, 1000)
  assert_eq(result.report.duplicates_removed, 1000)
  let rows = @mooncsv.parse_csv(result.csv)
  assert_eq(rows.length(), 1001)
  assert_eq(rows[1][0], "0")
  assert_eq(rows[1000][0], "999")
}

///|
test "normalize_number: 千分位、货币、百分号、全角" {
  assert_eq(@mooncsv.normalize_number("1,234.50"), Some("1234.50"))
  assert_eq(@mooncsv.normalize_number("¥1,200"), Some("1200"))
  assert_eq(@mooncsv.normalize_number("$59.90"), Some("59.90"))
  assert_eq(@mooncsv.normalize_number("1200元"), Some("1200"))
  assert_eq(@mooncsv.normalize_number("85%"), Some("0.85"))
  assert_eq(@mooncsv.normalize_number("85.5%"), Some("0.855"))
  assert_eq(@mooncsv.normalize_number("120%"), Some("1.2"))
  assert_eq(@mooncsv.normalize_number("100%"), Some("1"))
  assert_eq(@mooncsv.normalize_number("0.5%"), Some("0.005"))
  assert_eq(@mooncsv.normalize_number("９２"), Some("92"))
  assert_eq(@mooncsv.normalize_number("１，２００．５０"), Some("1200.50"))
  assert_eq(@mooncsv.normalize_number("(1,200)"), Some("-1200"))
  assert_eq(@mooncsv.normalize_number("-¥300"), Some("-300"))
  assert_eq(@mooncsv.normalize_number("199.00"), Some("199.00"))
}

///|
test "normalize_number: 不合法写法返回 None" {
  // 千分位分组不合法不猜
  assert_eq(@mooncsv.normalize_number("12,34"), None)
  assert_eq(@mooncsv.normalize_number("1,23,456"), None)
  assert_eq(@mooncsv.normalize_number("abc"), None)
  assert_eq(@mooncsv.normalize_number(""), None)
  assert_eq(@mooncsv.normalize_number("¥"), None)
  assert_eq(@mooncsv.normalize_number("1.2.3"), None)
  assert_eq(@mooncsv.normalize_number("12a"), None)
}

///|
test "clean_csv: 数值列规范化，编号与普通数字不动" {
  let input = "id,amount,完成率\n" +
    "00123,\"¥1,200.00\",85%\n" +
    "00456,199.00,９０％\n" +
    "00789,1200,0.75\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(
    result.csv,
    "id,amount,完成率\n00123,1200.00,0.85\n00456,199.00,0.9\n00789,1200,0.75\n",
  )
  assert_eq(result.report.numbers_normalized, 3)
}

///|
test "clean_csv: 数值写法不同但内容相同的行算重复" {
  let input = "item,price\n" +
    "apple,\"¥1,200\"\n" +
    "apple,1200\n" +
    "pear,\"¥800\"\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, "item,price\napple,1200\npear,800\n")
  assert_eq(result.report.duplicates_removed, 1)
  assert_eq(result.report.numbers_normalized, 2)
}

///|
test "clean_csv: 文本列里的货币写法不被误改" {
  let input = "id,note\n1,\"paid ¥100\"\n2,hello\n3,world\n"
  let result = @mooncsv.clean_csv(input)
  // 输出引号按需省略，但单元格内容未被改动
  assert_eq(result.csv, "id,note\n1,paid ¥100\n2,hello\n3,world\n")
  assert_eq(result.report.numbers_normalized, 0)
}

///|
test "is_missing_value: 只认无歧义占位符" {
  assert_eq(@mooncsv.is_missing_value("NA"), true)
  assert_eq(@mooncsv.is_missing_value(" n/a "), true)
  assert_eq(@mooncsv.is_missing_value("NULL"), true)
  assert_eq(@mooncsv.is_missing_value("None"), true)
  assert_eq(@mooncsv.is_missing_value("-"), true)
  assert_eq(@mooncsv.is_missing_value("—"), true)
  // 中文词可能带业务含义，不当缺失
  assert_eq(@mooncsv.is_missing_value("无"), false)
  assert_eq(@mooncsv.is_missing_value("待定"), false)
  assert_eq(@mooncsv.is_missing_value(""), false)
  assert_eq(@mooncsv.is_missing_value("0"), false)
}

///|
test "clean_csv: 缺失占位符统一为空，日期列不再误报" {
  let input = "id,signup_date,note\n" +
    "1,2026/01/02,ok\n" +
    "2,NA,null\n" +
    "3,—,None\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, "id,signup_date,note\n1,2026-01-02,ok\n2,,\n3,,\n")
  assert_eq(result.report.missing_normalized, 4)
  assert_eq(result.report.flagged.length(), 0)
}

///|
test "clean_csv: 整行占位符按空行删除，缺失写法不同算重复" {
  let input = "id,note\n1,NA\n1,\nNA,null\n2,无\n"
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, "id,note\n1,\n2,无\n")
  assert_eq(result.report.missing_normalized, 3)
  assert_eq(result.report.empty_rows_removed, 1)
  assert_eq(result.report.duplicates_removed, 1)
}

///|
test "clean_csv: 列画像推断类型、完整率与唯一值" {
  let input = "id,name,signup_date,amount,note\n" +
    "1,Alice,2026/01/02,\"¥100\",x\n" +
    "2,Bob,2026/01/03,200,\n" +
    "3,Alice,NA,200,y\n" +
    "4,,2026/01/05,,\n"
  let result = @mooncsv.clean_csv(input)
  let cols = result.report.columns
  assert_eq(cols.length(), 5)
  assert_eq(cols[0].inferred_type, "number")
  assert_eq(cols[0].unique_values, 4)
  assert_eq(cols[1].inferred_type, "text")
  assert_eq(cols[1].non_empty, 3)
  assert_eq(cols[1].missing, 1)
  assert_eq(cols[1].unique_values, 2)
  assert_eq(cols[1].completeness_percent, 75)
  assert_eq(cols[2].inferred_type, "date")
  assert_eq(cols[2].completeness_percent, 75)
  assert_eq(cols[3].inferred_type, "number")
  assert_eq(cols[3].unique_values, 2)
  assert_eq(cols[4].inferred_type, "text")
  assert_eq(cols[4].completeness_percent, 50)
}

///|
test "clean_csv: 列画像边界——空输入与只有表头" {
  let empty = @mooncsv.clean_csv("")
  assert_eq(empty.report.columns.length(), 0)
  let header_only = @mooncsv.clean_csv("a,b\n")
  assert_eq(header_only.report.columns.length(), 2)
  assert_eq(header_only.report.columns[0].inferred_type, "empty")
  assert_eq(header_only.report.columns[0].completeness_percent, 100)
  assert_eq(header_only.report.columns[0].missing, 0)
}

///|
async test "samples/scores.csv: 成绩样本清洗输出与期望文件一致" {
  // 综合样本：全角数字、百分号、NA/null 缺失、混合日期、
  // 写法不同但内容相同的重复行、问题日期标记，一次全覆盖
  let input = @fs.read_text("samples/scores.csv")
  let expected = @fs.read_text("samples/scores.expected.csv")
  let result = @mooncsv.clean_csv(input)
  assert_eq(result.csv, expected)
  assert_eq(result.report.rows_in, 8)
  assert_eq(result.report.rows_out, 6)
  assert_eq(result.report.empty_rows_removed, 1)
  assert_eq(result.report.duplicates_removed, 1)
  assert_eq(result.report.dates_normalized, 3)
  assert_eq(result.report.numbers_normalized, 6)
  assert_eq(result.report.missing_normalized, 2)
  assert_eq(result.report.flagged.length(), 2)
  // 学号前导零保留；成绩列完整率 5/6
  assert_eq(result.report.columns[0].unique_values, 6)
  assert_eq(result.report.columns[3].inferred_type, "number")
  assert_eq(result.report.columns[3].completeness_percent, 83)
  assert_eq(result.report.columns[5].inferred_type, "date")
}
