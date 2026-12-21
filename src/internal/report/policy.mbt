///|
/// Published logs must be strictly smaller than this size in MiB, both
/// before and after redaction. Independent of the raw capture ceiling.
pub const DEFAULT_LOG_MIB = 1

///|
/// Include only failed commands unless the publisher explicitly opts in.
pub const DEFAULT_LOG_MODE = "failed"

///|
/// Advisory wall-time baselines for the four-module demo only. Never
/// change evaluation outcomes or cancel work based on these values.
const COLD_DEMO_MS = 30_000

///|
/// Warm runs reuse existing build trees.
const WARM_DEMO_MS = 10_000

///|
/// Individual modules slower than this threshold qualify for a timing note.
const SLOW_MODULE_MS = 3_000
