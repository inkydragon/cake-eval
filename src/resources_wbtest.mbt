///|
async test "deadlines cancel active commands and record which scope stopped" {
  let root = @fs.tmpdir(prefix="cake-eval-deadlines")
  defer @fs.remove(root, recursive=true)
  let stage = root + "/stage"
  @fs.mkdir(stage)
  let batch = start_batch(Controlled, stage, root, [], None)
  let single = { ..batch, limits: { ..batch.limits, timeout_ms: 100, }, }
  async fn slow(_ : Meter) -> Package {
    ignore(@runner.host(["/bin/sleep", "5"]).run(7000))
    fail("deadline did not cancel child")
  }
  let start = @bench.monotonic_clock_start()
  let one = single.target("slow", stage, slow)
  assert_eq(one.outcome, "target_timeout")
  assert_true(single.stop is None)
  assert_eq(one.limits.unwrap().timeout_ms, 100)
  let limited = { ..batch, deadline: Some(@runner.budget(100)), }
  let two = limited.target("second", stage, slow)
  assert_eq(two.outcome, "run_timeout")
  assert_true(limited.stop is Some(_))
  assert_true(two.limits.unwrap().timeout_ms <= 100)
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
  let item = batch.target("disk", stage, meter => {
    let stages = meter.stages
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
  assert_true(item.stages[1].disk_bytes.unwrap() >= 131072L)
  assert_true(item.disk_peak_bytes.unwrap() >= 131072L)
  assert_true(@fs.read_text(root + "/run.log").contains("STOP run_disk_limit"))
  let saved = decode(
    (
      #|{"source":"controlled","toolchain":"moon","backend":"wasm-gc","started_ms":"0","packages":[]}
    ),
  )
  let run = { ..saved, termination: batch.stop, packages: [item], }
  let page = @report.render_json(@json.ToJson::to_json(run).stringify())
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
  assert_true(limited.check_disk(meter_for(work, true)) is None)
  @fs.write_binary(stage + "/archive", Bytes::make(131072, 1))
  assert_true(batch.check_disk(meter_for(work, true)) is None)
  guard limited.check_disk(meter_for(work, true)) is Some(reason) else {
    fail("missing batch limit")
  }
  assert_true(reason.has_prefix("run_disk_limit"))
}

///|
test "target limits validate conversions before multiplying" {
  assert_true(target_limits() == default_limits())
  let largest = target_limits(timeout_seconds=2147483, disk_mib=10240)
  assert_eq(largest.disk_bytes, 10737418240L)
  assert_eq(largest.timeout_ms, 2147483000)
  for n in [-1, 0, 10241, 2147483647] {
    assert_true((Some(target_limits(disk_mib=n)) catch { _ => None }) is None)
  }
  for n in [-1, 0, 2147484, 2147483647] {
    assert_true(
      (Some(target_limits(timeout_seconds=n)) catch { _ => None }) is None,
    )
  }
}

///|
async test "stage deltas exclude existing files and preserve negative changes and peak" {
  let root = @fs.tmpdir(prefix="cake-eval-meter")
  defer @fs.remove(root, recursive=true)
  let work = root + "/work"
  @fs.mkdir(work)
  @fs.write_text(work + "/existing", "baseline")
  let batch = start_batch(Controlled, work, root, [], None)
  let meter = meter_for(work, false)
  assert_true(batch.check_disk(meter) is None)
  let baseline = meter.previous.unwrap()
  @fs.write_binary(work + "/temp", Bytes::make(65536, 1))
  assert_true(batch.check_disk(meter) is None)
  meter.stages.push({ ..not_run("build"), status: "passed", })
  meter.snapshot()
  let peak = meter.stages[0].disk_bytes.unwrap()
  assert_true(peak > baseline)
  assert_eq(meter.stages[0].disk_delta_bytes, Some(peak - baseline))
  @fs.remove(work + "/temp")
  meter.stages.push({ ..not_run("test"), status: "passed", })
  meter.snapshot()
  let last = meter.stages[1]
  assert_eq(last.disk_bytes, Some(baseline))
  assert_eq(last.disk_delta_bytes, Some(baseline - peak))
  assert_eq(meter.peak, Some(peak))
}

///|
test "resource fields are optional in legacy reports and round-trip as numeric bytes" {
  let old = decode(
    (
      #|{"source":"community","toolchain":"moon","backend":"wasm-gc","started_ms":"0","packages":[{"name":"a","path":"a","outcome":"passed","stages":[{"name":"test","status":"passed","command":[],"diagnosis":""}]}]}
    ),
  )
  let pkg = old.packages[0]
  assert_true(pkg.limits is None && pkg.disk_peak_bytes is None)
  assert_true(pkg.stages[0].disk_delta_bytes is None)
  let limits = target_limits(disk_mib=4096)
  let stage = {
    ..pkg.stages[0],
    disk_bytes: Some(0L),
    disk_delta_bytes: Some(-4096L),
    log_bytes: Some(51L),
  }
  let updated = {
    ..pkg,
    limits: Some(limits),
    disk_peak_bytes: Some(4294967296L),
    stages: [stage],
  }
  let data = @json.ToJson::to_json({ ..old, packages: [updated], })
  assert_true(
    data is { "packages": [{ "disk_peak_bytes": Number(_, ..), .. }], .. },
  )
  let restored = decode(data.stringify()).packages[0]
  assert_true(restored.limits == Some(limits))
  assert_eq(restored.disk_peak_bytes, updated.disk_peak_bytes)
  assert_eq(restored.stages[0].disk_delta_bytes, Some(-4096L))
  assert_eq(restored.stages[0].log_bytes, Some(51L))
}
