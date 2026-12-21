///|
async test "deadlines cancel active commands and record which scope stopped" {
  let root = @fs.tmpdir(prefix="cake-eval-deadlines")
  defer @fs.remove(root, recursive=true)
  let stage = root + "/stage"
  @fs.mkdir(stage)
  let batch = start_batch(Controlled, stage, root, [], None)
  let single = { ..batch, limits: { ..batch.limits, timeout_ms: 100, }, }
  async fn slow(_ : @collect.Trial) -> Unit {
    ignore(@runner.host(["/bin/sleep", "5"]).run(7000))
    fail("deadline did not cancel child")
  }
  let start = @bench.monotonic_clock_start()
  let one = single.target(
    { id: 0, request: "slow", scope: "module", synthetic: false, probe: None, },
    stage,
    slow,
  )
  assert_eq(one.outcome.key(), "target_timeout")
  assert_true(single.stop is None)
  assert_eq(one.limits.unwrap().timeout_ms, 100)
  let limited = { ..single, deadline: Some(@runner.budget(100)), }
  let two = limited.target(
    {
      id: 1,
      request: "second",
      scope: "module",
      synthetic: false,
      probe: None,
    },
    stage,
    slow,
  )
  assert_eq(two.outcome.key(), "run_timeout")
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
  let item = batch.target(
    { id: 0, request: "disk", scope: "module", synthetic: false, probe: None, },
    stage,
    meter => {
      let stages = meter.stages
      stages.push({
        ..@model.observation(Build, 0),
        exit_code: Some(0),
        elapsed_ms: Some(5),
        notes: "build",
      })
      stages.push(@model.observation(Test, 0))
      @fs.write_binary(stage + "/payload", Bytes::make(131072, 1))
      @async.sleep(3000)
      fail("watchdog did not cancel")
    },
  )
  assert_eq(item.outcome.key(), "run_disk_limit")
  assert_true(
    item.stages
    is [
      { name: Install, .. },
      {
        name: Build,
        status: Passed,
        record: { log: Some("logs/0-build.log"), .. },
        ..
      },
      { name: Test, status: Failed, .. },
    ],
  )
  assert_true(batch.stop is Some(_))
  assert_true(item.stages[2].record.disk_bytes.unwrap() >= 131072L)
  assert_true(item.disk_peak_bytes.unwrap() >= 131072L)
  assert_true(@fs.read_text(root + "/run.log").contains("STOP run_disk_limit"))
  let saved : Run = @model.decode(
    (
      #|{"format":2,"source":"controlled","toolchain":"moon","backend":"wasm-gc","started_ms":"0","packages":[]}
    ),
  )
  let run = { ..saved, termination: batch.stop, packages: [item], }
  let page = @report.render_json(@model.encode(run))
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
  assert_true(
    limited.watchdog().check_disk(@budget.meter(work, true, default_limits()))
    is None,
  )
  @fs.write_binary(stage + "/archive", Bytes::make(131072, 1))
  assert_true(
    batch.watchdog().check_disk(@budget.meter(work, true, default_limits()))
    is None,
  )
  guard limited
    .watchdog()
    .check_disk(@budget.meter(work, true, default_limits()))
    is Some(reason) else {
    fail("missing batch limit")
  }
  assert_true(
    reason.code == RunDiskLimit && reason.observed.unwrap() >= 131072L,
  )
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
  let meter = @collect.trial(work, false, default_limits(), evidence="")
  assert_true(batch.watchdog().check_disk(meter.budget) is None)
  let baseline = meter.budget.previous.unwrap()
  @fs.write_binary(work + "/temp", Bytes::make(65536, 1))
  assert_true(batch.watchdog().check_disk(meter.budget) is None)
  meter.stages.push(@model.observation(Build, 0))
  meter.snapshot()
  let peak = meter.stages[0].disk_bytes.unwrap()
  assert_true(peak > baseline)
  assert_eq(meter.stages[0].disk_delta_bytes, Some(peak - baseline))
  @fs.remove(work + "/temp")
  meter.stages.push(@model.observation(Test, 0))
  meter.snapshot()
  let last = meter.stages[1]
  assert_eq(last.disk_bytes, Some(baseline))
  assert_eq(last.disk_delta_bytes, Some(baseline - peak))
  assert_eq(meter.budget.peak, Some(peak))
}

///|
async test "cancellation seals the active preparation step and journal" {
  let dir = @fs.tmpdir(prefix="cake-cancel")
  defer @fs.remove(dir, recursive=true)
  let batch = start_batch(
    Controlled,
    dir,
    dir,
    [],
    None,
    limits=target_limits(timeout_seconds=1),
  )
  let pkg = batch.target(
    {
      id: 0,
      request: "owner/module",
      scope: "module",
      synthetic: false,
      probe: None,
    },
    dir,
    meter => {
      meter.stages.push(@model.observation(Install, 0, step=Fetch))
      ignore(meter.session.run(@runner.host(["/bin/sleep", "5"]), 8000))
    },
  )
  assert_true(
    pkg.termination is Some({ code: TargetTimeout, stage: Some(Install), .. }),
  )
  assert_true(
    pkg.stages[0].steps
    is [
      {
        name: Fetch,
        status: Failed,
        reason: Some({ code: TargetTimeout, .. }),
        ..
      },
    ],
  )
  let events = @fs.read_text(dir + "/raw/targets/0/events.jsonl")
  assert_true(events.contains("start") && events.contains("abort"))
}
