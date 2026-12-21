///|
#derive(@json.ToJson, @json.FromJson, Eq)
pub struct Counts {
  total : Int32
  passed : Int32
  failed : Int32
  skipped : Int32
  unsupported : Int32?
}

///|
#derive(@json.FromJson)
pub struct Stage {
  name : String
  status : String
  command : Array[String]
  elapsed_ms : Int32?
  prebuild_ms : Int32?
  exit_code : Int32?
  diagnosis : String
  log : String?
  disk_bytes : Int64?
  disk_delta_bytes : Int64?
  log_bytes : Int64?
}

///|
#derive(@json.FromJson)
pub struct Package {
  // Older results did not record provenance or evaluation scope per row.
  synthetic : Bool?
  scope : String?
  version : String?
  name : String
  path : String
  outcome : String
  limits : TargetLimits?
  disk_peak_bytes : Int64?
  stages : Array[Stage]
  tests : Counts?
}

///|
fn count_field(field : StringView, prefix : StringView) -> Int32 raise {
  guard field.strip_prefix(prefix) is Some(n) else { fail("unexpected label") }
  guard !n.is_empty() && n.iter().all(c => c >= '0' && c <= '9') else {
    fail("invalid counter")
  }
  let value = @string.parse_int(n)
  guard value >= 0 else { fail("negative count") }
  value
}

///|
fn parse_counts(line : StringView) -> Counts raise {
  guard line.strip_suffix(".") is Some(text) else { fail("truncated summary") }
  let parts = text.split(", ").collect()
  guard parts.length() >= 3 && parts.length() <= 5 else {
    fail("unexpected summary")
  }
  let total = count_field(parts[0], "Total tests: ")
  let passed = count_field(parts[1], "passed: ")
  let failed = count_field(parts[2], "failed: ")
  let mut skipped = None
  let mut unsupported = None
  for field in parts[3:] {
    if field.has_prefix("skipped: ") && skipped is None {
      skipped = Some(count_field(field, "skipped: "))
    } else if field.has_prefix("unsupported: ") && unsupported is None {
      unsupported = Some(count_field(field, "unsupported: "))
    } else {
      fail("unexpected counter")
    }
  }
  let skipped = skipped.unwrap_or(0)
  guard passed <= total &&
    failed <= total - passed &&
    skipped <= total - passed - failed &&
    total - passed - failed - skipped == unsupported.unwrap_or(0) else {
    fail("inconsistent counts")
  }
  { total, passed, failed, skipped, unsupported, }
}

///|
fn summary(stdout : String) -> Counts? {
  let lines = stdout.trim().split("\n").collect()
  guard lines.length() > 0 else { return None }
  Some(parse_counts(lines[lines.length() - 1].trim())) catch {
    _ => None
  }
}

///|
/// Prefer a location-bearing compiler error, then an assertion, then a
/// tool error. A leading warning or progress line alone is poor evidence.
fn diagnostic(output : String) -> (Bool, String) {
  let mut first = ""
  let mut assertion = None
  let mut error = None
  for raw in output.split("\n") {
    let line = raw.trim()
    if line.is_empty() {
      continue
    }
    if first == "" {
      first = line.to_owned()
    }
    if line.has_prefix("Error:") && error is None {
      error = Some(line.to_owned())
    }
    if !line.has_prefix("{") {
      continue
    }
    let item = @json.parse(line) catch { _ => continue }
    match item {
      {
        "$message_type": "diagnostic",
        "level": "error",
        "path": String(file),
        "loc": String(loc),
        "message": String(msg),
        ..
      } => return (true, "\{@path.Path(file).basename()}:\{loc} \{msg}")
      {
        "package": String(_),
        "filename": String(_),
        "index": String(_),
        "test_name": String(name),
        "message": String(msg),
        ..
      } if assertion is None => assertion = Some("\{name} · \{msg}")
      {
        "$message_type": "diagnostic",
        "level": "error",
        "message": String(msg),
        ..
      } if error is None => error = Some(msg)
      _ => ()
    }
  }
  (false, assertion.unwrap_or(error.unwrap_or(first)))
}

///|
fn classify(
  name : String,
  code : Int32,
  compiler_error : Bool,
  counts : Counts?,
) -> String {
  if compiler_error {
    return if name == "build" { "compile_error" } else { "test_compile_error" }
  }
  if name == "build" {
    return if code == 0 { "built" } else { "build_error" }
  }
  match counts {
    Some({ failed, .. }) if failed > 0 => "test_failure"
    _ if code != 0 => "execution_error"
    Some({ total: 0, .. }) => "no_tests"
    Some({ passed: 0, .. }) => "skipped"
    Some(_) => "passed"
    None => "unknown"
  }
}

