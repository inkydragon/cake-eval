///|
test "typed phases, stable spellings and unknown tool actions" {
  assert_eq(@model.StageKind::Install.key(), "install")
  assert_eq(@model.Outcome::TestCompileError.key(), "test_compile_error")
  assert_true(@model.StageKind::Test.allows(Prebuild))
  assert_false(@model.StageKind::Build.allows(Resolve))
  let future : @model.MoonActionKind = decode("\"NewAction\"")
  assert_true(future is Other("NewAction"))
  assert_eq(encode(future), "\"NewAction\"")
  let r = { ..empty_record(), disk_delta_bytes: Some(-8192L), }
  let text = encode(r)
  assert_true(@json.parse(text) is { "disk_delta_bytes": Number(_, ..), .. })
  let read : @model.ExecutionRecord = decode(text)
  assert_eq(read.disk_delta_bytes, Some(-8192L))
  assert_true(
    try {
      ignore(read_run("{}"))
      false
    } catch {
      _ => true
    },
  )
}
