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
async fn evaluate(
  moon : String,
  path : String,
  out : String,
  index : Int32,
) -> Package {
  let stages = []
  let mut outcome = "unknown"
  let mut tests = None
  for name in ["build", "test"] {
    if name == "test" && outcome != "built" {
      stages.push(Stage::{
        name,
        status: "not_run",
        command: [],
        elapsed_ms: None,
        exit_code: None,
        diagnosis: "",
        log: None,
      })
      break
    }
    let args = [name, "--target", "wasm-gc", "--output-json"]
    if name == "test" {
      args.push("--test-failure-json")
    }
    let start = @env.now()
    let result = invoke(moon, args, path)
    let elapsed = (@env.now() - start).to_int()
    let stdout = result.stdout_text()
    let stderr = result.stderr_text()
    let log = "logs/\{index}-\{name}.log"
    @fs.write_text("\{out}/\{log}", "[stdout]\n\{stdout}\n[stderr]\n\{stderr}")
    if name == "test" {
      tests = summary(stdout)
    }
    let (compiler_error, message) = diagnostic(stdout + "\n" + stderr)
    outcome = classify(name, result.exit_code, compiler_error, tests)
    let (status, diagnosis) = match outcome {
      "passed" | "built" => ("passed", "")
      "no_tests" | "skipped" | "unknown" => ("unknown", message)
      _ => ("failed", message)
    }
    stages.push({
      name,
      status,
      command: [moon, ..args],
      elapsed_ms: Some(elapsed),
      exit_code: Some(result.exit_code),
      diagnosis,
      log: Some(log),
    })
  }
  {
    name: @path.Path(path).basename().to_owned(),
    path,
    outcome,
    stages,
    tests,
  }
}
