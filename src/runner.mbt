///|
async fn invoke(
  moon : String,
  args : Array[String],
  cwd : String,
) -> @process.ProcessResult {
  let bin = @path.Path(moon).dirname().to_string()
  @process.run(
    moon,
    args,
    cwd~,
    extra_env={
      "PATH": bin + ":" + @env.get_env_var("PATH").unwrap_or(""),
      "NO_COLOR": "1",
    },
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
}

///|
async fn version(moon : String) -> String {
  let result = invoke(moon, ["version", "--all"], ".")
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
priv struct Target {
  name : String
  path : String
  cwd : String
  version : String?
  synthetic : Bool
  prefix : Array[String]
  options : Array[String]
}

///|
fn local_target(path : String) -> Target {
  {
    name: @path.Path(path).basename().to_owned(),
    path,
    cwd: path,
    version: None,
    synthetic: true,
    prefix: [],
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
/// Keep the wrapper outside the child process group so timeout can stop its descendants.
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
    extra_env=env,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
}

///|
fn expired(result : @process.ProcessResult) -> Bool raise {
  (result.exit_code == 124 || result.exit_code == 137 || result.exit_code < 0) &&
  result.stderr_text().contains("timeout: sending signal")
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
  let bin = @path.Path(moon).dirname().to_string()
  for name in ["build", "test"] {
    if name == "test" && outcome != "built" {
      stages.push(not_run(name))
      break
    }
    let args = [name, ..target.options, "--target", "wasm-gc", "--output-json"]
    if name == "test" {
      args.push("--test-failure-json")
    }
    let program = if target.synthetic { moon } else { "/moon/bin/moon" }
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
    let result = timed([..target.prefix, ..command], target.cwd, remaining, env={
      "PATH": bin + ":" + @env.get_env_var("PATH").unwrap_or(""),
      "LC_ALL": "C",
      "NO_COLOR": "1",
    })
    let elapsed = (@env.now() - start).to_int()
    let stdout = result.stdout_text()
    let stderr = result.stderr_text()
    let log = "logs/\{index}-\{name}.log"
    let wrapper = if target.synthetic {
      ""
    } else {
      "[sandbox]\n" + target.prefix.join(" ") + "\n"
    }
    @fs.write_text(
      "\{out}/\{log}",
      "\{wrapper}[stdout]\n\{stdout}\n[stderr]\n\{stderr}",
    )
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
      prebuild_ms: if target.synthetic {
        None
      } else {
        generator_time(stderr)
      },
      diagnosis,
      log: Some(log),
    })
  }
  {
    name: target.name,
    path: target.path,
    version: target.version,
    synthetic: Some(target.synthetic),
    scope: Some(if target.synthetic { "package" } else { "module" }),
    outcome,
    stages,
    tests,
  }
}
