///|
test "site projection preserves attribution and measurements without command lines" {
  let run = view_fixture(
    (
      #|{"source":"community","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[{"name":"a","path":"a","outcome":"build_error","disk_peak_bytes":456,"stages":[{"name":"build","status":"failed","command":["private"],"diagnosis":"","disk_delta_bytes":-5,"steps":[{"name":"prebuild","status":"failed","command":[],"diagnosis":"missing\nsecond","reason":{"code":"missing_tool","subject":"node"}}]}]}]}
    ),
  )
  let p = run.packages[0]
  let target = p.target(run.source, 8, 1)
  assert_eq(target.disk_peak_bytes, Some(456.0))
  assert_true(
    target.failure
    is Some(
      {
        reason: "missing_tool",
        step: Some("prebuild"),
        subject: Some("node"),
        message: Some("missing"),
        ..
      },
    ),
  )
  assert_true(
    p.stages[0].record()
    is [
      "build",
      "failed",
      Null,
      Null,
      Null,
      Null,
      Null,
      "",
      Null,
      Null,
      Number(-5, ..),
      Null,
      ..,
    ],
  )
  let data = p.detail_record(8).stringify()
  assert_false(data.contains("private"))
  assert_true(data.contains("-5") && data.contains("second"))
}
