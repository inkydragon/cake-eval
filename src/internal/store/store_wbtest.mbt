///|
async test "interleaved writers publish only sealed targets" {
  let dir = "/tmp/cake-store-\{@env.now()}"
  @fs.mkdir(dir, allow_existing=false)
  defer @fs.remove(dir, recursive=true)
  initialize(dir)
  let a = begin(dir, 0, "a")
  let b = begin(dir, 1, "b")
  let raw : @records.RawTarget = {
    id: 1,
    name: "b",
    path: "b",
    scope: "module",
    synthetic: false,
    version: None,
    members: [],
    limits: { timeout_ms: 1, disk_bytes: 2L, },
    disk_peak_bytes: None,
    observations: [],
    termination: None,
  }
  put(b + "/complete.json", raw)
  assert_true(completed(dir, 0) is None)
  assert_eq(completed(dir, 1).unwrap().name, "b")
  put(a + "/complete.json", { ..raw, id: 0, name: "a", })
  assert_eq(completed(dir, 0).unwrap().name, "a")
}

///|
async test "only truncated streams allow the separator overhead" {
  let root = @fs.tmpdir(prefix="cake-stream")
  defer @fs.remove(root, recursive=true)
  let file = root + "/0.stdout"
  @fs.write_binary(file, Bytes::make(1048606, 0))
  assert_true((Some(bytes(file)) catch { _ => None }) is None)
  assert_eq(bytes(file, truncated=true).length(), 1048606)
  @fs.write_binary(file, Bytes::make(1048607, 0))
  assert_true((Some(bytes(file, truncated=true)) catch { _ => None }) is None)
}
