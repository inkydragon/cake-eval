// Read-only projection of results.json. The evaluator owns its wire format.

///|
#derive(@json.FromJson, @json.ToJson)
priv struct Counts {
  passed : Int32
  failed : Int32
  skipped : Int32
  unsupported : Int32?
}

///|
#derive(@json.FromJson)
priv struct Stage {
  name : String
  status : String
  disk_bytes : Double?
  disk_delta_bytes : Double?
  log_bytes : Double?
  passed_tasks : Int32?
  command : Array[String]
  elapsed_ms : Int32?
  reason : FailureReason?
  steps : Array[Stage]?
  exit_code : Int32?
  diagnosis : String
  log : String?
}

///|
#derive(@json.FromJson)
priv struct Package {
  disk_peak_bytes : Double?
  limits : Limits?
  // Older results did not record provenance or evaluation scope per row.
  synthetic : Bool?
  scope : String?
  version : String?
  name : String
  path : String
  outcome : String
  stages : Array[Stage]
  tests : Counts?
}

///|
#derive(@json.FromJson)
priv struct Run {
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
fn project(
  name : String,
  status : @model.Status,
  r : @model.ExecutionRecord,
  reason : @model.FailureReason?,
  tasks : Array[@model.Action],
  published~ : Bool = false,
  steps? : Array[Stage],
) -> Stage {
  let lines = []
  let mut passed = 0
  for a in tasks {
    if published && a.status == Passed {
      passed += 1
    } else {
      lines.push(a.raw_id + " · " + label(a.status.key()))
    }
  }
  let diagnosis = if lines.is_empty() {
    r.diagnosis
  } else {
    r.diagnosis + "\n" + lines.join("\n")
  }
  {
    name,
    status: status.key(),
    disk_bytes: r.disk_bytes.map(v => v.to_double()),
    disk_delta_bytes: r.disk_delta_bytes.map(v => v.to_double()),
    log_bytes: r.log_bytes.map(v => v.to_double()),
    passed_tasks: if passed > 0 {
      Some(passed)
    } else {
      None
    },
    command: r.command,
    diagnosis,
    log: r.log,
    exit_code: r.exit_code,
    elapsed_ms: r.elapsed_ms,
    reason: reason.map(f => {
      code: f.code.key(),
      subject: if f.subject is None {
        f.package_name
      } else {
        f.subject
      },
    }),
    steps,
  }
}

///|
fn decode(text : String, published~ : Bool = false) -> Run raise {
  let run = @records.read_run(text)
  let packages : Array[Package] = run.packages.map(p => {
    let stages = p.stages.map(s => {
      project(
        s.name.key(),
        s.status,
        s.record,
        s.reason,
        s.actions,
        published~,
        steps=s.steps.map(t => {
          project(
            t.name.key(),
            t.status,
            t.record,
            t.reason,
            t.actions,
            published~,
          )
        }),
      )
    })
    if p.termination is Some({ stage: None, detail, .. }) {
      stages.push(
        project(
          "resources",
          Failed,
          { ..@records.empty_record(), diagnosis: detail, },
          None,
          [],
        ),
      )
    }
    {
      name: p.name,
      path: p.path,
      synthetic: p.synthetic,
      scope: p.scope,
      version: p.version,
      outcome: p.outcome.key(),
      disk_peak_bytes: p.disk_peak_bytes.map(v => v.to_double()),
      limits: p.limits.map(l => {
        timeout_ms: l.timeout_ms,
        disk_bytes: l.disk_bytes.to_double(),
      }),
      stages,
      tests: p.tests.map(c => {
        passed: c.passed,
        failed: c.failed,
        skipped: c.skipped,
        unsupported: c.unsupported,
      }),
    }
  })
  let header : Run = @json.from_json(
    @json.ToJson::to_json({ ..run, packages: [], }),
  )
  { ..header, packages, }
}

///|
fn category(key : String) -> String {
  match key {
    "passed" => "passed"
    "no_tests" | "skipped" => key
    "failed"
    | "workspace_error"
    | "resolution_error"
    | "fetch_error"
    | "dependency_error"
    | "install_error"
    | "acquire_error"
    | "compile_error"
    | "test_compile_error"
    | "test_failure"
    | "execution_error"
    | "target_timeout"
    | "target_disk_limit"
    | "run_timeout"
    | "run_disk_limit"
    | "timeout"
    | "unsupported_backend"
    | "environment_error"
    | "build_error" => "failed"
    _ => "unknown"
  }
}

///|
/// Advisory budgets are independent from process timeouts and test outcomes.
fn budget_limit(cache : String?) -> Int32? {
  match cache {
    Some("cold") => Some(COLD_DEMO_MS)
    Some("warm") => Some(WARM_DEMO_MS)
    _ => None
  }
}

///|
fn Package::elapsed(self : Package) -> Int32? {
  let mut total = None
  for stage in self.stages {
    if stage.elapsed_ms is Some(n) {
      total = Some(total.unwrap_or(0) + n)
    }
  }
  total
}

///|
#derive(@json.FromJson)
priv struct FailureReason {
  code : String
  subject : String?
}
