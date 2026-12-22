///|
/// A directly observed command or a CakeEval preparation operation.
/// A missing step means only the parent command is known. `error` is
/// the original preparation exception, never the analyzer's explanation.
#derive(@json.FromJson, @json.ToJson)
pub(all) struct Observation {
  stage : @model.StageKind
  step : @model.StepKind?
  command : Array[String]
  elapsed_ms : Int32?
  exit_code : Int32?
  timed_out : Bool
  error : String?
  disk_bytes : Int64?
  disk_delta_bytes : Int64?
  // Registry observations exclude the independent positive control.
  requests : Array[String]?
  control : String?
  // Literal requests for which the offline adapter has no verified asset.
  unavailable_tools : Array[String]?
  // Command IDs, inclusive start and exclusive end.
  first : Int32
  end : Int32
  notes : String
}

///|
pub fn observation(
  stage : @model.StageKind,
  first : Int32,
  step? : @model.StepKind,
) -> Observation {
  {
    stage,
    step,
    first,
    end: first,
    command: [],
    elapsed_ms: None,
    exit_code: None,
    timed_out: false,
    error: None,
    disk_bytes: None,
    disk_delta_bytes: None,
    requests: None,
    control: None,
    unavailable_tools: None,
    notes: "",
  }
}

///|
/// Sealed input to the analyzer. Members are ordered by workspace index.
#derive(@json.FromJson, @json.ToJson)
pub(all) struct RawTarget {
  id : Int32
  name : String
  path : String
  scope : String
  synthetic : Bool
  version : String?
  members : Array[String]
  limits : @model.TargetLimits
  disk_peak_bytes : Int64?
  observations : Array[Observation]
  termination : @model.Termination?
}

///|
/// A command has its own stream files. Archive payloads are excluded.
#derive(@json.FromJson, @json.ToJson)
pub(all) struct CommandInfo {
  id : Int32
  argv : Array[String]
  context : String
  timeout_ms : Int32
  elapsed_ms : Int32?
  exit_code : Int32?
  stdout_truncated : Bool
  stderr_truncated : Bool
  tasks_truncated : Bool
  archive_bytes : Int64?
}

///|
/// Header has no packages. Completed targets are enumerated independently
/// so a killed writer never needs to repair a shared package array.
#derive(@json.FromJson, @json.ToJson)
pub(all) struct Manifest {
  format : Int32
  header : @model.Run
  expected : Int32
  finished : Bool
}
