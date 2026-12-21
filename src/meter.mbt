///|
/// Target budgets in milliseconds and bytes, independent of command caps.
#derive(@json.FromJson, Eq)
pub struct TargetLimits {
  timeout_ms : Int32
  disk_bytes : Int64
}

///|
pub impl @json.ToJson for TargetLimits with fn to_json(self) {
  {
    "timeout_ms": self.timeout_ms,
    "disk_bytes": byte_count(Some(self.disk_bytes)),
  }
}

///|
fn default_limits() -> TargetLimits {
  { timeout_ms: @runner.TARGET_MS, disk_bytes: @runner.TARGET_BYTES, }
}

///|
/// Configure all targets in one run. The batch budget still applies.
pub fn target_limits(
  timeout_seconds~ : Int32 = @runner.TARGET_MS / 1000,
  disk_mib~ : Int32 = (@runner.TARGET_BYTES / 1048576L).to_int(),
) -> TargetLimits raise {
  guard timeout_seconds > 0 && timeout_seconds <= 2147483 else {
    fail("--target-timeout expects 1..2147483 seconds")
  }
  guard disk_mib > 0 && disk_mib <= @runner.MAX_TARGET_MIB else {
    fail("--target-disk-mib expects 1..10240 MiB")
  }
  {
    timeout_ms: timeout_seconds * 1000,
    disk_bytes: disk_mib.to_int64() * 1048576L,
  }
}

///|
/// The watchdog updates the observed peak. Only stage boundaries advance
/// the baseline, so periodic samples never change the stage delta.
priv struct Meter {
  dir : String
  external : Bool
  stages : Array[Stage]
  mut limits : TargetLimits
  mut previous : Int64?
  mut peak : Int64?
}

///|
fn meter_for(
  dir : String,
  external : Bool,
  limits~ : TargetLimits = default_limits(),
) -> Meter {
  { dir, external, stages: [], limits, previous: None, peak: None, }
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
async fn Meter::snapshot(self : Meter) -> Unit {
  let size = self.measure()
  let i = self.stages.length() - 1
  self.stages[i] = {
    ..self.stages[i],
    disk_bytes: Some(size),
    disk_delta_bytes: self.previous.map(before => size - before),
  }
  self.previous = Some(size)
}
