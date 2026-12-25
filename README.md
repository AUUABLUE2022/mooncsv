# MoonCSV

一个用 MoonBit 写的、可解释的 CSV 数据清洗库 + 命令行演示。

运营和产品同学从各种系统导出 CSV 时，经常遇到同一份数据里混着
`2026/01/02`、`03-01-2026`、`20260105` 几种日期写法，
夹着空行、重复行、字段前后空格，还有个别根本解析不了的日期
（比如 `2026/02/30` 或「待定」）。MoonCSV 把这种脏数据清洗成
统一格式：日期统一为 ISO、带千分位/货币符号/百分号/全角的数值
规范化为纯数字、NA/null 等缺失占位符统一为空；同时生成一份
改动报告（含每列的类型/完整率/唯一值画像），告诉你每一步改了什么。

核心原则：**不静默丢数据**。解析不了的日期只标记、原样保留，
由人决定怎么处理；只有整行空白和完全重复的行会被删除，
且删除数量都写进报告。

## 功能

- 解析 CSV：引号字段内含逗号/换行、双写引号 `""`、CRLF/LF、UTF-8 BOM
- 删除整行空白的行；每个单元格去掉首尾空白
- 删除完全重复的行（在日期统一之后判定，写法不同但内容相同的行也算重复；
  哈希集合判重，整体 O(n)，保持首次出现顺序）
- 日期列统一为 ISO 格式 `YYYY-MM-DD`，支持
  `YYYY/MM/DD`、`YYYY.MM.DD`、`DD-MM-YYYY`、`YYYYMMDD`、`YYYY-MM-DD`
  （含闰年等合法性校验）；带时间的 `YYYY/MM/DD HH:mm`、
  `YYYY-MM-DD HH:mm`（可带秒）统一为 `YYYY-MM-DD HH:mm`
- 日期列判定：表头含 `date` / `日期` / `时间`，或该列至少一半
  非空单元格能解析为日期
- 无表头模式：`clean_csv(text, has_header=false)` 时第一行也当数据，
  日期列靠多数可解析判定，标记报告列名用「列1、列2……」
- 数值列规范化：千分位逗号（`1,234.50` -> `1234.50`，分组不合法
  不认）、货币符号（`¥1,200` -> `1200`）、「元」后缀、百分号转
  小数（`85%` -> `0.85`，字符串移位不经浮点）、全角数字与标点、
  会计括号负数。只动带装饰的写法，普通数字与编号（`00123`、
  `199.00`）原样保留；数值列判定与日期列同理（表头暗示或多数可解析）
- 缺失值统一：`NA`/`N/A`/`null`/`None`/`nil`/`NaN`/`-`/`—`
  等无歧义占位符统一为空并计数；「无」「待定」等中文词可能带
  业务含义，不当缺失处理
- 改动报告：输入/输出行数、删空行数、删重复数、日期统一数、
  数值规范化数、缺失统一数，每个问题日期在原始文件中的行列位置，
  以及每列画像（推断类型 date/number/text/empty、完整率、唯一值数）；
  可渲染为纯文本或 Markdown（计数表 + 标记清单表 + 列画像表）

## 快速开始

需要 MoonBit 工具链（<https://www.moonbitlang.com/download>）。

```bash
# 运行演示（对内置脏数据样本清洗并打印报告）
moon run cmd/main

# 清洗自己的 CSV 文件（路径相对于当前目录）
moon run cmd/main -- samples/messy.csv
moon run cmd/main -- path/to/your.csv

# 写入输出文件 + Markdown 报告文件；无表头文件加 --no-header
moon run cmd/main -- samples/scores.csv -o cleaned.csv --report report.md
moon run cmd/main -- --no-header raw.csv -o cleaned.csv
moon run cmd/main -- --help

# 运行全部测试
moon test
```

无参数时清洗内置样本；带文件路径时读取该文件清洗，
`-o/--output` 把清洗结果写入文件，`--report` 把 Markdown 报告
写入文件，`--no-header` 进入无表头模式。
文件读不到或参数不合法时打印错误并以非零状态码退出。

演示样本与 `samples/messy.csv` 相同：10 行脏数据清洗为 7 行，
删空行 2、删重复 1、4 个日期统一为 ISO、2 个问题日期被标记保留。

第二份示例 `samples/orders.csv`（订单数据，含日期时间与
写法不同但内容相同的重复订单）的期望清洗结果在
`samples/orders.expected.csv`，测试会直接读这两个文件校验，
示例与实现不一致时测试失败。

第三份示例 `samples/scores.csv`（学生成绩：全角数字、百分号
完成率、NA/null 缺失、混合日期、学号前导零）实际运行结果：
8 行清洗为 6 行，删空行 1、删重复 1、3 个日期统一为 ISO、
6 个数值规范化、2 个缺失统一为空、2 个问题日期被标记保留；
期望结果在 `samples/scores.expected.csv`，同样由测试校验。

