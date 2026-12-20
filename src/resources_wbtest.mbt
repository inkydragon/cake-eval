///|
async test "deadlines cancel active commands and record which scope stopped" {
  let root = @fs.tmpdir(prefix="cake-eval-deadlines")
  defer @fs.remove(root, recursive=true)
  let stage = root + "/stage"
  @fs.mkdir(stage)
  let batch = start_batch(Controlled, stage, root, [], None)
  let single = { ..batch, target_ms: 100, }
  async fn slow(_ : Array[Stage]) -> Package {
    ignore(@runner.host(["/bin/sleep", "5"]).run(7000))
    fail("deadline did not cancel child")
  }
  let start = @bench.monotonic_clock_start()
  let one = single.target("slow", stage, slow)
  assert_eq(one.outcome, "target_timeout")
  assert_true(single.stop is None)
  let limited = { ..batch, deadline: Some(@runner.budget(100)), }
  let two = limited.target("second", stage, slow)
  assert_eq(two.outcome, "run_timeout")
  assert_true(limited.stop is Some(_))
  assert_true(@runner.elapsed_ms(start) < 4000)
  let log = @fs.read_text(root + "/run.log")
  assert_true(log.contains("START run_ms=unlimited"))
  assert_true(log.contains("STOP target_timeout"))
  assert_true(log.contains("STOP run_timeout"))
}

///|
async test "disk limit cancels in-flight work and saves a partial report" {
  let root = @fs.tmpdir(prefix="cake-eval-space")
  defer @fs.remove(root, recursive=true)
  let stage = root + "/stage"
  @fs.mkdir(stage)
  let initial = start_batch(Controlled, stage, root, [], None)
  let batch = { ..initial, limit: 65536L, }
  let item = batch.target("disk", stage, stages => {
    stages.push({
      ..not_run("build"),
      status: "passed",
      log: Some("logs/0-build.log"),
      elapsed_ms: Some(5),
    })
    stages.push({ ..not_run("test"), status: "running", })
    @fs.write_binary(stage + "/payload", Bytes::make(131072, 1))
    @async.sleep(3000)
    fail("watchdog did not cancel")
  })
  assert_eq(item.outcome, "run_disk_limit")
  assert_true(
    item.stages
    is [
      { name: "build", status: "passed", log: Some("logs/0-build.log"), .. },
      { name: "test", status: "failed", .. },
    ],
  )
  assert_true(batch.stop is Some(_))
  assert_true(@fs.read_text(root + "/run.log").contains("STOP run_disk_limit"))
  let saved = decode(
    (
      #|{"source":"controlled","toolchain":"moon","backend":"wasm-gc","started_ms":"0","packages":[]}
    ),
  )
  let run = { ..saved, termination: batch.stop, packages: [item], }
  let page = render(decode(@json.ToJson::to_json(run).stringify()), "")
  assert_true(
    page.contains("评测已中止") && page.contains("整批空间超限"),
  )
}

///|
async test "shared cache growth consumes only batch space" {
  let root = @fs.tmpdir(prefix="cake-eval-cache-budget")
  defer @fs.remove(root, recursive=true)
  let stage = root + "/stage"
  let work = root + "/target"
  @fs.mkdir(stage)
  @fs.mkdir(work)
  let batch = start_batch(Controlled, stage, root, [], None)
  let limited = { ..batch, limit: 65536L, }
  assert_true(limited.check_disk(work, true) is None)
  @fs.write_binary(stage + "/archive", Bytes::make(131072, 1))
  assert_true(batch.check_disk(work, true) is None)
  guard limited.check_disk(work, true) is Some(reason) else {
    fail("missing batch limit")
  }
  assert_true(reason.has_prefix("run_disk_limit"))
}
