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
  mut current : @plan.Target?
  out : String
  stage : String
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
  let roots = [out, ..paths]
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
  for root in roots[1:] {
    available = available.min(@runner.available(root))
  }
  let batch : Batch = {
    log,
    out,
    stage,
    roots,
    deadline,
    limits,
    limit: @runner.disk_limit(available),
    baseline: @runner.usage(roots),
    stop: None,
    current: None,
  }
  let time = if deadline is Some(_) {
    @policy.DEFAULT_RUN_TIMEOUT_MS.to_string()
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
fn Batch::watchdog(self : Batch) -> @budget.Watchdog {
  {
    roots: self.roots,
    baseline: self.baseline,
    limit: self.limit,
    limits: self.limits,
    deadline: self.deadline,
  }
}

///|
async fn Batch::target(
  self : Batch,
  target : @plan.Target,
  dir : String,
  action : async (@collect.Trial) -> Unit,
  external~ : Bool = false,
) -> Package {
  let { id, request: name, synthetic, scope, .. } = target
  self.current = Some(target)
  let evidence = @store.begin(self.out, id, target)
  let start = @bench.monotonic_clock_start()
  let watchdog = self.watchdog()
  let left = watchdog.remaining()
  let meter = @collect.trial(
    dir,
    external,
    { ..self.limits, timeout_ms: left.min(self.limits.timeout_ms), },
    evidence~,
    log=self.log,
  )
  let stages = meter.stages
  meter.name = name
  meter.path = name
  if !synthetic && name.split_once("@") is Some((base, ver)) {
    meter.name = base.to_owned()
    meter.version = Some(ver.to_owned())
  }
  let mut termination : Termination? = None
  let stopped = watchdog.monitor(meter.budget, left, () => action(meter))
  if stopped is Some(reason) {
    let elapsed = @runner.elapsed_ms(start)
    let detail = "\{reason.detail} target=\{name} elapsed_ms=\{elapsed}"
    if reason.code is (RunTimeout | RunDiskLimit) {
      self.stop_run(detail)
    } else {
      self.write("STOP " + detail)
    }
    let active = if stages.last() is Some({ elapsed_ms: None, .. } as o) {
      let used = stages.fold(init=0, fn(n, r) { n + r.elapsed_ms.unwrap_or(0) })
      stages[stages.length() - 1] = {
        ..o,
        end: meter.session.position(),
        elapsed_ms: Some((elapsed - used).max(0)),
      }
      meter.snapshot() catch {
        e =>
          @runner.framework(
            self.log,
            "WARN operation=snapshot id=\{id} target=\{name} error=\{e}",
          )
      }
      Some(o.stage)
    } else {
      None
    }
    termination = Some({ ..reason, stage: active, detail, })
  }
  let raw : @records.RawTarget = {
    id,
    name: meter.name,
    path: meter.path,
    version: meter.version,
    members: meter.members,
    synthetic,
    scope,
    limits: meter.budget.limits,
    disk_peak_bytes: meter.budget.peak,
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
  self.current = None
  pkg
}
