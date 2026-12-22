///|
using @model {type Counts, type FailureReason}

///|
using @records {valid_token}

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
  name : @model.StageKind,
  code : Int32,
  compiler_error : Bool,
  counts : Counts?,
) -> @model.Outcome {
  if compiler_error {
    return if name == Build { CompileError } else { TestCompileError }
  }
  if name == Build {
    return if code == 0 { Passed } else { BuildError }
  }
  match counts {
    Some({ failed, .. }) if failed > 0 => TestFailure
    _ if code != 0 => ExecutionError
    Some({ total: 0, .. }) => NoTests
    Some({ passed: 0, .. }) => Skipped
    Some(_) => Passed
    None => Unknown
  }
}

///|
/// Each stage has a fresh /tmp. Generator time is included in wall time.
fn generator_time(stderr : String) -> Int32? {
  let mut total = None
  for line in stderr.split("\n") {
    let timing = match line.strip_prefix("cake-eval:tool-ms=") {
      Some(v) => Some(v)
      None => line.strip_prefix("cake-eval:yacc-ms=")
    }
    if timing is Some(value) {
      let ms = count_field(value, "") catch { _ => return None }
      if ms > 2147483647 - total.unwrap_or(0) {
        return None
      }
      total = Some(total.unwrap_or(0) + ms)
    }
  }
  total
}

///|
priv struct Assessment {
  outcome : @model.Outcome
  diagnosis : String
  tests : Counts?
}

///|
/// The exit code can contradict the test summary. Keep observed counts but
/// classify the command independently. A timed-out summary is incomplete.
fn assess(
  name : @model.StageKind,
  code : Int32,
  stdout : String,
  stderr : String,
  timeout : Bool,
  budget_ms : Int32,
  backend~ : String = @policy.BACKEND,
) -> Assessment {
  if timeout {
    return {
      outcome: Timeout,
      diagnosis: "Exceeded \{budget_ms} ms build and test budget",
      tests: None,
    }
  }
  let counts = if name == Test { summary(stdout) } else { None }
  let (compiler_error, message) = diagnostic(stdout + "\n" + stderr)
  if code != 0 &&
    counts is None &&
    compiler_error &&
    (
      message.has_suffix(" extern \"js\" is unsupported in \{backend} backend.") ||
      message.has_suffix(" extern \"C\" is unsupported in \{backend} backend.")
    ) {
    return { outcome: UnsupportedBackend, diagnosis: message, tests: None, }
  }
  if code != 0 && !compiler_error && counts is None {
    for line in stderr.split("\n") {
      let s = line.trim()
      if s.contains("does not support target backend") ||
        s.has_prefix("Selected package(s) do not support target backend") ||
        s.contains(
          "Selected backend '\{backend}' is incompatible with the dependency graph.",
        ) {
        return {
          outcome: UnsupportedBackend,
          diagnosis: s.to_owned(),
          tests: None,
        }
      }
      if s.has_prefix("bwrap:") ||
        s.has_prefix("prlimit:") ||
        s.has_prefix("timeout: failed to run command") {
        return {
          outcome: EnvironmentError,
          diagnosis: s.to_owned(),
          tests: None,
        }
      }
    }
  }
  let outcome = classify(name, code, compiler_error, counts)
  let diagnosis = match outcome {
    Passed => ""
    Unknown =>
      "未找到有效的测试统计，无法判定测试是否通过。"
    _ if message == "" => "命令退出码 \{code}，没有可用诊断。"
    _ => message
  }
  { outcome, diagnosis, tests: if compiler_error { None } else { counts }, }
}
