///|
/// Stable identities. Unknown Moon actions retain their complete spelling.
#derive(Eq)
pub(all) enum MoonActionKind {
  RunPrebuild
  BuildCore
  BuildCStub
  CompileGeneratedC
  LinkCore
  LinkWasmObjects
  MakeExecutable
  GenerateTestInfo
  GenerateTestDriver
  Other(String)
}

///|
pub fn MoonActionKind::parse(s : String) -> MoonActionKind {
  match s {
    "RunPrebuild" => RunPrebuild
    "BuildCore" => BuildCore
    "BuildCStub" => BuildCStub
    "CompileGeneratedC" => CompileGeneratedC
    "LinkCore" => LinkCore
    "LinkWasmObjects" => LinkWasmObjects
    "MakeExecutable" => MakeExecutable
    "GenerateTestInfo" => GenerateTestInfo
    "GenerateTestDriver" => GenerateTestDriver
    _ => Other(s)
  }
}

///|
pub impl @json.ToJson for MoonActionKind with fn to_json(self) {
  Json::string(
    match self {
      RunPrebuild => "RunPrebuild"
      BuildCore => "BuildCore"
      BuildCStub => "BuildCStub"
      CompileGeneratedC => "CompileGeneratedC"
      LinkCore => "LinkCore"
      LinkWasmObjects => "LinkWasmObjects"
      MakeExecutable => "MakeExecutable"
      GenerateTestInfo => "GenerateTestInfo"
      GenerateTestDriver => "GenerateTestDriver"
      Other(s) => s
    },
  )
}

///|
pub impl @json.FromJson for MoonActionKind with fn from_json(j, ctx) {
  MoonActionKind::parse(@json.FromJson::from_json(j, ctx))
}

///|
/// Moon may introduce new target kinds without changing our stage vocabulary.
#derive(Eq)
pub(all) enum MoonTargetKind {
  Source
  InlineTest
  WhiteboxTest
  BlackboxTest
  Other(String)
}

///|
pub fn MoonTargetKind::parse(s : String) -> MoonTargetKind {
  match s {
    "Source" => Source
    "InlineTest" => InlineTest
    "WhiteboxTest" => WhiteboxTest
    "BlackboxTest" => BlackboxTest
    _ => Other(s)
  }
}

///|
pub impl @json.ToJson for MoonTargetKind with fn to_json(self) {
  Json::string(
    match self {
      Source => "Source"
      InlineTest => "InlineTest"
      WhiteboxTest => "WhiteboxTest"
      BlackboxTest => "BlackboxTest"
      Other(s) => s
    },
  )
}

///|
pub impl @json.FromJson for MoonTargetKind with fn from_json(j, ctx) {
  MoonTargetKind::parse(@json.FromJson::from_json(j, ctx))
}

///|
/// One test summary. Unsupported cases are separate from skipped cases.
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct Counts {
  total : Int32
  passed : Int32
  failed : Int32
  skipped : Int32
  unsupported : Int32?
}

///|
/// Effective target wall-clock and workspace budgets.
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct TargetLimits {
  timeout_ms : Int32
  disk_bytes : Int64
}

///|
/// A cause and its direct evidence. Optional fields are absent when not observed.
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct FailureReason {
  code : FailureCode
  source : EvidenceSource
  // Affected dependency, tool or input.
  subject : String?
  module_name : String?
  version : String?
  package_name : String?
  // Compiler code, file and location from the same diagnostic.
  error_code : Int32?
  file : String?
  location : String?
}

///|
pub fn reason(
  code : FailureCode,
  source~ : EvidenceSource = CakeEval,
  subject? : String,
) -> FailureReason {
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
/// Native build action evidence, scoped to a single command.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Action {
  kind : MoonActionKind
  // Original n2 location, including task index and target when present.
  raw_id : String
  package_name : String?
  // Moon target identity, including future target kinds.
  target : MoonTargetKind?
  status : Status
  elapsed_ms : Int32?
  exit_code : Int32?
  diagnosis : String?
}

