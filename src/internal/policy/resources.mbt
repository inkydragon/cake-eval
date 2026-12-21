///|
/// Wall-clock default per target, including preparation. CLI may override.
pub const DEFAULT_TARGET_TIMEOUT_MS = 300_000

///|
/// Default workspace capacity in bytes, excluding the shared archive cache.
pub const DEFAULT_TARGET_DISK_BYTES = 104_857_600L

///|
/// Upper bound on the CLI workspace setting, independent of the batch cap.
pub const MAX_TARGET_DISK_MIB = 10_240

///|
/// Largest whole seconds representable as signed Int32 milliseconds.
pub const MAX_TARGET_SECONDS = 2_147_483

///|
/// Batch wall-clock deadline unless unlimited was requested.
pub const DEFAULT_RUN_TIMEOUT_MS = 3_600_000

///|
/// Absolute batch ceiling including cache and evidence growth.
pub const MAX_RUN_DISK_BYTES = 10_737_418_240L

///|
/// Leave free space for the host and final publication.
pub const AVAILABLE_DISK_PERCENT = 90L

///|
/// RLIMIT_FSIZE as a fraction of the effective workspace capacity.
pub const FILE_SIZE_PERCENT = 60L

///|
/// Per-process CPU seconds, independent of target elapsed time.
pub const CPU_TIME_SECONDS = 300

///|
/// Maximum simultaneous descriptors per sandboxed process.
pub const OPEN_FILE_LIMIT = 512

///|
/// Independent ephemeral tmpfs per command, not the target workspace.
pub const SANDBOX_TMP_BYTES = 536_870_912L

///|
/// Delay between watchdog samples. Brief peaks may escape observation.
pub const DISK_POLL_INTERVAL_MS = 250

///|
/// Retry directory traversal when a concurrent build removes files.
pub const DISK_SAMPLE_ATTEMPTS = 3

///|
/// Bound filesystem capacity probes.
pub const STAT_TIMEOUT_MS = 5_000

///|
/// Bound each recursive directory usage measurement.
pub const USAGE_TIMEOUT_MS = 10_000

///|
/// Grace after GNU timeout signals a process before forcing termination.
pub const KILL_GRACE_SECONDS = 1