## API

```moonbit
// 一站式清洗：返回清洗后的 CSV 文本 + 报告
let result = @mooncsv.clean_csv(csv_text)
// 无表头文件：第一行也当数据
let result2 = @mooncsv.clean_csv(csv_text, has_header=false)
println(result.csv)
println(@mooncsv.render_report(result.report))
// 贴进文档/工单时用 Markdown 版
println(@mooncsv.render_report_markdown(result.report))

// 也可以单独使用各部件
let rows = @mooncsv.parse_csv(csv_text)   // 文本 -> 行列数组
let text = @mooncsv.to_csv(rows)          // 行列数组 -> 文本
let iso = @mooncsv.normalize_date("03-01-2026") // Some("2026-01-03")
let num = @mooncsv.normalize_number("¥1,200.50") // Some("1200.50")
let miss = @mooncsv.is_missing_value("NA")       // true
```

## 设计说明

完整版见 [docs/design.md](docs/design.md)，要点如下：

- **流水线顺序固定**：解析 -> 去空白 -> 缺失统一为空 -> 删空行 ->
  日期统一 -> 数值规范化 -> 按清洗后内容去重 -> 标记坏日期。
  先统一写法再去重，是为了识别「只是写法不同」的重复行
  （`2026/01/02` 与 `2026-01-02`、`¥1,200` 与 `1200`）。
- **不猜歧义日期**：`DD/MM/YYYY` 与 `MM/DD/YYYY` 无法区分，
  猜错比标记更糟，这类值会进入标记报告交给人判断。
- **标记位置指回原始文件**：内部行保留原始行号，
  删行之后仍能定位问题单元格。
- **零依赖、单文件库**（`mooncsv.mbt`）：只用标准库，
  去重用哈希集合（O(n)、保持顺序），方便逐行讲解。
- **数值只规范化带装饰的写法**：普通数字不碰，编号前导零和
  金额小数位不丢；百分号转小数用字符串移位，不经浮点无误差。

## 已知限制

- 默认第一行（第一个非空行）视为表头；无表头文件用 `has_header=false`
- 日期年份范围限定 1900–2099；时间只支持 24 小时制 HH:mm[:ss]，不支持时区与 AM/PM
- 数值列/日期列判定是启发式的（表头暗示或多数可解析），极端分布可能误判，报告列画像可复核

## 路线图

- [x] CLI 支持传入文件路径
- [x] CLI 支持输出路径参数（`-o`/`--report`/`--no-header`/`--help`）
- [x] 无表头模式
- [ ] 自定义日期列指定
- [x] 日期时间格式（如 `2026/01/02 13:45`）统一
- [x] 大数据量去重改哈希集合（O(n)，保持顺序）
- [ ] 补性能基准
- [x] 数字列规范化（千分位、货币符号、百分号、全角）
- [x] 缺失值占位符统一为空并计数
- [x] 列画像：类型推断、完整率、唯一值数进报告
- [ ] 编译为 wasm / JS 目标，在浏览器里直接清洗

## 更新日志

见 [CHANGELOG.md](CHANGELOG.md)。

## AI 辅助披露

本项目参加 MoonBit 线上开源黑客松。开发过程中使用了 AI 编程助手
辅助代码生成、测试编写与文档整理；选题、功能边界与设计取舍
（不静默丢数据、不猜歧义日期等）由参赛者决定，
参赛者对最终代码质量负责，并能解释主要技术选择。

## English Summary

MoonCSV is a small, explainable CSV cleaning library written in MoonBit,
built for the MoonBit online open-source hackathon. It parses quoted CSV,
removes empty and duplicate rows, trims whitespace, normalizes mixed date
formats (`YYYY/MM/DD`, `DD-MM-YYYY`, `YYYY.MM.DD`, `YYYYMMDD`, plus
datetimes like `YYYY/MM/DD HH:mm`) to ISO, normalizes decorated numbers
(thousands separators, currency symbols, percents, fullwidth digits)
while leaving plain numbers and IDs untouched, unifies missing-value
placeholders (`NA`/`null`/`None`) to empty, supports a no-header mode,
renders the change report (including per-column type/completeness/
unique-value profiles) as text or Markdown, and flags unparseable
dates in the report instead of silently deleting them. Zero third-party
dependencies; `moon run cmd/main -- samples/scores.csv -o cleaned.csv
--report report.md` to clean a file, `moon test` for the test suite
(43 tests). AI assistance was used during development
(see disclosure above); design decisions and final quality are the
entrant's responsibility.

## License

MIT
