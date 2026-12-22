///|
/// Text decoded from a single sealed operation. The analyzer does no I/O.
pub(all) struct Evidence {
  stdout : String
  stderr : String
  tasks : String
  truncated : Bool
  log : String?
  log_bytes : Int64?
}

///|
fn record(
  o : @records.Observation,
  e : Evidence,
  diagnosis : String,
) -> @model.ExecutionRecord {
  {
    command: o.command,
    elapsed_ms: o.elapsed_ms,
    exit_code: o.exit_code,
    diagnosis: if e.truncated {
      diagnosis + " [日志已截断]"
    } else {
      diagnosis
    },
    truncated: e.truncated,
    log: e.log,
    log_bytes: e.log_bytes,
    disk_bytes: o.disk_bytes,
    disk_delta_bytes: o.disk_delta_bytes,
  }
}

///|
fn blank(name : @model.StageKind) -> @model.Stage {
  {
    name,
    status: NotRun,
    reason: None,
    record: @records.empty_record(),
    steps: [],
    actions: [],
  }
}

///|
fn failure(outcome : @model.Outcome) -> FailureReason? {
  let code : @model.FailureCode = match outcome {
    Passed | NoTests | Skipped => return None
    Unknown => InvalidSummary
    ResolutionError => ResolutionError
    DependencyError => DependencyError
    FetchError => FetchError
    InstallError => InstallError
    WorkspaceError => WorkspaceError
    AcquireError => AcquireError
    Timeout => Timeout
    RunTimeout => RunTimeout
    TargetTimeout => TargetTimeout
    RunDiskLimit => RunDiskLimit
    TargetDiskLimit => TargetDiskLimit
    TestFailure => return Some(@records.reason(TestFailure, source=MoonTest))
    UnsupportedBackend =>
      return Some(@records.reason(UnsupportedBackend, source=LogPattern))
    EnvironmentError =>
      return Some(@records.reason(EnvironmentError, source=LogPattern))
    _ => CommandFailed
  }
  Some(@records.reason(code))
}

///|
fn install(
  o : @records.Observation,
  e : Evidence,
  members : Array[String],
) -> (@model.StepKind?, @model.Outcome, String, FailureReason?) {
  if o.timed_out {
    return (o.step, Timeout, "安装命令超时", failure(Timeout))
  }
  if o.requests is Some(requests) && o.exit_code is Some(code) {
    let (step, outcome, msg) = registry_failure(
      code,
      e.stdout + "\n" + e.stderr,
      requests,
    )
    let control = if outcome == DependencyError &&
      o.control is Some(c) &&
      c != "" &&
      requests.any(p => p.has_prefix("404 ") && p.has_suffix("version=0.1.0")) {
      "\n包源对照：0.0.9 元数据返回 200，请求的 0.1.0 返回 404。单凭工具链诊断无法区分缺失与权限不足。"
    } else {
      ""
    }
    return (
      step,
      outcome,
      msg + control,
      failure(outcome).map(r => { ..r, source: LogPattern, }),
    )
  }
  guard o.error is Some(msg) else { return (o.step, Passed, "", None) }
  let outcome : @model.Outcome = match o.step {
    Some(Resolve) => ResolutionError
    Some(Dependencies) => DependencyError
    Some(Fetch) => FetchError
    Some(Workspace) => WorkspaceError
    _ => InstallError
  }
  if o.step == Some(Workspace) {
    let (diagnosis, reason) = workspace_diagnosis(msg, members)
    if reason is Some(_) {
      return (o.step, outcome, diagnosis, reason)
    }
  }
  (o.step, outcome, msg, failure(outcome))
}

///|
fn command(
  o : @records.Observation,
  e : Evidence,
  ms : Int32,
  unavailable_tools~ : Array[String] = [],
  backend~ : String = @policy.BACKEND,
) -> (@model.Stage, Assessment) {
  let code = o.exit_code.unwrap_or(-1)
  let result = assess(
    o.stage,
    code,
    e.stdout,
    e.stderr,
    o.timed_out,
    ms,
    backend~,
  )
  let outcome = result.outcome
  let status = outcome.status()
  let timing = generator_time(e.stderr)
  let pre = prebuild_observation(
    if e.truncated {
      e.stderr + "\n" + e.tasks
    } else {
      e.stderr
    },
    code,
    timing is Some(_),
  )
  let all = actions(e.tasks)
  let failures = all.filter(a => a.status == Failed)
  let mut step : @model.StepKind? = match outcome {
    CompileError | TestCompileError => Some(Compile)
    TestFailure => Some(Execute)
    Unknown if o.stage == Test => Some(Collect)
    UnsupportedBackend if o.stage == Build =>
      if diagnostic(e.stdout + "\n" + e.stderr).0 {
        Some(Compile)
      } else {
        Some(Plan)
      }
    BuildError | ExecutionError if pre is Some({ status: Failed, }) =>
      Some(Prebuild)
    _ => None
  }
  if !failures.is_empty() &&
    outcome is (BuildError | ExecutionError | CompileError | TestCompileError) {
    let first = group(o.stage, failures[0].kind)
    step = if failures.all(a => group(o.stage, a.kind) == first) {
      first
    } else {
      None
    }
  }
  let reason = if step == Some(Prebuild) {
    Some(prebuild_reason(e.stderr))
  } else if outcome is (CompileError | TestCompileError) {
    Some(compiler_reason(e.stdout + "\n" + e.stderr))
  } else if failures.length() == 1 && step is Some(_) {
    failure(outcome).map(r => {
      ..r,
      source: MoonAction,
      package_name: failures[0].package_name,
    })
  } else {
    failure(outcome)
  }
  // A target can print the same marker. Require our own matching
  // installation observation as well as a failed prebuild.
  let result = if reason
    is Some({ code: UnsupportedTool, subject: Some(tool), .. }) &&
    unavailable_tools.contains(tool) &&
    outcome is (BuildError | ExecutionError) {
    {
      ..result,
      outcome: EnvironmentError,
      diagnosis: "预构建工具不可用 · " + tool,
    }
  } else {
    result
  }
  let steps : Array[@model.Step] = []
  let order : Array[@model.StepKind] = if o.stage == Build {
    [Plan, Prebuild, Compile, Link]
  } else {
    [Prebuild, Compile, Execute, Collect]
  }
  for name in order {
    let subset = all.filter(a => group(o.stage, a.kind) == Some(name))
    let matched = step == Some(name)
    let state : @model.Status = if matched {
      status
    } else if subset.any(a => a.status == Failed) {
      Failed
    } else if !subset.is_empty() {
      if subset.all(a => a.status == Passed) {
        Passed
      } else {
        Unknown
      }
    } else if name == Prebuild && pre is Some(p) {
      p.status
    } else if name == Collect && result.tests is Some(_) {
      Passed
    } else if name == Execute &&
      result.tests is Some(c) &&
      c.passed + c.failed > 0 {
      Passed
    } else {
      continue
    }
    steps.push({
      name,
      status: state,
      reason: if matched {
        reason
      } else {
        None
      },
      actions: subset,
      record: {
        ..@records.empty_record(),
        elapsed_ms: if name == Prebuild {
          timing
        } else {
          None
        },
      },
    })
  }
  (
    {
      name: o.stage,
      status,
      steps,
      record: record(o, e, result.diagnosis),
      reason: if step is None {
        reason
      } else {
        None
      },
      actions: all.filter(a => group(o.stage, a.kind) is None),
    },
    result,
  )
}

