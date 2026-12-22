///|
/// Per-target builder. Monitoring is delegated to the budget package.
pub(all) struct Trial {
  budget : @budget.Meter
  stages : Array[@records.Observation]
  session : Session
  mut members : Array[String]
  mut name : String
  mut path : String
  mut version : String?
}

///|
pub fn trial(
  dir : String,
  external : Bool,
  limits : @model.TargetLimits,
  evidence~ : String,
  log~ : String = "",
) -> Trial {
  {
    budget: @budget.meter(dir, external, limits),
    stages: [],
    session: session(evidence, log~),
    members: [],
    name: "",
    path: "",
    version: None,
  }
}

///|
pub async fn Trial::snapshot(self : Trial) -> Unit {
  let (size, delta) = self.budget.boundary()
  let i = self.stages.length() - 1
  self.stages[i] = {
    ..self.stages[i],
    disk_bytes: Some(size),
    disk_delta_bytes: delta,
  }
}
