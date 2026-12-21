///|
/// The main log is independent of staged reports and survives cancellation.
priv struct Batch {
  deadline : @runner.Budget?
  limits : TargetLimits
  limit : Int64
  roots : Array[String]
  baseline : Int64
  log : String
  mut stop : String?
}

///|
async fn Batch::write(self : Batch, message : String) -> Unit {
  @fs.write_text(
    self.log,
    "\{@env.now()} \{message}\n",
    append=true,
    create_mode=OpenExisting,
  )
}

///|
async fn start_batch(
  input : Input,
  stage : String,
  out : String,
  paths : Array[String],
  deadline : @runner.Budget?,
  limits~ : TargetLimits = default_limits(),
) -> Batch {
  let log = out + "/run.log"
  if @fs.exists(log) {
    guard @fs.kind(log, follow_symlink=false) == Regular else {
      fail("Invalid run.log")
    }
  } else {
    @fs.write_text(log, "", create_mode=CreateNew)
  }
  let roots = [stage, log, ..paths]
  match input {
    Modules(_, cache, _) | Mvp(cache) => {
      guard !cache.trim().is_empty() else { fail("Empty cache path") }
      if input is Modules(_, _, _) {
        @fs.mkdir(cache, recursive=true, allow_existing=true)
      }
      roots.push(@fs.realpath(cache))
    }
    _ => ()
  }
  let mut available = @runner.available(stage)
  for root in roots[2:] {
    available = available.min(@runner.available(root))
  }
  let batch : Batch = {
    log,
    roots,
    deadline,
    limits,
    limit: @runner.disk_limit(available),
    baseline: @runner.usage(roots),
    stop: None,
  }
  let time = if deadline is Some(_) {
    @runner.RUN_MS.to_string()
  } else {
    "unlimited"
  }
  batch.write(
    "START run_ms=\{time} run_bytes=\{batch.limit} available_bytes=\{available} target_ms=\{limits.timeout_ms} target_bytes=\{limits.disk_bytes}",
  )
  batch
}

///|
async fn Batch::stop_run(self : Batch, reason : String) -> Unit {
  if self.stop is None {
    self.stop = Some(reason)
    self.write("STOP " + reason)
  }
}

///|
async fn Batch::check_disk(self : Batch, meter : Meter) -> String? {
  let size = meter.measure()
  if meter.previous is None {
    meter.previous = Some(size)
  }
  let capacity = meter.limits.disk_bytes
  let persistent = @runner.usage(self.roots)
  let used = (persistent - self.baseline).max(0L) +
    (if meter.external { size } else { 0L })
  if used >= self.limit ||
    (size >= capacity && capacity < self.limits.disk_bytes) {
    return Some("run_disk_limit used_bytes=\{used} limit_bytes=\{self.limit}")
  }
  // Cache misses and shared tool preparation must not change a target's
  // allowance. Their allocation is still charged to the batch above.
  if size >= self.limits.disk_bytes {
    return Some(
      "target_disk_limit used_bytes=\{size} limit_bytes=\{self.limits.disk_bytes}",
    )
  }
  None
}

///|
fn interrupted(
  name : String,
  scope : String,
  synthetic : Bool,
  reason : String,
  elapsed : Int32,
  stages : Array[Stage],
  result : Package?,
) -> Package {
  let code = reason.split(" ").collect()[0].to_owned()
  let (display, version) = if !synthetic &&
    name.split_once("@") is Some((module_name, ver)) {
    (module_name.to_owned(), Some(ver.to_owned()))
  } else {
    (name, None)
  }
  // A final disk snapshot can interrupt an already completed target.
  let evidence = match result {
    Some(pkg) => pkg.stages
    None => stages
  }
  let mut remaining = elapsed
  for stage in evidence {
    remaining = (remaining - stage.elapsed_ms.unwrap_or(0)).max(0)
  }
  if evidence.last() is Some({ status: "running", .. } as active) {
    evidence[evidence.length() - 1] = {
      ..active,
      status: "failed",
      reason: Some(cause(code)),
      diagnosis: reason,
      elapsed_ms: Some(remaining),
    }
    if active.name != "build" && active.name != "test" {
      evidence.push(not_run("build"))
    }
    if active.name != "test" {
      evidence.push(not_run("test"))
    }
  } else {
    evidence.push({
      ..not_run("resources"),
      status: "failed",
      reason: Some(cause(code)),
      diagnosis: reason,
      elapsed_ms: Some(remaining),
    })
  }
  if result is Some(pkg) {
    return { ..pkg, outcome: code, stages: evidence, }
  }
  {
    name: display,
    path: name,
    scope: Some(scope),
    synthetic: Some(synthetic),
    version,
    limits: None,
    disk_peak_bytes: None,
    tests: None,
    outcome: code,
    stages: evidence,
  }
}

///|
/// The enclosing timeout cancels even a blocked fetch or a parallel task
/// group. A final snapshot catches short commands between monitor samples.
async fn Batch::target(
  self : Batch,
  name : String,
  dir : String,
  action : async (Meter) -> Package,
  external~ : Bool = false,
  synthetic~ : Bool = false,
  scope~ : String = "module",
) -> Package {
  let start = @bench.monotonic_clock_start()
  let left = self.deadline
    .map(d => d.remaining())
    .unwrap_or(self.limits.timeout_ms + 1)
  let ms = left.min(self.limits.timeout_ms)
  let mut stopped : String? = None
  let meter = meter_for(dir, external, limits={ ..self.limits, timeout_ms: ms, })
  let stages = meter.stages
  let mut result : Package? = None
  let completed = if ms <= 0 {
    None
  } else {
    @async.with_timeout_opt(ms, () => {
      stopped = self.check_disk(meter)
      if stopped is None {
        @async.with_task_group() <| group => {
          group.spawn_bg(no_wait=true, () => {
            while true {
              @async.sleep(250)
              if self.check_disk(meter) is Some(reason) {
                stopped = Some(reason)
                group.return_immediately()
                break
              }
            }
          })
          result = Some(action(meter))
        }
        if stopped is None {
          stopped = self.check_disk(meter)
        }
      }
    })
  }
  if completed is None {
    stopped = Some(
      if left <= self.limits.timeout_ms {
        "run_timeout limit_ms=\{@runner.RUN_MS}"
      } else {
        "target_timeout limit_ms=\{self.limits.timeout_ms}"
      },
    )
  }
  fn measured(pkg : Package) -> Package {
    { ..pkg, limits: Some(meter.limits), disk_peak_bytes: meter.peak, }
  }
  if stopped is Some(reason) {
    let elapsed = @runner.elapsed_ms(start)
    let detail = "\{reason} target=\{name} elapsed_ms=\{elapsed}"
    if reason.has_prefix("run_") {
      self.stop_run(detail)
    } else {
      self.write("STOP " + detail)
    }
    if stages.last() is Some({ status, disk_bytes: None, .. }) &&
      status != "not_run" {
      // Preserve the interruption even when the workspace is no longer readable.
      meter.snapshot() catch {
        _ => ()
      }
    }
    return measured(
      interrupted(name, scope, synthetic, detail, elapsed, stages, result),
    )
  }
  let pkg = measured(result.unwrap())
  if pkg.outcome == "timeout" {
    let stage = pkg.stages
      .filter(s => s.status == "failed")
      .map(s => s.name)
      .join(",")
    self.write("STOP command_timeout target=\{name} stage=\{stage}")
  }
  self.write("RESULT target=\{name} outcome=\{pkg.outcome}")
  pkg
}
