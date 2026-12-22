///|
async test "exporter version matches the MoonBit manifest" {
  let manifest = @fs.read_text("moon.mod")
  assert_true(
    manifest.split("\n").any(s => s.trim_end() == "version = \"\{VERSION}\""),
  )
}

///|
test "metadata separates the exporter version from missing historical evidence" {
  let run = view_fixture(
    (
      #|{"source":"community","backend":"wasm-gc","started_ms":"5","toolchain":"moon","packages":[]}
    ),
  )
  let meta = metadata(run, "top100", summarize(run), {
    mode: "failed",
    stages: None,
    excluded_reasons: None,
    max_mib: 1,
    files: 0,
    bytes: 0.0,
    omitted: 0,
  })
  assert_eq(meta.id, "1970-01-01T000000005Z-top100")
  assert_true(meta.cake_eval_version is None && meta.limits is None)
  assert_eq(meta.generator_version, VERSION)
  assert_true((Some(report_id("../bad", "0")) catch { _ => None }) is None)
  assert_true((Some(report_id("valid", "bad")) catch { _ => None }) is None)
}
