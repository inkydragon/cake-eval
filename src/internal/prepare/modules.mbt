///|
priv struct Metadata {
  archive : Archive
  has_deps : Bool
  source_dir : String?
}

///|
priv struct Resolution {
  moon : String
  cache : String
  metadata : Map[String, Metadata]
  graphs : Map[String, Array[Archive]]
  bin : String
}

///|
pub struct Trace {
  stage : StepKind
  session : @collect.Session
  mut expired : Bool
  mut command : Array[String]
  mut exit : Int32?
  unavailable_tools : Array[String]
  log : StringBuilder
}

///|
async fn Trace::exec(
  self : Trace,
  command : @runner.Command,
  ms : Int32,
) -> String {
  let args = command.argv()
  self.command = args
  self.exit = None
  let r = self.session.run(command, ms)
  self.exit = Some(r.exit_code)
  let text = r.stdout_text()
  if r.expired() {
    self.expired = true
    fail("Timeout during " + self.stage.key())
  }
  if r.truncated {
    fail("Truncated command output")
  }
  if r.exit_code != 0 {
    let reason = if r.stderr.length() > 0 { r.stderr_text() } else { text }
    fail(reason.trim().to_owned())
  }
  text
}

///|
async fn Resolution::view(
  self : Resolution,
  spec : String,
  trace : Trace,
) -> Metadata {
  if self.metadata.get(spec) is Some(m) {
    trace.log.write_string("Metadata cache: " + m.archive.spec() + "\n")
    return m
  }
  let (name, v) = module_spec(spec)
  let text = trace.exec(
    @runner.registry(self.moon, ["moon", "view", spec, "--json"]),
    @policy.METADATA_TIMEOUT_MS,
  )
  guard @json.parse(text)
    is {
      "status": "success",
      "result": {
        "module": String(id),
        "version": String(ver),
        "metadata": { "checksum": String(checksum), .. } as meta,
        ..
      },
      ..
    } &&
    id == name &&
    (v is None || v == Some(ver)) else {
    fail("Unexpected registry metadata for " + spec)
  }
  let archive : Archive = { name, version: ver, checksum, }
  archive.validate()
  let has_deps = meta is { "deps": Object(deps), .. } && !deps.is_empty()
  let source_dir = if meta is { "source": String(src), .. } {
    Some(src)
  } else {
    None
  }
  let m = Metadata::{ archive, has_deps, source_dir, }
  self.metadata[spec] = m
  self.metadata[archive.spec()] = m
  m
}

///|
async fn Resolution::dependencies(
  self : Resolution,
  root : Metadata,
  trace : Trace,
) -> Array[Archive] {
  let key = root.archive.spec()
  if self.graphs.get(key) is Some(deps) {
    return deps
  }
  if !root.has_deps {
    return []
  }
  let script =
    #|set -eu
    #|printf 'name = "cake-eval/probe"\nimport { "%s" }\n' "$1" >moon.mod
    #|touch moon.pkg
    #|exec moon tree --json
  let text = trace.exec(
    @runner.registry(self.moon, ["/bin/sh", "-c", script, "probe", key]),
    @policy.DEPENDENCY_TIMEOUT_MS,
  )
  let deps = []
  for spec in graph_dependencies(text, root.archive) {
    deps.push(self.view(spec, trace).archive)
  }
  self.graphs[key] = deps
  deps
}
