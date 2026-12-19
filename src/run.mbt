///|
/// Paths are resolved from the repository root, or relative to the list file.
pub(all) enum Input {
  Single(String)
  ListFile(String)
  Controlled
}

///|
async fn inputs(input : Input) -> Array[String] {
  let (base, entries) : (String, Array[String]) = match input {
    Controlled => return inputs(ListFile("examples/extended.json"))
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
/// Evaluate the bundled single-package modules and save logs and results.json.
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
  let start = @env.now()
  let packages = []
  if input is Controlled {
    for scenario in ["fetch", "dependency", "install"] {
      let pkg = registry_probe(moon, scenario, out, packages.length())
      packages.push(pkg)
      on_package(pkg)
    }
  }
  for path in paths {
    let pkg = evaluate(moon, local_target(path), out, packages.length())
    packages.push(pkg)
    on_package(pkg)
  }
  let run : Run = {
    source: "controlled",
    toolchain,
    backend: "wasm-gc",
    started_ms: start.to_string(),
    elapsed_ms: Some((@env.now() - start).to_int()),
    preparation_ms: None,
    packages,
  }
  @fs.write_text(
    out + "/results.json",
    @json.ToJson::to_json(run).stringify(indent=2) + "\n",
  )
  run
}
