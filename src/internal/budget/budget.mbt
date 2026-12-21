///|
using @model {type TargetLimits, type Termination, type Outcome}

///|
/// Sampling may raise the observed peak. Only boundaries advance the delta.
pub struct Meter {
  priv dir : String
  priv external : Bool
  mut limits : TargetLimits
  mut previous : Int64?
  mut peak : Int64?
}

///|
pub fn meter(dir : String, external : Bool, limits : TargetLimits) -> Meter {
  { dir, external, limits, previous: None, peak: None, }
}

///|
async fn Meter::measure(self : Meter) -> Int64 {
  let size = if self.external &&
    @env.get_env_var("CAKE_EVAL_SCRATCH") is Some(_) {
    let (used, capacity) = @runner.scratch_usage(
      self.dir,
      max_bytes=self.limits.disk_bytes,
    )
    self.limits = { ..self.limits, disk_bytes: capacity, }
    used
  } else {
    @runner.usage([self.dir])
  }
  self.peak = Some(self.peak.unwrap_or(0L).max(size))
  size
}

///|
pub async fn Meter::boundary(self : Meter) -> (Int64, Int64?) {
  let size = self.measure()
  let delta = self.previous.map(n => size - n)
  self.previous = Some(size)
  (size, delta)
}

///|
/// Persistent growth is charged once. A separate mount adds its live usage.
pub(all) struct Watchdog {
  roots : Array[String]
  baseline : Int64
  limit : Int64
  limits : TargetLimits
  deadline : @runner.Budget?
}

///|
pub fn Watchdog::remaining(self : Watchdog) -> Int32 {
  self.deadline.map(d => d.remaining()).unwrap_or(self.limits.timeout_ms + 1)
}

///|
pub async fn Watchdog::check_disk(
  self : Watchdog,
  meter : Meter,
) -> Termination? {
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
    return Some({
      code: RunDiskLimit,
      stage: None,
      limit: Some(self.limit),
      observed: Some(used),
      detail: "run_disk_limit used_bytes=\{used} limit_bytes=\{self.limit}",
    })
  }
  // Cache misses and shared tool preparation must not change a target's
  // allowance. Their allocation is still charged to the batch above.
  if size >= self.limits.disk_bytes {
    return Some({
      code: TargetDiskLimit,
      stage: None,
      limit: Some(self.limits.disk_bytes),
      observed: Some(size),
      detail: "target_disk_limit used_bytes=\{size} limit_bytes=\{self.limits.disk_bytes}",
    })
  }
  None
}

///|
/// The enclosing timeout cancels even a blocked fetch or a parallel task
/// group. A final snapshot catches short commands between monitor samples.
pub async fn Watchdog::monitor(
  self : Watchdog,
  meter : Meter,
  left : Int32,
  action : async () -> Unit,
) -> Termination? {
  let start = @bench.monotonic_clock_start()
  let ms = meter.limits.timeout_ms
  let mut stopped : Termination? = None
  let completed = if ms <= 0 {
    None
  } else {
    @async.with_timeout_opt(ms, () => {
      stopped = self.check_disk(meter)
      if stopped is None {
        @async.with_task_group() <| group => {
          group.spawn_bg(no_wait=true, () => {
            while true {
              @async.sleep(@policy.DISK_POLL_INTERVAL_MS)
              if self.check_disk(meter) is Some(reason) {
                stopped = Some(reason)
                group.return_immediately()
                break
              }
            }
          })
          action()
        }
        if stopped is None {
          stopped = self.check_disk(meter)
        }
      }
    })
  }
  if completed is None {
    let batch = left <= self.limits.timeout_ms
    let code : Outcome = if batch { RunTimeout } else { TargetTimeout }
    let limit = if batch {
      @policy.DEFAULT_RUN_TIMEOUT_MS
    } else {
      self.limits.timeout_ms
    }
    let used = if batch {
      limit - left + @runner.elapsed_ms(start)
    } else {
      @runner.elapsed_ms(start)
    }
    stopped = Some({
      code,
      stage: None,
      limit: Some(limit.to_int64()),
      observed: Some(used.to_int64()),
      detail: "\{code.key()} limit_ms=\{limit}",
    })
  }
  stopped
}
