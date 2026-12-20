///|
/// The main log is independent of staged reports and survives cancellation.
priv struct Batch {
  deadline : @runner.Budget?
  target_ms : Int32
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
    target_ms: @runner.TARGET_MS,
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
    "START run_ms=\{time} run_bytes=\{batch.limit} available_bytes=\{available} target_ms=\{@runner.TARGET_MS} target_bytes=\{@runner.TARGET_BYTES}",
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
async fn Batch::check_disk(
  self : Batch,
  target : String,
  external : Bool,
  target_base : Int64,
) -> String? {
  let (size, capacity) = if external &&
    @env.get_env_var("CAKE_EVAL_SCRATCH") is Some(_) {
    @runner.scratch_usage(target)
  } else {
    (@runner.usage([target]), @runner.TARGET_BYTES)
  }
  let persistent = @runner.usage(self.roots)
  let used = (persistent - self.baseline).max(0L) +
    (if external { size } else { 0L })
  if used >= self.limit || (size >= capacity && capacity < @runner.TARGET_BYTES) {
    return Some("run_disk_limit used_bytes=\{used} limit_bytes=\{self.limit}")
  }
  // Include new cache entries, tool output and logs. Reused trees are
  // already part of the persistent roots and must not be counted twice.
  let target_used = if external {
    size + (persistent - target_base).max(0L)
  } else {
    size.max(persistent - target_base)
  }
  if target_used >= @runner.TARGET_BYTES {
    return Some(
      "target_disk_limit used_bytes=\{target_used} limit_bytes=\{@runner.TARGET_BYTES}",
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
) -> Package {
  let code = reason.split(" ").collect()[0].to_owned()
  let (display, version) = if !synthetic &&
    name.split_once("@") is Some((module_name, ver)) {
    (module_name.to_owned(), Some(ver.to_owned()))
  } else {
    (name, None)
  }
  {
    name: display,
    path: name,
    scope: Some(scope),
    synthetic: Some(synthetic),
    version,
    tests: None,
    outcome: code,
    stages: [
      {
        ..not_run("resources"),
        status: "failed",
        diagnosis: reason,
        elapsed_ms: Some(elapsed),
      },
    ],
  }
}

///|
/// The enclosing timeout cancels even a blocked fetch or a parallel task
/// group. A final snapshot catches short commands between monitor samples.
async fn Batch::target(
  self : Batch,
  name : String,
  dir : String,
  action : async () -> Package,
  external~ : Bool = false,
  synthetic~ : Bool = false,
  scope~ : String = "module",
) -> Package {
  let start = @bench.monotonic_clock_start()
  let left = self.deadline.map(d => d.remaining()).unwrap_or(self.target_ms + 1)
  let ms = left.min(self.target_ms)
  let mut stopped : String? = None
  let mut result : Package? = None
  let completed = if ms <= 0 {
    None
  } else {
    @async.with_timeout_opt(ms, () => {
      let target_base = @runner.usage(self.roots) -
        (if external { 0L } else { @runner.usage([dir]) })
      stopped = self.check_disk(dir, external, target_base)
      if stopped is None {
        @async.with_task_group() <| group => {
          group.spawn_bg(no_wait=true, () => {
            while true {
              @async.sleep(250)
              if self.check_disk(dir, external, target_base) is Some(reason) {
                stopped = Some(reason)
                group.return_immediately()
                break
              }
            }
          })
          result = Some(action())
        }
        if stopped is None {
          stopped = self.check_disk(dir, external, target_base)
        }
      }
    })
  }
  if completed is None {
    stopped = Some(
      if left <= self.target_ms {
        "run_timeout limit_ms=\{@runner.RUN_MS}"
      } else {
        "target_timeout limit_ms=\{self.target_ms}"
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
    return interrupted(name, scope, synthetic, detail, elapsed)
  }
  let pkg = result.unwrap()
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
