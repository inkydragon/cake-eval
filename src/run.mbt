///|
/// Choose one source for a run. Single and ListFile only accept bundled
/// examples. A list resolves paths relative to its own directory.
/// Controlled adds loopback registry probes. Mvp uses the cache from prepare.
/// Modules takes a JSON list or lock file, an archive cache directory, and
/// a flag selecting whether to append the controlled suite.
pub(all) enum Input {
  Single(String)
  ListFile(String)
  Controlled
  Mvp(String)
  Modules(String, String, Bool)
}

///|
async fn inputs(input : Input) -> Array[String] {
  let (base, entries) : (String, Array[String]) = match input {
    Modules(_, _, false) => return []
    Modules(_, _, true) | Controlled | Mvp(_) =>
      return inputs(ListFile("examples/extended.json"))
    Single(path) => (".", [path])
    ListFile(path) =>
      (
        @path.Path(path).dirname().to_string(),
        @json.from_json(@json.parse(@fs.read_text(path))),
      )
  }
  guard !entries.is_empty() else { fail("Empty input list") }
  let root = @fs.realpath("examples")
  let paths = []
  for entry in entries {
    let path = @fs.realpath(
      if @path.Path(entry).is_absolute() {
        entry
      } else {
        base + "/" + entry
      },
    )
    let name = @path.Path(path).basename().to_owned()
    guard path == root + "/" + name &&
      [
        "compile-error", "ok", "test-failure", "no-tests", "skipped", "test-compile-error",
      ].contains(name) else {
      fail("Only bundled examples supported: " + path)
    }
    paths.push(path)
  }
  paths
}

///|
/// Evaluate targets in order and publish one offline report in `out`.
/// `on_package` receives each recorded result. Check `Run.termination` for
/// batch interruption and each target's outcome for evaluation failures.
/// `unlimited` only removes the batch deadline. Use `target_limits`
/// to override the workspace and time budgets for every target.
///
/// ```mbt check
/// async test {
///   let home = match @env.get_env_var("MOON_HOME") {
///     Some(path) => path
///     None => {
///       guard @env.get_env_var("HOME") is Some(path) else {
///         fail("Set MOON_HOME or HOME")
///       }
///       path + "/.moon"
///     }
///   }
///   let moon = home + "/bin/moon"
///   let out = @fs.tmpdir(prefix="cake-eval-example")
///   defer @fs.remove(out, recursive=true)
///   let result = @eval.run(toolchain=moon, input=Single("examples/ok"), out~)
///   assert_eq(result.packages[0].outcome, "passed")
///   @eval.report(out + "/results.json", out=out + "/rebuilt")
/// }
/// ```
pub async fn run(
  toolchain~ : String,
  input~ : Input,
  out~ : String,
  unlimited~ : Bool = false,
  limits~ : TargetLimits = default_limits(),
  on_package~ : (Package) -> Unit = _ => (),
) -> Run {
  guard !out.trim().is_empty() else { fail("Empty output path") }
  @fs.mkdir(out, recursive=true, allow_existing=true)
  let stage = out + "/.cake-eval-\{@env.now()}"
  @fs.mkdir(stage)
  defer @fs.remove(stage, recursive=true, allow_missing=true)
  let deadline = if unlimited {
    None
  } else {
    Some(@runner.budget(@runner.RUN_MS))
  }
  let paths = inputs(input)
  let batch = start_batch(input, stage, out, paths, deadline, limits~)
  let run = execute(toolchain~, input~, out=stage, on_package~, batch~, paths~)
  report(stage + "/results.json", out=stage)
  publish(stage, out)
  batch.write("END recorded=\{run.packages.length()}")
  run
}

