///|
async test "interleaved writers publish only sealed targets" {
  let dir = "/tmp/cake-store-\{@env.now()}"
  @fs.mkdir(dir, allow_existing=false)
  defer @fs.remove(dir, recursive=true)
  initialize(dir)
  let a = begin(dir, 0, "a")
  let b = begin(dir, 1, "b")
  let raw : @model.RawTarget = {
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
