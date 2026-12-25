///|
/// MoonCSV 命令行工具：清洗一份 CSV 并打印清洗后文本与改动报告。
///
/// 用法（在项目根目录执行）：
/// - `moon run cmd/main`：清洗内置的脏数据样本（演示模式）
/// - `moon run cmd/main -- <文件路径>`：读取并清洗指定 CSV 文件
/// - `moon run cmd/main -- --help`：查看全部选项
/// 文件读不到、参数不合法时打印错误并以非零状态码退出，不会静默失败。
async fn main {
  let args = @env.args()
  // args[0] 是程序本身，args[1] 起才是用户参数
  let mut input_path = ""
  let mut output_path = ""
  let mut report_path = ""
  let mut has_header = true
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "--help" || arg == "-h" {
      println(usage())
      return
    } else if arg == "--no-header" {
      has_header = false
      i += 1
    } else if arg == "-o" || arg == "--output" {
      if i + 1 >= args.length() {
        fail("选项 \{arg} 缺少输出文件路径。")
      }
      output_path = args[i + 1]
      i += 2
    } else if arg == "--report" {
      if i + 1 >= args.length() {
        fail("选项 --report 缺少报告文件路径。")
      }
      report_path = args[i + 1]
      i += 2
    } else if starts_with(arg, "-") && arg != "-" {
      fail("未知选项「\{arg}」。")
    } else if input_path != "" {
      fail("只能指定一个输入文件，已有「\{input_path}」，又收到「\{arg}」。")
    } else {
      input_path = arg
      i += 1
    }
  }
  let (label, content) = if input_path != "" {
    let text = try @fs.read_text(input_path) catch {
      _ => {
        println(
          "错误：无法读取文件「\{input_path}」，请确认路径存在且为 UTF-8 文本。",
        )
        @env.exit(1)
      }
    }
    (input_path, text)
  } else {
    ("内置样本", builtin_sample())
  }
  let result = @mooncsv.clean_csv(content, has_header~)
  if output_path == "" && report_path == "" {
    // 演示模式：原始、清洗后、报告都打印，方便对照
    println("===== 原始数据（\{label}）=====")
    println(content)
    println("===== 清洗后 =====")
    println(result.csv)
    println("===== 报告 =====")
    println(@mooncsv.render_report(result.report))
    return
  }
  if output_path != "" {
    write_or_fail(output_path, result.csv, "清洗结果")
    println("清洗结果已写入 \{output_path}")
  } else {
    println(result.csv)
  }
  if report_path != "" {
    write_or_fail(
      report_path,
      @mooncsv.render_report_markdown(result.report),
      "Markdown 报告",
    )
    println("Markdown 报告已写入 \{report_path}")
  }
  println(@mooncsv.render_report(result.report))
}

///|
fn usage() -> String {
  "MoonCSV —— 可解释的 CSV 数据清洗工具\n" +
  "\n" +
  "用法：moon run cmd/main -- [选项] [输入文件]\n" +
  "  无输入文件时清洗内置脏数据样本（演示模式）。\n" +
  "\n" +
  "选项：\n" +
  "  -h, --help          显示本帮助\n" +
  "      --no-header     无表头模式：第一行也当数据行\n" +
  "  -o, --output <路径> 把清洗后的 CSV 写入文件（默认打印到标准输出）\n" +
  "      --report <路径> 把 Markdown 版改动报告写入文件\n" +
  "\n" +
  "示例：\n" +
  "  moon run cmd/main -- samples/orders.csv\n" +
  "  moon run cmd/main -- samples/orders.csv -o cleaned.csv --report report.md\n" +
  "  moon run cmd/main -- --no-header raw.csv -o cleaned.csv"
}

///|
fn fail(message : String) -> Unit {
  println("错误：\{message}")
  println(usage())
  @env.exit(1)
}

///|
async fn write_or_fail(path : String, text : String, what : String) -> Unit {
  try @fs.write_text(path, text) catch {
    _ => {
      println("错误：无法把\{what}写入「\{path}」，请确认目录存在且可写。")
      @env.exit(1)
    }
  }
}

///|
fn starts_with(s : String, prefix : String) -> Bool {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let prefix_chars : Array[Char] = []
  for c in prefix {
    prefix_chars.push(c)
  }
  if prefix_chars.length() > chars.length() {
    return false
  }
  for i in 0..<prefix_chars.length() {
    if chars[i] != prefix_chars[i] {
      return false
    }
  }
  true
}

///|
/// 内置脏数据样本：无参数运行时用它演示。
/// 同一份样本也存放在 samples/messy.csv，方便对照两种运行方式。
fn builtin_sample() -> String {
  let sample =
    #|id,name,signup_date,city,note
    #|1,"Li, Wei",2026/01/02, Shenzhen ,first user
    #|2,Alice Chen,03-01-2026,Beijing,
    #|
    #|3,Bob,2026.01.04,Shanghai,"said ""hi"""
    #|1,"Li, Wei",2026-01-02,Shenzhen,first user
    #|4,Carol,20260105,Guangzhou,vip
    #|5,Dave,2026/02/30,Hangzhou,bad date
    #|6,Erin,待定,Chengdu,pending
    #|,, , ,
    #|7,Frank,2026-01-06,Nanjing,already iso
    #|
  sample
}
