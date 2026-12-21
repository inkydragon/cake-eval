///|
/// Backend used for target package selection, compilation and tests.
pub const BACKEND = "wasm-gc"

///|
/// Public Mooncakes distribution host for source and tool assets.
pub const DOWNLOAD_ROOT = "https://download.mooncakes.io"

///|
/// Prevent changes to the selected graph in reconstructed workspaces.
pub const FROZEN_FLAG = "--frozen"

///|
/// Wall-time limit for checking the requested toolchain and sandbox.
pub const TOOLCHAIN_PROBE_MS = 5_000

///|
/// Optional utility version probes must not delay evaluation indefinitely.
pub const UTILITY_PROBE_MS = 3_000

///|
/// Timeout per local SHA-256 computation.
pub const CHECKSUM_TIMEOUT_MS = 5_000

///|
/// Bound a single registry metadata lookup.
pub const METADATA_TIMEOUT_MS = 30_000

///|
/// Networked dependency resolution can involve several requests.
pub const DEPENDENCY_TIMEOUT_MS = 60_000

///|
/// Per-archive offline extraction deadline.
pub const EXTRACT_TIMEOUT_MS = 15_000

///|
/// Bound each offline module or package graph query.
pub const WORKSPACE_CHECK_MS = 15_000

///|
/// Wall-time limit for a demo tool bootstrap.
pub const TOOL_BUILD_TIMEOUT_MS = 60_000

///|
/// Outer transfer deadline including retries and process overhead.
pub const DOWNLOAD_TIMEOUT_MS = 95_000

///|
/// Curl timeout per attempt, in seconds.
pub const DOWNLOAD_ATTEMPT_SECONDS = 30

///|
/// Additional curl attempts after a transient error.
pub const DOWNLOAD_RETRIES = 2

///|
/// Maximum simultaneous archive transfers for one target.
pub const DOWNLOAD_CONCURRENCY = 3

///|
/// Per-download source ZIP or tool Wasm limit, independent of the workspace budget.
pub const MAX_ARCHIVE_BYTES = 33_554_432