///|
async fn execute(
  toolchain~ : String,
  input~ : Input,
  out~ : String,
  on_package~ : (Package) -> Unit,
  batch~ : Batch,
  paths~ : Array[String],
) -> Run {
  let moon = @fs.realpath(toolchain)
  let toolchain = @runner.version(moon)
  @fs.mkdir(out + "/logs", recursive=true, allow_existing=true)
  let started_ms = @env.now().to_string()
  let start = @bench.monotonic_clock_start()
  let packages = []
  fn record(pkg : Package) {
    packages.push(pkg)
    on_package(pkg)
  }
  let mut prepared : Prepared? = None
  let mut community_ms = None
  let mut cache_state = None
  if input is Modules(file, cache, _) {
    let begin = @bench.monotonic_clock_start()
    run_modules(moon, toolchain, file, cache, out, record, batch)
    community_ms = Some(@runner.elapsed_ms(begin))
  }
  if input is Mvp(cache) {
    let (state, targets, cache_kind) = community_targets(moon, toolchain, cache)
    prepared = Some(state)
    cache_state = Some(cache_kind)
    let begin = @bench.monotonic_clock_start()
    for target in targets {
      if batch.stop is Some(_) {
        break
      }
      guard target.execution is Sandboxed(work, _) else {
        fail("Expected prepared workspace")
      }
      record(
        batch.target(target.name, work.directory(), meter => {
          evaluate(moon, target, out, packages.length(), meter~)
        }),
      )
    }
    community_ms = Some(@runner.elapsed_ms(begin))
  }
  if input is Controlled || input is Mvp(_) || input is Modules(_, _, true) {
    for scenario in ["fetch", "dependency", "install"] {
      if batch.stop is Some(_) {
        break
      }
      let dir = @fs.realpath(out) + "/probe-\{packages.length()}"
      @fs.mkdir(dir, allow_existing=false)
      defer @fs.remove(dir, recursive=true)
      record(
        batch.target(
          scenario + "-error",
          dir,
          meter => {
            registry_probe(moon, scenario, out, packages.length(), dir, meter)
          },
          synthetic=true,
        ),
      )
    }
  }
  for path in paths {
    if batch.stop is Some(_) {
      break
    }
    let target = local_target(path)
    record(
      batch.target(
        target.name,
        path,
        meter => evaluate(moon, target, out, packages.length(), meter~),
        synthetic=true,
        scope="package",
      ),
    )
  }
  let run : Run = {
    termination: batch.stop,
    source: if input is Modules(_, _, false) {
      "community"
    } else if input is Mvp(_) || input is Modules(_, _, true) {
      "mixed"
    } else {
      "controlled"
    },
    toolchain,
    backend: "wasm-gc",
    started_ms,
    elapsed_ms: Some(@runner.elapsed_ms(start)),
    preparation_ms: prepared.map(s => s.preparation_ms),
    archive_ms: prepared.map(s => s.archive_ms),
    unpack_ms: prepared.map(s => s.unpack_ms),
    bootstrap_ms: prepared.map(s => s.bootstrap_ms),
    community_ms,
    cache_state,
    packages,
  }
  @fs.write_text(
    out + "/results.json",
    @json.ToJson::to_json(run).stringify(indent=2) + "\n",
  )
  run
}

///|
/// Restrict replacement to generated files. The output can also contain
/// user files, including the input list. Preflight all destinations before
/// moving the first log and roll back ordinary rename failures.
async fn publish(stage : String, out : String) -> Unit {
  let logs = out + "/logs"
  @fs.mkdir(logs, allow_existing=true)
  guard @fs.kind(logs, follow_symlink=false) == Directory else {
    fail("Invalid log directory")
  }
  let files = @fs.readdir(stage + "/logs").map(name => "logs/" + name)
  if @fs.exists(stage + "/modules.lock.json") {
    files.push("modules.lock.json")
  }
  files.push("results.json")
  files.push("index.html")
  for name in files {
    let dest = out + "/" + name
    if @fs.exists(dest) && @fs.kind(dest, follow_symlink=false) != Regular {
      fail("Cannot replace non-file: " + dest)
    }
  }
  let backup = stage + "/backup/"
  @fs.mkdir(backup + "logs", recursive=true)
  let saved = []
  let published = []
  try {
    for name in files {
      let dest = out + "/" + name
      if @fs.exists(dest) {
        @fs.rename(dest, backup + name, replace=false)
        saved.push(name)
      }
      @fs.rename(stage + "/" + name, dest, replace=false)
      published.push(name)
    }
  } catch {
    e => {
      for name in published {
        @fs.remove(out + "/" + name)
      }
      for name in saved {
        @fs.rename(backup + name, out + "/" + name, replace=false)
      }
      fail("Report publication rolled back: " + e.to_string())
    }
  }
}
