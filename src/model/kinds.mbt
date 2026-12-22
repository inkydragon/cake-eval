///|
/// Stable wire vocabulary for StageKind. Only the codec owns its spelling.
#derive(Eq, @json.ToJson(style="flat", rename_cases="snake_case"), @json.FromJson(style="flat", rename_cases="snake_case"))
pub(all) enum StageKind {
  Install
  Build
  Test
}

///|
pub fn StageKind::key(self : StageKind) -> String {
  guard @json.ToJson::to_json(self) is String(key) else {
    abort("expected string enum")
  }
  key
}

///|
/// Stable wire vocabulary for StepKind. Only the codec owns its spelling.
#derive(Eq, @json.ToJson(style="flat", rename_cases="snake_case"), @json.FromJson(style="flat", rename_cases="snake_case"))
pub(all) enum StepKind {
  Resolve
  Dependencies
  Fetch
  Extract
  Tools
  Workspace
  Plan
  Prebuild
  Compile
  Link
  Execute
  Collect
}

///|
pub fn StepKind::key(self : StepKind) -> String {
  guard @json.ToJson::to_json(self) is String(key) else {
    abort("expected string enum")
  }
  key
}

///|
/// Stable wire vocabulary for Status. Only the codec owns its spelling.
#derive(Eq, @json.ToJson(style="flat", rename_cases="snake_case"), @json.FromJson(style="flat", rename_cases="snake_case"))
pub(all) enum Status {
  Passed
  Failed
  Skipped
  NotRun
  Unknown
}

///|
pub fn Status::key(self : Status) -> String {
  guard @json.ToJson::to_json(self) is String(key) else {
    abort("expected string enum")
  }
  key
}

///|
/// Stable wire vocabulary for Outcome. Only the codec owns its spelling.
#derive(Eq, @json.ToJson(style="flat", rename_cases="snake_case"), @json.FromJson(style="flat", rename_cases="snake_case"))
pub(all) enum Outcome {
  Passed
  Skipped
  NoTests
  Unknown
  ResolutionError
  DependencyError
  FetchError
  InstallError
  AcquireError
  WorkspaceError
  BuildError
  CompileError
  TestCompileError
  ExecutionError
  TestFailure
  UnsupportedBackend
  EnvironmentError
  Timeout
  TargetTimeout
  RunTimeout
  TargetDiskLimit
  RunDiskLimit
}

///|
pub fn Outcome::key(self : Outcome) -> String {
  guard @json.ToJson::to_json(self) is String(key) else {
    abort("expected string enum")
  }
  key
}

///|
/// Stable wire vocabulary for FailureCode. Only the codec owns its spelling.
#derive(Eq, @json.ToJson(style="flat", rename_cases="snake_case"), @json.FromJson(style="flat", rename_cases="snake_case"))
pub(all) enum FailureCode {
  CompilerDiagnostic
  CommandFailed
  UnsupportedManifest
  ManifestError
  MissingTool
  UnsupportedTool
  MissingInput
  PrebuildError
  DependencyError
  FetchError
  ResolutionError
  InstallError
  WorkspaceError
  AcquireError
  TestFailure
  UnsupportedBackend
  EnvironmentError
  Timeout
  TargetTimeout
  RunTimeout
  TargetDiskLimit
  RunDiskLimit
  InvalidSummary
}

///|
pub fn FailureCode::key(self : FailureCode) -> String {
  guard @json.ToJson::to_json(self) is String(key) else {
    abort("expected string enum")
  }
  key
}

///|
/// Stable wire vocabulary for EvidenceSource. Only the codec owns its spelling.
#derive(Eq, @json.ToJson(style="flat", rename_cases="snake_case"), @json.FromJson(style="flat", rename_cases="snake_case"))
pub(all) enum EvidenceSource {
  CakeEval
  MoonAction
  MoonDiagnostic
  MoonTest
  LogPattern
}

///|
pub fn EvidenceSource::key(self : EvidenceSource) -> String {
  guard @json.ToJson::to_json(self) is String(key) else {
    abort("expected string enum")
  }
  key
}

///|
/// Steps are scoped by the parent. Compilation and generation occur in both commands.
pub fn StageKind::allows(self : StageKind, step : StepKind) -> Bool {
  match (self, step) {
    (Install, Resolve | Dependencies | Fetch | Extract | Tools | Workspace)
    | (Build, Plan | Prebuild | Compile | Link)
    | (Test, Prebuild | Compile | Execute | Collect) => true
    _ => false
  }
}

///|
/// A command can succeed with no runnable cases.
pub fn Outcome::status(self : Outcome) -> Status {
  match self {
    Passed | NoTests => Passed
    Skipped => Skipped
    Unknown => Unknown
    _ => Failed
  }
}

///|
/// Module-level reporting category, independent of execution status.
pub fn Outcome::category(self : Outcome) -> String {
  match self {
    TargetTimeout | RunTimeout | TargetDiskLimit | RunDiskLimit | Timeout =>
      "resources"
    UnsupportedBackend | EnvironmentError | NoTests => self.key()
    _ => self.status().key()
  }
}