///|
#derive(@json.ToJson, @json.FromJson)
pub struct Run {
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

// Derived encoders omit None fields. Preserve null in the report contract.

///|
impl @json.ToJson for Stage with fn to_json(s) {
  {
    "name": s.name,
    "status": s.status,
    "command": s.command,
    "elapsed_ms": nullable(s.elapsed_ms),
    "prebuild_ms": nullable(s.prebuild_ms),
    "exit_code": nullable(s.exit_code),
    "diagnosis": s.diagnosis,
    "log": nullable(s.log),
    "disk_bytes": byte_count(s.disk_bytes),
    "disk_delta_bytes": byte_count(s.disk_delta_bytes),
    "log_bytes": byte_count(s.log_bytes),
  }
}

///|
impl @json.ToJson for Package with fn to_json(p) {
  {
    "synthetic": nullable(p.synthetic),
    "scope": nullable(p.scope),
    "version": nullable(p.version),
    "name": p.name,
    "path": p.path,
    "outcome": p.outcome,
    "stages": p.stages,
    "tests": nullable(p.tests),
    "limits": nullable(p.limits),
    "disk_peak_bytes": byte_count(p.disk_peak_bytes),
  }
}

///|
// Counts within the batch budget are exact JSON numbers. MoonBit's
// default Int64 codec expects decimal strings when reading them back.
fn byte_count(value : Int64?) -> Json {
  match value {
    Some(n) => Json::number(n.to_double())
    None => Json::null()
  }
}

///|
fn[T : @json.ToJson] nullable(v : T?) -> Json {
  match v {
    Some(value) => @json.ToJson::to_json(value)
    None => Json::null()
  }
}

///|
fn decode(text : String) -> Run raise {
  // Derived FromJson expects absent optional fields for None.
  let data = @json.parse(text).transform(
    Replacer((key, v) => {
      match v {
        Null => None
        Number(_, ..) if key == "disk_bytes" ||
          key == "disk_delta_bytes" ||
          key == "log_bytes" ||
          key == "disk_peak_bytes" => Some(Json::string(v.stringify()))
        _ => Some(v)
      }
    }),
  )
  @json.from_json(data)
}

///|
/// Each stage has a fresh /tmp. Generator time is included in wall time.
fn generator_time(stderr : String) -> Int32? {
  let mut total = None
  for line in stderr.split("\n") {
    if line.strip_prefix("cake-eval:yacc-ms=") is Some(value) {
      let ms = count_field(value, "") catch { _ => return None }
      if ms > 15000 {
        return None
      }
      total = Some(total.unwrap_or(0) + ms)
    }
  }
  total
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
priv struct Assessment {
  outcome : String
  diagnosis : String
  tests : Counts?
}

///|
/// The exit code can contradict the test summary. Keep observed counts but
/// classify the command independently. A timed-out summary is incomplete.
fn assess(
  name : String,
  code : Int32,
  stdout : String,
  stderr : String,
  timeout : Bool,
  budget_ms : Int32,
) -> Assessment {
  if timeout {
    return {
      outcome: "timeout",
      diagnosis: "Exceeded \{budget_ms} ms build and test budget",
      tests: None,
    }
  }
  let counts = if name == "test" { summary(stdout) } else { None }
  let (compiler_error, message) = diagnostic(stdout + "\n" + stderr)
  if code != 0 && !compiler_error && counts is None {
    for line in stderr.split("\n") {
      let s = line.trim()
      if s.contains("does not support target backend") ||
        s.has_prefix("Selected package(s) do not support target backend") {
        return {
          outcome: "unsupported_backend",
          diagnosis: s.to_owned(),
          tests: None,
        }
      }
      if s.has_prefix("bwrap:") ||
        s.has_prefix("prlimit:") ||
        s.has_prefix("timeout: failed to run command") {
        return {
          outcome: "environment_error",
          diagnosis: s.to_owned(),
          tests: None,
        }
      }
    }
  }
  let outcome = classify(name, code, compiler_error, counts)
  let diagnosis = match outcome {
    "built" | "passed" => ""
    "unknown" =>
      "未找到有效的测试统计，无法判定测试是否通过。"
    _ if message == "" => "命令退出码 \{code}，没有可用诊断。"
    _ => message
  }
  { outcome, diagnosis, tests: if compiler_error { None } else { counts }, }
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
