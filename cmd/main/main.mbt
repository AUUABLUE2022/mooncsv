///|
/// MoonCSV 命令行工具：清洗一份 CSV 并打印清洗后文本与改动报告。
///
/// 用法（在项目根目录执行）：
/// - `moon run cmd/main`：清洗内置的脏数据样本（演示模式）
/// - `moon run cmd/main -- <文件路径>`：读取并清洗指定 CSV 文件，
///   例如 `moon run cmd/main -- samples/messy.csv`
/// 文件读不到时打印错误并以非零状态码退出，不会静默失败。
async fn main {
  let args = @env.args()
  // args[0] 是程序本身，args[1] 起才是用户参数
  let (label, content) = if args.length() >= 2 {
    let path = args[1]
    let text = try @fs.read_text(path) catch {
      _ => {
        println("错误：无法读取文件「\{path}」，请确认路径存在且为 UTF-8 文本。")
        @env.exit(1)
      }
    }
    (path, text)
  } else {
    ("内置样本", builtin_sample())
  }
  println("===== 原始数据（\{label}）=====")
  println(content)
  let result = @mooncsv.clean_csv(content)
  println("===== 清洗后 =====")
  println(result.csv)
  println("===== 报告 =====")
  println(@mooncsv.render_report(result.report))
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
