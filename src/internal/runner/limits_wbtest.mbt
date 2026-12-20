///|
test "resource defaults and available-space calculation" {
  assert_eq(TARGET_MS, 300000)
  assert_eq(RUN_MS, 3600000)
  assert_eq(TARGET_BYTES, 104857600L)
  assert_eq(disk_limit(0L), 0L)
  assert_eq(disk_limit(101L), 90L)
  assert_eq(disk_limit(10737418240L), 9663676416L)
  assert_eq(disk_limit(9223372036854775807L), 10737418240L)
}
