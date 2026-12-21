///|
/// Per-command retention limit for each standard stream, in bytes.
pub const MAX_STREAM_BYTES = 1_048_576

///|
/// Keep the final test summary when the stream overflows.
pub const STREAM_TAIL_BYTES = 8_192

///|
/// Independent event journal budget per command.
pub const MAX_TASK_EVENTS_BYTES = 1_048_576

///|
/// Reserve the end of the journal for failures and generator events.
pub const TASK_FAILURE_RESERVE_BYTES = 262_144

///|
/// Discard longer lines instead of buffering unbounded output.
pub const MAX_TASK_LINE_BYTES = 65_536

///|
/// Small version responses from trusted environment probes.
pub const MAX_PROBE_OUTPUT_BYTES = 65_536

///|
/// Raw format 1 readers also accept this separator outside the stream cap.
pub let truncation_marker : Bytes = b"\n[CakeEval: output truncated] "