///|
/// One observed operation. Only the owner records the log and its size.
/// Disk usage is sampled at completion. The signed delta may be negative.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct ExecutionRecord {
  // Logical command for this operation. Empty for aggregate records.
  command : Array[String]
  elapsed_ms : Int32?
  exit_code : Int32?
  diagnosis : String
  // Relative to results.json. Only the owner has a path.
  log : String?
  // At least one stream or task journal reached its retention cap.
  truncated : Bool
  // Workspace bytes measured at the end of the operation.
  disk_bytes : Int64?
  // Signed change since the previous boundary, excluding shared cache.
  disk_delta_bytes : Int64?
  // Actual byte length of the materialized local log.
  log_bytes : Int64?
}

///|
pub fn empty_record() -> ExecutionRecord {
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

///|
/// Observed subdivision. No entry is created solely because a rule exists.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Step {
  name : StepKind
  status : Status
  record : ExecutionRecord
  reason : FailureReason?
  actions : Array[Action]
}

///|
/// One of the three user-facing phases. Its elapsed time includes children.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Stage {
  name : StageKind
  status : Status
  record : ExecutionRecord
  // Only for failures not localized to one step.
  reason : FailureReason?
  steps : Array[Step]
  // Unmapped tasks stay attached to the command.
  actions : Array[Action]
}

///|
/// The original target identity is stable across analysis passes.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Package {
  synthetic : Bool?
  scope : String?
  version : String?
  name : String
  path : String
  outcome : Outcome
  limits : TargetLimits?
  // Sampled maximum, not a hard upper bound.
  disk_peak_bytes : Int64?
  stages : Array[Stage]
  // Absent for unexecuted tests or incomplete summaries.
  tests : Counts?
  termination : Termination?
}

///|
/// An external stop can also occur between commands.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Termination {
  code : Outcome
  stage : StageKind?
  detail : String
  // Milliseconds for a timeout, bytes for a disk limit.
  limit : Int64?
  observed : Int64?
}

///|
/// Fixed host observations captured before the first target.
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct Environment {
  // Effective execution policy, absent from early format-2 captures.
  policy : @policy.Snapshot?
  toolchain : String
  moon : String
  moonc : String
  moonrun : String
  core : String?
  host : String?
  utilities : Map[String, String]
  backend : String
  options : Array[String]
  limits : TargetLimits
  run_bytes : Int64
  run_ms : Int32?
}

///|
/// One analyzed run. Times in ms, sizes in bytes. Preserve the original
/// toolchain even if the analysis is run on a different machine.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Run {
  format : Int32
  // Version which derived these conclusions, independent of the collector.
  analyzer_version : String?
  environment : Environment?
  cake_eval_version : String?
  termination : String?
  source : String
  toolchain : String
  backend : String
  started_ms : String
  elapsed_ms : Int32?
  preparation_ms : Int32?
  archive_ms : Int32?
  unpack_ms : Int32?
  bootstrap_ms : Int32?
  community_ms : Int32?
  cache_state : String?
  packages : Array[Package]
}

///|
/// MoonBit's default Int64 codec uses strings. Keep bounded byte fields numeric.
pub fn[T : @json.ToJson] encode(value : T) -> String {
  @json.ToJson::to_json(value).stringify(
    indent=2,
    replacer=Replacer((key, j) => {
      if key.has_suffix("_bytes") && j is String(s) {
        let n = @string.parse_int64(s) catch { _ => return Some(j) }
        return Some(Json::number(n.to_double()))
      }
      Some(j)
    }),
  )
}

///|
pub fn[T : @json.FromJson] decode(text : String) -> T raise {
  @json.from_json(
    @json.parse(text).transform(
      Replacer((key, j) => {
        if key.has_suffix("_bytes") &&
          j is Number(n, ..) &&
          n == n.to_int64().to_double() {
          return Some(Json::string(n.to_int64().to_string()))
        }
        Some(j)
      }),
    ),
  )
}

///|
pub fn read_run(text : String) -> Run raise {
  guard @json.parse(text) is { "format": 2, .. } else {
    fail("Expected CakeEval results format 2")
  }
  let run : Run = decode(text)
  for p in run.packages {
    guard p.stages
      is [{ name: Install, .. }, { name: Build, .. }, { name: Test, .. }] else {
      fail("Invalid stage order")
    }
    for s in p.stages {
      guard s.steps.all(t => s.name.allows(t.name)) else {
        fail("Invalid step for " + s.name.key())
      }
    }
  }
  run
}
