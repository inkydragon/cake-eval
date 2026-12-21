///|
fn default_limits() -> TargetLimits {
  {
    timeout_ms: @policy.DEFAULT_TARGET_TIMEOUT_MS,
    disk_bytes: @policy.DEFAULT_TARGET_DISK_BYTES,
  }
}

///|
/// Configure all targets in one run. The batch budget still applies.
pub fn target_limits(
  timeout_seconds~ : Int32 = @policy.DEFAULT_TARGET_TIMEOUT_MS / 1000,
  disk_mib~ : Int32 = (@policy.DEFAULT_TARGET_DISK_BYTES / 1048576L).to_int(),
) -> TargetLimits raise {
  guard timeout_seconds > 0 && timeout_seconds <= @policy.MAX_TARGET_SECONDS else {
    fail("--target-timeout expects 1..\{@policy.MAX_TARGET_SECONDS} seconds")
  }
  guard disk_mib > 0 && disk_mib <= @policy.MAX_TARGET_DISK_MIB else {
    fail("--target-disk-mib expects 1..\{@policy.MAX_TARGET_DISK_MIB} MiB")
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
  stages : Array[@model.Observation]
  session : @collect.Session
  mut members : Array[String]
  mut version : String?
  mut name : String
  mut path : String
  mut limits : TargetLimits
  mut previous : Int64?
  mut peak : Int64?
}

///|
fn meter_for(
  dir : String,
  external : Bool,
  evidence~ : String = "",
  limits~ : TargetLimits = default_limits(),
) -> Meter {
  {
    dir,
    external,
    session: @collect.session(evidence),
    members: [],
    version: None,
    name: "",
    path: "",
    stages: [],
    limits,
    previous: None,
    peak: None,
  }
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
