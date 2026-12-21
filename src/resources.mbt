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
  out : String
  stage : String
  mut next : Int32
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
  @store.initialize(out)
  @fs.mkdir(stage + "/analysis")
  @fs.mkdir(stage + "/logs", allow_existing=true)
  let log = out + "/run.log"
  if @fs.exists(log) {
    guard @fs.kind(log, follow_symlink=false) == Regular else {
      fail("Invalid run.log")
    }
  } else {
    @fs.write_text(log, "", create_mode=CreateNew)
  }
  let roots = [stage, log, out + "/raw", ..paths]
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
    out,
    stage,
    next: 0,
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
/// The enclosing timeout cancels even a blocked fetch or a parallel task
/// group. A final snapshot catches short commands between monitor samples.
async fn Batch::target(
  self : Batch,
  name : String,
  dir : String,
  action : async (Meter) -> Unit,
  external~ : Bool = false,
  synthetic~ : Bool = false,
  scope~ : String = "module",
) -> Package {
  let id = self.next
  self.next += 1
  let target : @plan.Target = { id, request: name, synthetic, scope, }
  let evidence = @store.begin(self.out, id, target)
  let start = @bench.monotonic_clock_start()
  let left = self.deadline
    .map(d => d.remaining())
    .unwrap_or(self.limits.timeout_ms + 1)
  let ms = left.min(self.limits.timeout_ms)
  let mut stopped : String? = None
  let meter = meter_for(dir, external, evidence~, limits={
    ..self.limits,
    timeout_ms: ms,
  })
  let stages = meter.stages
  meter.name = name
  meter.path = name
  if !synthetic && name.split_once("@") is Some((base, ver)) {
    meter.name = base.to_owned()
    meter.version = Some(ver.to_owned())
  }
  let mut termination : Termination? = None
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
          action(meter)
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
  if stopped is Some(reason) {
    let elapsed = @runner.elapsed_ms(start)
    let detail = "\{reason} target=\{name} elapsed_ms=\{elapsed}"
    if reason.has_prefix("run_") {
      self.stop_run(detail)
    } else {
      self.write("STOP " + detail)
    }

    let code : Outcome = if reason.has_prefix("run_disk_limit") {
      RunDiskLimit
    } else if reason.has_prefix("target_disk_limit") {
      TargetDiskLimit
    } else if reason.has_prefix("run_timeout") {
      RunTimeout
    } else {
      TargetTimeout
    }
    let active = if stages.last() is Some({ elapsed_ms: None, .. } as o) {
      let used = stages.fold(init=0, fn(n, r) { n + r.elapsed_ms.unwrap_or(0) })
      stages[stages.length() - 1] = {
        ..o,
        end: meter.session.position(),
        elapsed_ms: Some((elapsed - used).max(0)),
      }
      meter.snapshot() catch {
        _ => ()
      }
      Some(o.stage)
    } else {
      None
    }
    termination = Some({
      code,
      stage: active,
      detail,
      limit: Some(
        match code {
          RunDiskLimit => self.limit
          TargetDiskLimit => self.limits.disk_bytes
          RunTimeout => @runner.RUN_MS.to_int64()
          _ => self.limits.timeout_ms.to_int64()
        },
      ),
      observed: if code == TargetDiskLimit {
        meter.peak
      } else if code == RunDiskLimit {
        None
      } else {
        Some(elapsed.to_int64())
      },
    })
  }
  let raw : @model.RawTarget = {
    id,
    name: meter.name,
    path: meter.path,
    version: meter.version,
    members: meter.members,
    synthetic,
    scope,
    limits: meter.limits,
    disk_peak_bytes: meter.peak,
    observations: stages,
    termination,
  }
  @store.put(evidence + "/complete.json", raw)
  let pkg = materialize(self.out, self.stage, id).unwrap()
  if pkg.outcome == Timeout {
    let stage = stages
      .filter(s => s.timed_out)
      .map(s => s.stage.key())
      .join(",")
    self.write("STOP command_timeout target=\{name} stage=\{stage}")
  }
  self.write("RESULT target=\{name} outcome=\{pkg.outcome.key()}")
  pkg
}
