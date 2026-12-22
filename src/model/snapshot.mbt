///|
/// Effective settings captured at batch creation, including caller overrides.
#derive(Eq, @json.FromJson, @json.ToJson)
pub(all) struct PolicySnapshot {
  resources : ResourcePolicy
  execution : ExecutionPolicy
  capture : CapturePolicy
}

///|
/// Time and storage budgets. An absent run_ms means no batch deadline.
#derive(Eq, @json.FromJson, @json.ToJson)
pub(all) struct ResourcePolicy {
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
pub(all) struct ExecutionPolicy {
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
pub(all) struct CapturePolicy {
  max_stream_bytes : Int64
  stream_tail_bytes : Int64
  max_task_events_bytes : Int64
  task_failure_reserve_bytes : Int64
  max_task_line_bytes : Int64
  max_probe_output_bytes : Int64
}
