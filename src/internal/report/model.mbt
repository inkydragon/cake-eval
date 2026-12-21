// Read-only projection of results.json. The evaluator owns its wire format.

///|
#derive(@json.FromJson)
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
  command : Array[String]
  elapsed_ms : Int32?
  reason : FailureReason?
  prebuild : Prebuild?
  prebuild_ms : Int32?
  exit_code : Int32?
  diagnosis : String
  log : String?
}

///|
#derive(@json.FromJson)
priv struct Package {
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
fn decode(text : String) -> Run raise {
  // Derived FromJson expects absent optional fields for None.
  let data = @json.parse(text).transform(
    Replacer((_, v) => {
      match v {
        Null => None
        _ => Some(v)
      }
    }),
  )
  @json.from_json(data)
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
    Some("cold") => Some(30000)
    Some("warm") => Some(10000)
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
priv struct Prebuild {
  status : String
}

///|
#derive(@json.FromJson)
priv struct FailureReason {
  code : String
  subject : String?
}
