///|
/// Only the redacted target projection is eligible for publication.
#derive(@json.ToJson)
priv struct Target {
  id : Int32
  name : String
  version : String?
  requested : String?
  origin : String
  scope : String?
  outcome : String
  category : String
  stages : Map[String, String]
  failure : FailureSummary?
  elapsed_ms : Int32?
  tests : Counts?
  disk_peak_bytes : Double?
  limits : Limits?
  detail_chunk : Int32
}

///|
#derive(@json.ToJson)
priv struct FailureSummary {
  stage : String
  step : String?
  reason : String
  subject : String?
  message : String?
}

///|
/// The last failed stage includes resource checks after a command.
fn Package::failure(self : Package) -> FailureSummary? {
  for s in self.stages.rev_iter() {
    if s.status != "failed" {
      continue
    }
    let child = localized(s)
    let focus = child.unwrap_or(s)
    let line = focus.diagnosis.split("\n").next().unwrap_or("")
    return Some({
      stage: s.name,
      step: child.map(t => t.name),
      reason: focus.reason.map(r => r.code).unwrap_or(self.outcome),
      subject: focus.reason.bind(r => r.subject),
      message: if line.is_empty() {
        None
      } else {
        Some(line.to_owned())
      },
    })
  }
  None
}

///|
fn Package::target(
  self : Package,
  source : String,
  id : Int32,
  chunk : Int32,
) -> Target {
  let stages = Map([])
  for s in self.stages {
    stages[s.name] = s.status
  }
  let requested = if self.stages.any(s => {
      s.steps.unwrap_or([]).any(t => t.name == "dependencies")
    }) {
    Some(self.path.split_once("@").map(v => v.1.to_owned()).unwrap_or(""))
  } else {
    None
  }
  {
    id,
    name: self.name,
    version: self.version,
    requested,
    origin: origin(self, source),
    scope: self.scope,
    outcome: self.outcome,
    category: report_category(self.outcome),
    stages,
    failure: self.failure(),
    elapsed_ms: self.elapsed(),
    tests: self.tests,
    disk_peak_bytes: self.disk_peak_bytes,
    limits: self.limits,
    detail_chunk: chunk,
  }
}

///|
/// Fixed columns for stages and steps in format 3. Missing measurements
/// remain null. log_bytes measures the original log, not the published copy.
fn Stage::record(self : Stage) -> Json {
  let log = if self.log is Some(path) && safe_log(path) {
    Some(path)
  } else {
    None
  }
  [
    self.name,
    self.status,
    self.elapsed_ms,
    self.exit_code,
    self.passed_tasks,
    self.reason.map(r => r.code),
    self.reason.bind(r => r.subject),
    self.diagnosis,
    log,
    self.disk_bytes,
    self.disk_delta_bytes,
    self.log_bytes,
    self.steps.unwrap_or([]).map(t => t.record()),
  ]
}

///|
fn Package::detail_record(self : Package, id : Int32) -> Json {
  { "id": id, "path": self.path, "stages": self.stages.map(s => s.record()) }
}
