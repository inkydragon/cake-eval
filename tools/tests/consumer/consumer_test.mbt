///|
test "construct public inputs and inspect limits" {
  let input = @eval.Input::Modules("list.json", "cache", false)
  assert_true(input is Modules("list.json", "cache", false))
  let limits : @eval.TargetLimits = @eval.target_limits(disk_mib=512)
  assert_eq(limits.disk_bytes, 536870912L)
}
