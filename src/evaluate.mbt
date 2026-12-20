///|
priv enum Execution {
  Bundled
  Sandboxed(@runner.Workspace, String?)
}

///|
priv struct Target {
  name : String
  path : String
  version : String?
  execution : Execution
  options : Array[String]
}

///|
fn local_target(path : String) -> Target {
  {
    name: @path.Path(path).basename().to_owned(),
    path,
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
  result : @runner.Capture,
  context : String,
) -> Evidence {
  let log = "logs/\{index}-\{name}.log"
  let stdout = result.stdout
  let stderr = result.stderr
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
  budget_ms~ : Int32 = @runner.TARGET_MS,
) -> Package {
  let stages = []
  let mut outcome = "unknown"
  let mut tests = None
  let budget = @runner.budget(budget_ms)
  let synthetic = target.execution is Bundled
  for name in ["build", "test"] {
    if name == "test" && outcome != "built" {
      stages.push(not_run(name))
      break
    }
    let args = [name, ..target.options, "--target", "wasm-gc", "--output-json"]
    if name == "test" {
      args.push("--test-failure-json")
    }
    let cmd = match target.execution {
      Bundled =>
        @runner.host(
          [moon, ..args],
          cwd=target.path,
          env=@runner.moon_env(moon),
        )
      Sandboxed(work, tools) => work.moon(moon, args, tools?)
    }
    let command = cmd.logical()
    let start = @bench.monotonic_clock_start()
    let remaining = budget.remaining()
    if remaining <= 0 {
      outcome = "timeout"
      stages.push({
        ..not_run(name),
        status: "failed",
        diagnosis: "Time budget exhausted before " + name,
      })
      break
    }
    let result = cmd.run(remaining)
    let elapsed = @runner.elapsed_ms(start)
    let evidence = save_evidence(out, index, name, result, cmd.context())
    let assessment : Assessment = if result.truncated && !result.expired() {
      {
        outcome: "execution_error",
        diagnosis: "Output exceeds 1 MiB per stream. Log truncated.",
        tests: None,
      }
    } else {
      assess(
        name,
        result.exit_code,
        evidence.stdout,
        evidence.stderr,
        result.expired(),
        budget_ms,
      )
    }
    tests = assessment.tests
    outcome = assessment.outcome
    stages.push({
      name,
      status: if outcome == "built" {
        "passed"
      } else {
        category(outcome)
      },
      command,
      elapsed_ms: Some(elapsed),
      exit_code: Some(result.exit_code),
      prebuild_ms: if synthetic {
        None
      } else {
        generator_time(evidence.stderr)
      },
      diagnosis: assessment.diagnosis,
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
