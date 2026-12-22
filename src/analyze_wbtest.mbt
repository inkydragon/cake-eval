///|
async test "raw-only replay preserves results and partial runs exclude unfinished targets" {
  let dir = @fs.tmpdir(prefix="cake-replay")
  defer @fs.remove(dir, recursive=true)
  let root = dir + "/capture"
  let home = @env.get_env_var("MOON_HOME").unwrap_or(
    @env.get_env_var("HOME").unwrap_or(".") + "/.moon",
  )
  let run = run(
    toolchain=home + "/bin/moon",
    input=Single("fixtures/ok"),
    out=root,
  )
  let before = @fs.read_text(root + "/raw/manifest.json")
  @fs.remove(root + "/results.json")
  @fs.remove(root + "/logs", recursive=true)
  @fs.remove(root + "/analysis", recursive=true)
  for id in 0..<2 {
    let replay = analyze(root, out=dir + "/replay-\{id}")
    assert_eq(@records.encode(replay), @records.encode(run))
  }
  assert_eq(@fs.read_text(root + "/raw/manifest.json"), before)
  assert_true(
    (Some(analyze(root, out=root + "/raw/export")) catch { _ => None }) is None,
  )
  assert_false(@fs.exists(root + "/raw/export"))
  let manifest : @records.Manifest = @records.decode(before)
  @store.put(root + "/raw/manifest.json", {
    ..manifest,
    expected: 2,
    finished: false,
  })
  ignore(@store.begin(root, 1, "unsealed"))
  let partial = analyze(root, out=dir + "/partial")
  assert_eq(partial.packages.length(), 1)
  assert_eq(partial.termination, Some("incomplete_capture sealed=1 expected=2"))
  let file = root + "/raw/targets/0/commands/0.stderr"
  @fs.remove(file)
  @fs.symlink(target=root + "/raw/manifest.json", file)
  assert_true(
    (Some(analyze(root, out=dir + "/invalid")) catch { _ => None }) is None,
  )
}