///|
/// Recompute everything from direct observations. Stop evidence takes
/// precedence over a child exit code, including between-command stops.
pub fn analyze(
  t : @records.RawTarget,
  inputs : Array[Evidence],
  backend~ : String = @policy.BACKEND,
) -> @model.Package raise {
  guard inputs.length() == t.observations.length() else {
    fail("Missing evidence")
  }
  let stages = [blank(Install), blank(Build), blank(Test)]
  let mut outcome : @model.Outcome = Unknown
  let mut tests = None
  let mut unavailable_tools = []
  for i, o in t.observations {
    let e = inputs[i]
    if o.stage == Install {
      if o.step == Some(Tools) {
        unavailable_tools = o.unavailable_tools.unwrap_or([])
      }
      let (step, result, msg, reason) = install(o, e, t.members)
      outcome = result
      let r = record(o, e, msg)
      let status = outcome.status()
      let s = stages[0]
      if step is Some(name) {
        s.steps.push({ name, status, record: r, reason, actions: [], })
        let before = s.record
        stages[0] = {
          ..s,
          status,
          record: {
            ..before,
            elapsed_ms: Some(
              before.elapsed_ms.unwrap_or(0) + r.elapsed_ms.unwrap_or(0),
            ),
            disk_bytes: r.disk_bytes,
            disk_delta_bytes: r.disk_delta_bytes.map(n => {
              n + before.disk_delta_bytes.unwrap_or(0L)
            }),
          },
        }
      } else {
        stages[0] = { ..s, status, record: r, reason, }
      }
    } else {
      let (s, a) = command(
        o,
        e,
        t.limits.timeout_ms,
        backend~,
        unavailable_tools~,
      )
      stages[if o.stage == Build { 1 } else { 2 }] = s
      outcome = a.outcome
      tests = a.tests
    }
  }
  if t.termination is Some(stop) {
    outcome = stop.code
    // A full tmpfs can make the command exit before the watchdog's final
    // sample. Attribute only a failed command measured at the target cap.
    let stage = if stop.stage is None &&
      stop.code == TargetDiskLimit &&
      stop.limit is Some(cap) &&
      cap == t.limits.disk_bytes &&
      t.observations.last()
      is Some({ stage, exit_code: Some(exit), disk_bytes, .. }) &&
      exit != 0 &&
      // Cancellation can interrupt the stage snapshot after recording its exit.
      disk_bytes.unwrap_or(stop.observed.unwrap_or(0L)) >= cap {
      Some(stage)
    } else {
      stop.stage
    }
    if stage is Some(k) {
      let i = match k {
        Install => 0
        Build => 1
        Test => 2
      }
      let s = stages[i]
      let cause = failure(outcome)
      let child = k == Install && !s.steps.is_empty()
      if !child {
        // Keep task evidence but do not repeat an inferred generic failure.
        for j, step in s.steps {
          if step.reason is Some({ code: CommandFailed, .. }) {
            s.steps[j] = { ..step, reason: None, }
          }
        }
      }
      if child {
        let j = s.steps.length() - 1
        let op = s.steps[j]
        s.steps[j] = {
          ..op,
          status: Failed,
          reason: cause,
          record: { ..op.record, diagnosis: stop.detail, },
        }
      }
      stages[i] = {
        ..s,
        status: Failed,
        reason: if child {
          None
        } else {
          cause
        },
        record: if child {
          s.record
        } else {
          { ..s.record, diagnosis: stop.detail, }
        },
      }
      if k == Test {
        tests = None
      }
    }
  }
  {
    name: t.name,
    path: t.path,
    synthetic: Some(t.synthetic),
    scope: Some(t.scope),
    version: t.version,
    stages,
    outcome,
    limits: Some(t.limits),
    disk_peak_bytes: t.disk_peak_bytes,
    tests,
    termination: t.termination,
  }
}
