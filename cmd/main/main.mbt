///|
/// MoonCSV 命令行演示：对一份内置的脏数据样本做清洗，
/// 打印清洗前、清洗后与改动报告。
/// 运行：在项目根目录执行 `moon run cmd/main`
/// 同一份样本也存放在 samples/messy.csv，方便对照。
fn main {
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
  println("===== 原始脏数据 =====")
  println(sample)
  let result = @mooncsv.clean_csv(sample)
  println("===== 清洗后 =====")
  println(result.csv)
  println("===== 报告 =====")
  println(@mooncsv.render_report(result.report))
}
