///|
/// Rebuild one analysis from a raw capture, without probing the current
/// machine, fetching modules or launching commands. A missing seal means
/// the target is incomplete. A malformed seal is an error.
pub async fn analyze(input : String, out~ : String) -> Run {
  let root = @fs.realpath(input)
  let raw = root + "/raw"
  @store.require_dir(raw)
  @store.require_dir(raw + "/targets")
  @store.require_dir(raw + "/environment")
  let manifest : @records.Manifest = @store.read(raw + "/manifest.json")
  guard manifest.format == 1 &&
    manifest.expected >= 0 &&
    manifest.header.packages.is_empty() &&
    manifest.header.environment is Some(env) else {
    fail("Invalid evidence manifest")
  }
  let probes : Map[String, String] = @store.read(
    raw + "/environment/probes.json",
  )
  let parsed = @environment.parse(probes, env.limits, env.run_bytes, env.run_ms)
  let environment = {
    ..parsed,
    policy: env.policy,
    backend: env.backend,
    options: env.options,
  }
  guard !out.trim().is_empty() && !("/" + out + "/").contains("/../") else {
    fail("Invalid analysis destination")
  }
  let mut parent = out
  while !@fs.exists(parent) {
    let next = @path.Path(parent).dirname().to_string()
    guard next != parent else { fail("Invalid analysis path") }
    parent = next
  }
  guard !(@fs.realpath(parent) + "/").has_prefix(root + "/") else {
    fail("Analysis must be outside the evidence directory")
  }
  @fs.mkdir(out, recursive=true, allow_existing=false)
  @fs.mkdir(out + "/logs")
  @fs.mkdir(out + "/analysis")
  let packages = []
  for id in 0..<manifest.expected {
    if materialize(
        root,
        out,
        id,
        backend=env.backend,
        capture=env.policy.map(p => p.capture),
      )
      is Some(pkg) {
      packages.push(pkg)
    }
  }
  let termination = if manifest.header.termination is Some(_) {
    manifest.header.termination
  } else if !manifest.finished || packages.length() != manifest.expected {
    Some(
      "incomplete_capture sealed=\{packages.length()} expected=\{manifest.expected}",
    )
  } else {
    None
  }
  let run = {
    ..manifest.header,
    format: 2,
    analyzer_version: Some(@report.VERSION),
    environment: Some(environment),
    toolchain: environment.toolchain,
    termination,
    packages,
  }
  @store.put(out + "/environment.json", environment)
  @store.put(out + "/results.json", run)
  report(out + "/results.json", out~)
  run
}
