///|
#derive(@json.FromJson, @json.ToJson)
priv struct LockedModule {
  requested : String
  selected : Archive?
  source_dir : String?
  dependencies : Array[Archive]
  tools : Array[Archive]
  error : String?
  failure : String?
}

///|
#derive(@json.FromJson, @json.ToJson)
priv struct ModuleLock {
  format : Int32
  toolchain : String
  modules : Array[LockedModule]
}

///|
fn valid_token(s : StringView) -> Bool {
  !s.is_empty() &&
  !s.has_prefix("-") &&
  !s.has_prefix(".") &&
  s
  .iter()
  .all(c => {
    (c >= 'a' && c <= 'z') ||
    (c >= 'A' && c <= 'Z') ||
    (c >= '0' && c <= '9') ||
    c == '-' ||
    c == '_' ||
    c == '.'
  })
}

///|
fn valid_number(n : StringView) -> Bool {
  !n.is_empty() &&
  (n.length() == 1 || !n.has_prefix("0")) &&
  n.iter().all(c => c >= '0' && c <= '9')
}

///|
fn valid_identifiers(text : StringView, prerelease : Bool) -> Bool {
  text
  .split(".")
  .all(s => {
    !s.is_empty() &&
    s
    .iter()
    .all(c => {
      (c >= '0' && c <= '9') ||
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      c == '-'
    }) &&
    (!prerelease || valid_number(s) || s.iter().any(c => c < '0' || c > '9'))
  })
}

///|
fn module_spec(spec : String) -> (String, String?) raise {
  let parts = spec.split("@").collect()
  let path = parts[0].split("/").collect()
  guard parts.length() <= 2 && path.length() == 2 && path.all(valid_token) else {
    fail("Expected owner/module[@version]: " + spec)
  }
  if parts.length() == 1 {
    return (spec, None)
  }
  let v = parts[1]
  let release = if v.split_once("+") is Some((base, build)) {
    guard valid_identifiers(build, false) else {
      fail("Invalid build identifier: " + spec)
    }
    base
  } else {
    v
  }
  let core = if release.split_once("-") is Some((base, pre)) {
    guard valid_identifiers(pre, true) else {
      fail("Invalid prerelease identifier: " + spec)
    }
    base
  } else {
    release
  }
  let nums = core.split(".").collect()
  guard nums.length() == 3 && nums.all(valid_number) else {
    fail("Expected exact version: " + spec)
  }
  (parts[0].to_owned(), Some(v.to_owned()))
}

///|
fn Archive::spec(self : Archive) -> String {
  self.name + "@" + self.version
}

///|
fn Archive::validate(self : Archive) -> Unit raise {
  let (name, v) = module_spec(self.spec())
  guard name == self.name &&
    v == Some(self.version) &&
    self.checksum.length() == 64 &&
    self.checksum
    .iter()
    .all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) else {
    fail("Invalid archive identity or SHA-256: " + self.name)
  }
}

///|
fn generator_for(archives : Array[Archive]) -> Array[Archive] {
  if archives.any(a => a.spec() == "moonbitlang/lexer@0.4.5") {
    bootstrap
  } else {
    []
  }
}

///|
fn read_modules(text : String) -> Array[LockedModule] raise {
  let data = @json.parse(text)
  let entries : Array[LockedModule] = if data is Array(_) {
    let names : Array[String] = @json.from_json(data)
    names.map(requested => LockedModule::{
      requested,
      selected: None,
      source_dir: None,
      dependencies: [],
      tools: [],
      error: None,
      failure: None,
    })
  } else {
    let lock : ModuleLock = @json.from_json(data)
    guard lock.format == 1 else { fail("Unsupported modules.lock.json format") }
    for item in lock.modules {
      let (name, v) = module_spec(item.requested)
      guard (item.error is Some(_)) == (item.failure is Some(_)) else {
        fail("Incomplete lock failure")
      }
      guard (match item.failure {
        Some("resolve") => item.selected is None
        Some("dependencies") | None => item.selected is Some(_)
        _ => false
      }) else {
        fail("Invalid lock state")
      }
      if item.selected is Some(a) {
        a.validate()
        guard a.name == name && (v is None || v == Some(a.version)) else {
          fail("Lock target mismatch")
        }
        let names : Map[String, Bool] = Map([])
        names[name] = true
        for dep in item.dependencies {
          dep.validate()
          guard !names.contains(dep.name) else {
            fail("Duplicate locked module: " + dep.name)
          }
          names[dep.name] = true
        }
        guard item.tools == generator_for([a, ..item.dependencies]) else {
          fail("Lock tool mismatch")
        }
      } else if item.error is None {
        fail("Missing locked version")
      }
    }
    lock.modules
  }
  guard !entries.is_empty() else { fail("Empty module list") }
  for row in entries {
    ignore(module_spec(row.requested))
  }
  entries
}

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
priv struct Trace {
  stage : String
  mut command : Array[String]
  mut exit : Int32?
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
  self.log.write_string("$ " + args.join(" ") + "\n")
  let r = command.run(ms)
  self.exit = Some(r.exit_code)
  let text = r.stdout_text()
  self.log.write_string(
    "[stdout]\n" + text + "\n[stderr]\n" + r.stderr_text() + "\n",
  )
  if r.expired() {
    fail("Timeout during " + self.stage)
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
    30000,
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
    60000,
  )
  let deps = []
  for spec in graph_dependencies(text, root.archive) {
    deps.push(self.view(spec, trace).archive)
  }
  self.graphs[key] = deps
  deps
}

