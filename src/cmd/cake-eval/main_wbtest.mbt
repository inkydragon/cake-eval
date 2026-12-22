///|
test "CLI version matches the report generator" {
  guard command().parse_outcome(argv=["--version"]) is Version(text) else {
    fail("Missing version")
  }
  assert_true(text.contains(@report.VERSION))
}
