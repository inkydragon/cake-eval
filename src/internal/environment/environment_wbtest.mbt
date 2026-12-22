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

///|
test "snapshot round trips actual limits and unlimited mode" {
  let env = parse(
    { "toolchain": "moon a\nmoonc b\nmoonrun c" },
    { timeout_ms: 9876, disk_bytes: 123456L, },
    87654321L,
    None,
    workspaces=["reconstructed"],
  )
  let saved : @model.Environment = @records.decode(@records.encode(env))
  assert_true(saved == env)
  let p = saved.policy.unwrap()
  assert_true(
    p.resources
    is {
      target_timeout_ms: 9876,
      target_disk_bytes: 123456L,
      run_bytes: 87654321L,
      run_ms: None,
      ..
    },
  )
  assert_eq(p.execution.workspaces, ["reconstructed"])
  assert_eq(p.execution.backend, env.backend)
}
