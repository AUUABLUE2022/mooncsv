// 白盒测试：验证内部小工具的不变量（公开行为在 mooncsv_test.mbt）

///|
test "trim: 去首尾空白、保留中间空格" {
  assert_eq(trim("  hello world  "), "hello world")
  assert_eq(trim(""), "")
  assert_eq(trim("   "), "")
}

///|
test "is_leap_year / days_in_month" {
  assert_eq(is_leap_year(2024), true)
  assert_eq(is_leap_year(2023), false)
  assert_eq(is_leap_year(2000), true)
  assert_eq(is_leap_year(1900), false)
  assert_eq(days_in_month(2026, 2), 28)
  assert_eq(days_in_month(2024, 2), 29)
  assert_eq(days_in_month(2026, 13), 0)
}

///|
test "parse_uint: 只接受纯数字" {
  assert_eq(parse_uint("2026"), Some(2026))
  assert_eq(parse_uint("007"), Some(7))
  assert_eq(parse_uint("20a6"), None)
  assert_eq(parse_uint(""), None)
  assert_eq(parse_uint("-1"), None)
}

///|
test "contains_sub / lower_ascii" {
  assert_eq(contains_sub("signup_date", "date"), true)
  assert_eq(contains_sub("name", "date"), false)
  assert_eq(lower_ascii("Signup_DATE"), "signup_date")
}
