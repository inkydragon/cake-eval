///|
/// Frozen at batch creation. The caller supplies effective CLI overrides
/// and the disk ceiling measured on this host. No deadline means unlimited.
#derive(Eq, @json.FromJson, @json.ToJson)
pub(all) struct Snapshot {
  resources : Resources
  execution : Execution
  capture : Capture
}

///|
pub fn snapshot(
  target_timeout_ms : Int32,
  target_disk_bytes : Int64,
  run_bytes : Int64,
  run_ms : Int32?,
  workspaces : Array[String],
) -> Snapshot {
  {
    resources: {
      target_timeout_ms,
      target_disk_bytes,
      run_bytes,
      run_ms,
      max_run_disk_bytes: MAX_RUN_DISK_BYTES,
      available_disk_percent: AVAILABLE_DISK_PERCENT.to_int(),
      file_size_percent: FILE_SIZE_PERCENT.to_int(),
      cpu_time_seconds: CPU_TIME_SECONDS,
      open_file_limit: OPEN_FILE_LIMIT,
      sandbox_tmp_bytes: SANDBOX_TMP_BYTES,
      disk_poll_interval_ms: DISK_POLL_INTERVAL_MS,
      disk_sample_attempts: DISK_SAMPLE_ATTEMPTS,
      stat_timeout_ms: STAT_TIMEOUT_MS,
      usage_timeout_ms: USAGE_TIMEOUT_MS,
      kill_grace_seconds: KILL_GRACE_SECONDS,
    },
    execution: {
      workspaces,
      sandbox_build_network: false,
      sandbox_test_network: false,
      backend: BACKEND,
      download_root: DOWNLOAD_ROOT,
      frozen_flag: FROZEN_FLAG,
      toolchain_probe_ms: TOOLCHAIN_PROBE_MS,
      utility_probe_ms: UTILITY_PROBE_MS,
      checksum_timeout_ms: CHECKSUM_TIMEOUT_MS,
      metadata_timeout_ms: METADATA_TIMEOUT_MS,
      dependency_timeout_ms: DEPENDENCY_TIMEOUT_MS,
      extract_timeout_ms: EXTRACT_TIMEOUT_MS,
      workspace_check_ms: WORKSPACE_CHECK_MS,
      tool_build_timeout_ms: TOOL_BUILD_TIMEOUT_MS,
      download_timeout_ms: DOWNLOAD_TIMEOUT_MS,
      download_attempt_seconds: DOWNLOAD_ATTEMPT_SECONDS,
      download_retries: DOWNLOAD_RETRIES,
      download_concurrency: DOWNLOAD_CONCURRENCY,
      max_archive_bytes: MAX_ARCHIVE_BYTES.to_int64(),
    },
    capture: {
      max_stream_bytes: MAX_STREAM_BYTES.to_int64(),
      stream_tail_bytes: STREAM_TAIL_BYTES.to_int64(),
      max_task_events_bytes: MAX_TASK_EVENTS_BYTES.to_int64(),
      task_failure_reserve_bytes: TASK_FAILURE_RESERVE_BYTES.to_int64(),
      max_task_line_bytes: MAX_TASK_LINE_BYTES.to_int64(),
      max_probe_output_bytes: MAX_PROBE_OUTPUT_BYTES.to_int64(),
    },
  }
}

///|
#derive(Eq, @json.FromJson, @json.ToJson)
pub(all) struct Resources {
  target_timeout_ms : Int32
  target_disk_bytes : Int64
  run_bytes : Int64
  run_ms : Int32?
  max_run_disk_bytes : Int64
  available_disk_percent : Int32
  file_size_percent : Int32
  cpu_time_seconds : Int32
  open_file_limit : Int32
  sandbox_tmp_bytes : Int64
  disk_poll_interval_ms : Int32
  disk_sample_attempts : Int32
  stat_timeout_ms : Int32
  usage_timeout_ms : Int32
  kill_grace_seconds : Int32
}

///|
#derive(Eq, @json.FromJson, @json.ToJson)
pub(all) struct Execution {
  workspaces : Array[String]
  sandbox_build_network : Bool
  sandbox_test_network : Bool
  backend : String
  download_root : String
  frozen_flag : String
  toolchain_probe_ms : Int32
  utility_probe_ms : Int32
  checksum_timeout_ms : Int32
  metadata_timeout_ms : Int32
  dependency_timeout_ms : Int32
  extract_timeout_ms : Int32
  workspace_check_ms : Int32
  tool_build_timeout_ms : Int32
  download_timeout_ms : Int32
  download_attempt_seconds : Int32
  download_retries : Int32
  download_concurrency : Int32
  max_archive_bytes : Int64
}

///|
#derive(Eq, @json.FromJson, @json.ToJson)
pub(all) struct Capture {
  max_stream_bytes : Int64
  stream_tail_bytes : Int64
  max_task_events_bytes : Int64
  task_failure_reserve_bytes : Int64
  max_task_line_bytes : Int64
  max_probe_output_bytes : Int64
}
