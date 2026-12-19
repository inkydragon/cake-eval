///|
/// Paths are resolved from the repository root, or relative to the list file.
pub(all) enum Input {
  Single(String)
  ListFile(String)
  Controlled
  Mvp(String)
}

///|
async fn inputs(input : Input) -> Array[String] {
  let (base, entries) : (String, Array[String]) = match input {
    Controlled | Mvp(_) => return inputs(ListFile("examples/extended.json"))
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
/// Evaluate a fixed suite or a list of bundled examples and save logs and results.json.
pub async fn run(
  toolchain~ : String,
  input~ : Input,
  out~ : String,
  on_package~ : (Package) -> Unit = _ => (),
) -> Run {
  guard !out.trim().is_empty() else { fail("Empty output path") }
  let paths = inputs(input)
  let moon = @fs.realpath(toolchain)
  let toolchain = version(moon)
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
  if input is Mvp(cache) {
    let (state, targets, cache_kind) = community_targets(moon, toolchain, cache)
    prepared = Some(state)
    cache_state = Some(cache_kind)
    let begin = @bench.monotonic_clock_start()
    for target in targets {
      record(evaluate(moon, target, out, packages.length()))
    }
    community_ms = Some(elapsed_ms(begin))
  }
  if input is Controlled || input is Mvp(_) {
    for scenario in ["fetch", "dependency", "install"] {
      record(registry_probe(moon, scenario, out, packages.length()))
    }
  }
  for path in paths {
    record(evaluate(moon, local_target(path), out, packages.length()))
  }
  let run : Run = {
    source: if input is Mvp(_) {
      "mixed"
    } else {
      "controlled"
    },
    toolchain,
    backend: "wasm-gc",
    started_ms,
    elapsed_ms: Some(elapsed_ms(start)),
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
