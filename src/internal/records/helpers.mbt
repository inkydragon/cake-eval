///|
pub fn reason(
  code : @model.FailureCode,
  source~ : @model.EvidenceSource = CakeEval,
  subject? : String,
) -> @model.FailureReason {
  {
    code,
    source,
    subject,
    module_name: None,
    version: None,
    package_name: None,
    error_code: None,
    file: None,
    location: None,
  }
}

///|
pub fn empty_record() -> @model.ExecutionRecord {
  {
    command: [],
    elapsed_ms: None,
    exit_code: None,
    diagnosis: "",
    log: None,
    truncated: false,
    disk_bytes: None,
    disk_delta_bytes: None,
    log_bytes: None,
  }
}
