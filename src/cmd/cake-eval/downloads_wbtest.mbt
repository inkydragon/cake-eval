///|
test "help and export defaults use the same command" {
  let command = downloads_command()
  let opts = command.parse(argv=[]).values
  assert_eq(opts["metric"], ["7d"])
  assert_eq(opts["out"], ["run/downloads.csv"])
  assert_false(opts.contains("top") || opts.contains("modules"))
  for flag in ["-h", "--help"] {
    guard command.parse_outcome(argv=[flag]) is Help(text) else {
      fail("Missing help")
    }
    for arg in ["--metric", "--top", "--out", "--modules", "run/downloads.csv"] {
      assert_true(text.contains(arg))
    }
  }
}
