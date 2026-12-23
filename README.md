# MoonCSV

一个用 MoonBit 写的、可解释的 CSV 数据清洗库 + 命令行演示。

运营和产品同学从各种系统导出 CSV 时，经常遇到同一份数据里混着
`2026/01/02`、`03-01-2026`、`20260105` 几种日期写法，
夹着空行、重复行、字段前后空格，还有个别根本解析不了的日期
（比如 `2026/02/30` 或「待定」）。MoonCSV 把这种脏数据清洗成
统一格式，并生成一份改动报告，告诉你每一步改了什么。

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
- 改动报告：输入/输出行数、删空行数、删重复数、日期统一数，
  以及每个问题日期在原始文件中的行列位置；
  可渲染为纯文本或 Markdown（计数表 + 标记清单表）

## 快速开始

需要 MoonBit 工具链（<https://www.moonbitlang.com/download>）。

```bash
# 运行演示（对内置脏数据样本清洗并打印报告）
moon run cmd/main

# 清洗自己的 CSV 文件（路径相对于当前目录）
moon run cmd/main -- samples/messy.csv
moon run cmd/main -- path/to/your.csv

# 运行全部测试
moon test
```

无参数时清洗内置样本；带文件路径时读取该文件清洗，
文件读不到会打印错误并以非零状态码退出。

演示样本与 `samples/messy.csv` 相同：10 行脏数据清洗为 7 行，
删空行 2、删重复 1、4 个日期统一为 ISO、2 个问题日期被标记保留。

第二份示例 `samples/orders.csv`（订单数据，含日期时间与
写法不同但内容相同的重复订单）的期望清洗结果在
`samples/orders.expected.csv`，测试会直接读这两个文件校验，
示例与实现不一致时测试失败。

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
```

## 设计说明

完整版见 [docs/design.md](docs/design.md)，要点如下：

- **流水线顺序固定**：解析 -> 去空白 -> 删空行 -> 日期统一 ->
  按清洗后内容去重 -> 标记坏日期。先统一日期再去重，
  是为了识别「只是日期写法不同」的重复行。
- **不猜歧义日期**：`DD/MM/YYYY` 与 `MM/DD/YYYY` 无法区分，
  猜错比标记更糟，这类值会进入标记报告交给人判断。
- **标记位置指回原始文件**：内部行保留原始行号，
  删行之后仍能定位问题单元格。
- **零依赖、单文件库**（`mooncsv.mbt`）：只用标准库，
  去重用线性查找，方便逐行讲解；数据量大时的优化见路线图。

## 已知限制

- 默认第一行（第一个非空行）视为表头；无表头文件用 `has_header=false`
- 日期年份范围限定 1900–2099；时间只支持 24 小时制 HH:mm[:ss]，不支持时区与 AM/PM
- CLI 结果打印到标准输出，暂未支持写入输出文件（可用重定向）

## 路线图

- [x] CLI 支持传入文件路径
- [ ] CLI 支持输出路径参数
- [x] 无表头模式
- [ ] 自定义日期列指定
- [x] 日期时间格式（如 `2026/01/02 13:45`）统一
- [x] 大数据量去重改哈希集合（O(n)，保持顺序）
- [ ] 补性能基准
- [ ] 数字列规范化（千分位、货币符号、百分号）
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
datetimes like `YYYY/MM/DD HH:mm`) to ISO, supports a no-header mode,
renders the change report as text or Markdown, and flags unparseable
dates in the report instead of silently deleting them. Zero third-party
dependencies; `moon run cmd/main -- samples/orders.csv` to clean a file,
`moon test` for the test suite (32 tests). AI assistance was used during development
(see disclosure above); design decisions and final quality are the
entrant's responsibility.

## License

MIT
