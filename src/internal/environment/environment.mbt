///|
/// Allowlisted host commands shared by acquisition and offline parsing.
let utilities_to_probe : ReadOnlyArray[(String, String, String)] = [
  ("host", "uname", "-srm"),
  ("bwrap", "bwrap", "--version"),
  ("prlimit", "prlimit", "--version"),
  ("timeout", "timeout", "--version"),
  ("unzip", "unzip", "-v"),
  ("curl", "curl", "--version"),
  ("bash", "bash", "--version"),
  ("setpriv", "setpriv", "--version"),
  ("unshare", "unshare", "--version"),
  ("mount", "mount", "--version"),
  ("find", "find", "--version"),
  ("sed", "sed", "--version"),
  ("sha256sum", "sha256sum", "--version"),
  ("du", "du", "--version"),
  ("stat", "stat", "--version"),
]

///|
/// Version lines can include a commit, build date and installation path.
/// Do not infer a version from line order.
pub fn parse(
  probes : Map[String, String],
  limits : @model.TargetLimits,
  run_bytes : Int64,
  run_ms : Int32?,
  workspaces~ : Array[String] = [],
) -> @model.Environment raise {
  let text = probes.get("toolchain").unwrap_or("")
  let components : Map[String, String] = Map([])
  for line in text.split("\n") {
    if line.trim().split_once(" ") is Some((name, rest)) &&
      rest.trim().split(" ").next() is Some(ver) &&
      !ver.is_empty() {
      components[name.to_owned()] = ver.to_owned()
    }
  }
  guard components.get("moon") is Some(moon) &&
    components.get("moonc") is Some(moonc) &&
    components.get("moonrun") is Some(moonrun) else {
    fail("Incomplete MoonBit toolchain")
  }
  let mut core = None
  if probes.get("core") is Some(manifest) {
    for line in manifest.split("\n") {
      if line.split_once("=") is Some((key, value)) &&
        key.trim() == "version" &&
        value.trim().strip_prefix("\"") is Some(v) &&
        v.split_once("\"") is Some((version, _)) {
        core = Some(version.to_owned())
      }
    }
  }
  let utilities : Map[String, String] = Map([])
  for (key, _, _) in utilities_to_probe {
    if key == "host" {
      continue
    }
    if probes.get(key) is Some(data) && data.split("\n").next() is Some(first) {
      utilities[key] = first.to_owned()
    }
  }
  {
    policy: Some(
      @policy.snapshot(
        limits.timeout_ms,
        limits.disk_bytes,
        run_bytes,
        run_ms,
        workspaces,
      ),
    ),
    toolchain: text,
    moon,
    moonc,
    moonrun,
    core,
    host: probes.get("host"),
    utilities,
    backend: @policy.BACKEND,
    options: ["--target", @policy.BACKEND, "--output-json"],
    limits,
    run_bytes,
    run_ms,
  }
}

///|
/// Only query allowlisted tools. Missing optional utilities are not a reason
/// to reject local fixtures.
pub async fn probe(moon : String) -> Map[String, String] {
  let probes = { "toolchain": @runner.version(moon) }
  let core = @path.Path(moon).dirname().dirname().to_string() +
    "/lib/core/moon.mod"
  if @fs.exists(core) {
    try {
      probes["core"] = @fs.read_text(core)
    } catch {
      _ => ()
    }
  }
  for (key, cmd, arg) in utilities_to_probe {
    let path = "/usr/bin/" + cmd
    if @fs.exists(path) {
      let result = @runner.host([path, arg]).run(
        @policy.UTILITY_PROBE_MS,
        limit=@policy.MAX_PROBE_OUTPUT_BYTES,
      ) catch {
        _ => continue
      }
      if result.exit_code == 0 {
        probes[key] = result.stdout_text().trim().to_owned()
      }
    }
  }
  probes
}

///|
/// Hash only the installed adapter and its actual payload. They can differ
/// even when reconstructed from the same pinned source archives.
pub async fn tool_digests(dir : String) -> Map[String, String] {
  let result : Map[String, String] = Map([])
  for name in @fs.readdir(dir) {
    if name == "assets" {
      continue
    }
    let path = dir + "/" + name
    guard @fs.kind(path, follow_symlink=false) == Regular else {
      fail("Unexpected tool file: " + name)
    }
    let r = @runner.host(["/usr/bin/sha256sum", "--", name], cwd=dir).run(
      @policy.CHECKSUM_TIMEOUT_MS,
    )
    guard r.exit_code == 0 &&
      r.stdout_text().split_once(" ") is Some((digest, _)) &&
      digest.length() == 64 else {
      fail("Cannot identify " + name)
    }
    result[name] = digest.to_owned()
  }
  result
}
