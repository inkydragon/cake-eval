///|
test "parse reordered toolchain, optional core and absent tools" {
  let limits : @model.TargetLimits = { timeout_ms: 1000, disk_bytes: 1048576L, }
  let probes = {
    "toolchain": "moonc v1.0.0-rc2+abc (dev)\r\nmoon 0.1.2 (abc) /bin/moon\nmoonrun 0.1.2",
    "core": "name = \"moonbitlang/core\"\nversion = \"1.2.3\"",
    "bwrap": "bubblewrap 1\nextra",
  }
  let env = parse(probes, limits, 100L, None)
  assert_eq(env.core, Some("1.2.3"))
  assert_eq(env.moonc, "v1.0.0-rc2+abc")
  assert_eq(env.utilities["bwrap"], "bubblewrap 1")
  assert_true(env.host is None)
  assert_true(
    try {
      ignore(parse(Map([]), limits, 0L, None))
      false
    } catch {
      _ => true
    },
  )
}
