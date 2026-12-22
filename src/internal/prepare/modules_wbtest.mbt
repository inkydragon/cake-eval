///|
using @plan {read_modules, type ModuleLock}

///|
priv suberror StopBeforeFetch

///|
async test "an interruption after resolution preserves the replayable graph" {
  let dir = @fs.tmpdir(prefix="cake-eval-lock")
  defer @fs.remove(dir, recursive=true)
  @fs.mkdir(dir + "/logs")
  let work = @runner.temporary()
  defer work.close()
  let root : Archive = {
    name: "demo/app",
    version: "1.0.0",
    checksum: "a".repeat(64),
  }
  let dep : Archive = { ..root, name: "demo/lib", checksum: "b".repeat(64), }
  let row = read_modules("[\"" + root.spec() + "\"]")[0]
  let resolver : Resolution = {
    moon: "/unused",
    bin: dir,
    cache: dir,
    metadata: {},
    graphs: {},
  }
  resolver.metadata[root.spec()] = {
    archive: root,
    has_deps: true,
    source_dir: None,
  }
  resolver.graphs[root.spec()] = [dep]
  let mut partial = row
  let mut saved = row
  ignore(
    resolver.evaluate_entry(
      row,
      work,
      item => {
        if item.failure == Some(Dependencies) {
          partial = item
        } else {
          saved = item
          raise StopBeforeFetch
        }
      },
      meter=@collect.trial(
        work.directory(),
        true,
        {
          timeout_ms: @policy.DEFAULT_TARGET_TIMEOUT_MS,
          disk_bytes: @policy.DEFAULT_TARGET_DISK_BYTES,
        },
        evidence=dir,
      ),
    ),
  ) catch {
    StopBeforeFetch => ()
    e => raise e
  }
  let lock : ModuleLock = {
    format: @plan.LOCK_FORMAT,
    toolchain: "moon",
    modules: [partial],
  }
  let restored = read_modules(@json.ToJson::to_json(lock).stringify())[0]
  assert_true(restored.selected == Some(root))
  assert_true(restored.failure == Some(Dependencies))
  assert_true(saved.selected == Some(root))
  assert_true(saved.dependencies == [dep])
  assert_true(saved.tools is None)
  assert_true(saved.failure is None)
  assert_false(@fs.exists(dir + "/logs/0-fetch.log"))
}
