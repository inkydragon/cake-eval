///|
async fn version(moon : String) -> String {
  let result = timed([moon, "version", "--all"], ".", 5000, env=moon_env(moon))
  guard result.exit_code == 0 else { fail(result.stderr_text()) }
  let text = result.stdout_text().trim().to_owned()
  guard text.has_prefix("moon ") &&
    text.contains("\nmoonc ") &&
    text.contains("\nmoonrun ") else {
    fail("Incomplete MoonBit toolchain: " + moon)
  }
  text
}

///|
priv enum Execution {
  Bundled
  Sandboxed(Array[String])
}

///|
priv struct Target {
  name : String
  path : String
  cwd : String
  version : String?
  execution : Execution
  options : Array[String]
}

///|
fn local_target(path : String) -> Target {
  {
    name: @path.Path(path).basename().to_owned(),
    path,
    cwd: path,
    version: None,
    execution: Bundled,
    options: [],
  }
}

///|
fn not_run(name : String) -> Stage {
  {
    name,
    status: "not_run",
    command: [],
    elapsed_ms: None,
    exit_code: None,
    prebuild_ms: None,
    diagnosis: "",
    log: None,
  }
}

///|
fn moon_env(moon : String) -> Map[String, String] {
  let bin = @path.Path(moon).dirname().to_string()
  {
    "PATH": bin + ":" + @env.get_env_var("PATH").unwrap_or(""),
    "NO_COLOR": "1",
    "LC_ALL": "C",
  }
}

///|
async fn timed(
  command : Array[String],
  cwd : String,
  ms : Int32,
  env~ : Map[String, String] = {},
) -> @process.ProcessResult {
  let duration = (ms.to_double() / 1000.0).to_string() + "s"
  @process.run(
    "/usr/bin/timeout",
    ["--verbose", "--kill-after=1s", duration, ..command],
    cwd~,
    stdin=Empty,
    inherit_env=false,
    extra_env=env,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
}

///|
fn expired(result : @process.ProcessResult) -> Bool {
  (result.exit_code == 124 || result.exit_code == 137 || result.exit_code < 0) &&
  @utf8.decode_lossy(result.stderr_binary()).contains("timeout: sending signal")
}

///|
priv struct Evidence {
  log : String
  stdout : String
  stderr : String
}

///|
/// Save the original bytes even when a child prints invalid UTF-8.
async fn save_evidence(
  out : String,
  index : Int32,
  name : String,
  result : @process.ProcessResult,
  context : String,
) -> Evidence {
  let log = "logs/\{index}-\{name}.log"
  let stdout = result.stdout_binary()
  let stderr = result.stderr_binary()
  let buf = Buffer()
  buf.write_bytesview(@utf8.encode(context + "[stdout]\n"))
  buf.write_bytesview(stdout)
  buf.write_bytesview(b"\n[stderr]\n")
  buf.write_bytesview(stderr)
  @fs.write_binary(out + "/" + log, buf.to_bytes())
  {
    log,
    stdout: @utf8.decode_lossy(stdout),
    stderr: @utf8.decode_lossy(stderr),
  }
}

///|
async fn evaluate(
  moon : String,
  target : Target,
  out : String,
  index : Int32,
  budget_ms~ : Int32 = 15000,
) -> Package {
  let stages = []
  let mut outcome = "unknown"
  let mut tests = None
  let began = @env.now()
  let (program, prefix, env, synthetic) = match target.execution {
    Bundled => (moon, [], moon_env(moon), true)
    Sandboxed(args) => ("/moon/bin/moon", args, { "LC_ALL": "C" }, false)
  }
  for name in ["build", "test"] {
    if name == "test" && outcome != "built" {
      stages.push(not_run(name))
      break
    }
    let args = [name, ..target.options, "--target", "wasm-gc", "--output-json"]
    if name == "test" {
      args.push("--test-failure-json")
    }
    let command = [program, ..args]
    let start = @env.now()
    let remaining = budget_ms - (start - began).to_int()
    if remaining <= 0 {
      outcome = "timeout"
      stages.push({
        ..not_run(name),
        status: "failed",
        diagnosis: "Time budget exhausted before " + name,
      })
      break
    }
    let result = timed([..prefix, ..command], target.cwd, remaining, env~)
    let elapsed = (@env.now() - start).to_int()
    let wrapper = if synthetic {
      ""
    } else {
      "[sandbox]\n" + prefix.join(" ") + "\n"
    }
    let evidence = save_evidence(out, index, name, result, wrapper)
    let stdout = evidence.stdout
    let stderr = evidence.stderr
    let timeout = expired(result)
    if name == "test" && !timeout {
      tests = summary(stdout)
    }
    let (compiler_error, message) = diagnostic(stdout + "\n" + stderr)
    outcome = if timeout {
      "timeout"
    } else {
      classify(name, result.exit_code, compiler_error, tests)
    }
    let (status, diagnosis) = match outcome {
      "passed" | "built" => ("passed", "")
      "no_tests" | "skipped" | "unknown" => (outcome, message)
      "timeout" => ("failed", "Exceeded \{budget_ms} ms build and test budget")
      _ => ("failed", message)
    }
    stages.push({
      name,
      status,
      command,
      elapsed_ms: Some(elapsed),
      exit_code: Some(result.exit_code),
      prebuild_ms: if synthetic {
        None
      } else {
        generator_time(stderr)
      },
      diagnosis,
      log: Some(evidence.log),
    })
  }
  {
    name: target.name,
    path: target.path,
    version: target.version,
    synthetic: Some(synthetic),
    scope: Some(if synthetic { "package" } else { "module" }),
    outcome,
    stages,
    tests,
  }
}