///|
fn graph_dependencies(text : String, archive : Archive) -> Array[String] raise {
  let key = archive.spec()
  guard @json.parse(text)
    is { "status": "success", "root": id, "modules": Array(nodes), .. } else {
    fail("Invalid dependency graph for " + key)
  }
  let probe : Int32 = @json.from_json(id)
  guard probe >= 0 &&
    probe < nodes.length() &&
    nodes[probe] is { "source": { "kind": "local", .. }, .. } else {
    fail("Missing local probe")
  }
  let deps = []
  let mut found = false
  for i, node in nodes {
    if i == probe {
      continue
    }
    guard node
      is {
        "name": String(name),
        "version": String(v),
        "source": { "kind": "registry", .. },
        ..
      } else {
      fail("Unsupported non-registry dependency")
    }
    if name == archive.name {
      guard v == archive.version else { fail("Resolved root version changed") }
      found = true
    } else {
      let spec = name + "@" + v
      ignore(module_spec(spec))
      deps.push(spec)
    }
  }
  guard found else { fail("Missing root module in graph") }
  deps
}

///|
/// With several workspace members moon defaults to all members, while "."
/// selects only the root package. Pass every package in the selected module.
fn root_packages(
  text : String,
  archive : Archive,
  source : String?,
) -> Array[String] raise {
  guard @json.parse(text)
    is { "status": "success", "nodes": Array(nodes), "root": Array(roots), .. } &&
    !roots.is_empty() else {
    fail("No target packages in dependency graph")
  }
  let paths = []
  for id in roots {
    let i : Int32 = @json.from_json(id)
    guard i >= 0 &&
      i < nodes.length() &&
      nodes[i]
      is {
        "module": String(name),
        "version": String(v),
        "rel": String(rel),
        "source": { "path": "/work/m0", .. },
        ..
      } &&
      name == archive.name &&
      v == archive.version else {
      fail("Unexpected workspace member")
    }
    let dir = @path.Path("/work/m0/" + source.unwrap_or("") + "/" + rel)
      .normalize()
      .to_string()
    guard dir == "/work/m0" || dir.has_prefix("/work/m0/") else {
      fail("Invalid package path")
    }
    paths.push(dir)
  }
  paths
}

///|
/// A digest validates bytes, not the name claimed by an editable lock.
/// Check the actual workspace identities before invoking build hooks.
fn verify_workspace(text : String, archives : Array[Archive]) -> Unit raise {
  guard @json.parse(text)
    is { "status": "success", "root": root, "modules": Array(nodes), .. } &&
    archives.length() == nodes.length() else {
    fail("Unexpected workspace dependency count")
  }
  let selected : Int32 = @json.from_json(root)
  let expected : Map[String, String] = Map([])
  for i, a in archives {
    expected["/work/m\{i}"] = a.spec()
  }
  for i, node in nodes {
    guard node
      is {
        "name": String(id),
        "version": String(v),
        "source": { "kind": "local", "path": String(path), .. },
        ..
      } &&
      expected.get(path) == Some(id + "@" + v) &&
      (i == selected) == (path == "/work/m0") else {
      fail("Workspace differs from the locked registry graph")
    }
    expected.remove(path)
  }
  guard expected.is_empty() else { fail("Incomplete locked workspace") }
}

///|
/// Decode moon tree failures without changing the raw command log. Match a
/// complete member path so m1 cannot accidentally identify m11.
fn workspace_diagnosis(
  raw : String,
  members : Array[Archive],
) -> (String, FailureReason?) {
  let parsed = @json.parse(raw) catch { _ => Json::null() }
  let message = match parsed {
    { "status": "failure", "error": String(error), .. } => error
    _ => raw
  }
  for i, archive in members {
    let dir = "/work/m\{i}"
    if message.contains(dir + "/moon.mod`") ||
      message.contains(dir + "/moon.mod.json`") ||
      message.contains("`moon.mod.json` at '" + dir + "'") {
      let role = if i == 0 { "目标" } else { "依赖" }
      let code = if message.contains("is no longer supported") {
        "unsupported_manifest"
      } else {
        "manifest_error"
      }
      return (
        role + " " + archive.spec() + " · " + message,
        Some(cause(code, subject=archive.spec())),
      )
    }
  }
  (message, None)
}
