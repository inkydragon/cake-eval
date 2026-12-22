///|
pub using @model {
  type Input,
  type PolicySnapshot,
  type ResourcePolicy,
  type ExecutionPolicy,
  type CapturePolicy,
  type Counts,
  type Stage,
  type Package,
  type Run,
  type TargetLimits,
  type Outcome,
  type Status,
  type StageKind,
  type StepKind,
  type FailureReason,
  type Step,
  type Action,
  type ExecutionRecord,
  type Environment,
  type Termination,
  type FailureCode,
  type EvidenceSource,
  type MoonActionKind,
  type MoonTargetKind,
}

///|
/// Prepare the pinned offline demonstration cache with the chosen toolchain.
pub async fn prepare(cache~ : String, toolchain~ : String) -> Unit {
  @fixtures.prepare(cache~, toolchain~)
}

///|
/// Rebuild `out/index.html` from a saved `results.json` without running MoonBit.
/// Links are relative to the original logs. Moving just the HTML breaks them.
pub async fn report(input : String, out~ : String) -> Unit {
  @report.report(input, out~)
}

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
