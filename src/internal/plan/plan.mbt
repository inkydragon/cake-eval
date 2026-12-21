///|
/// A fixed Mooncakes release and its verified ZIP digest.
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct Archive {
  name : String
  version : String
  checksum : String
}

///|
pub let community : Array[Archive] = [
  {
    name: "moonbit-community/prettyprinter",
    version: "0.4.12",
    checksum: "5308dcb3a7a456096fa0939e57d88f2fcb58650b663e4245c78798beb4e51d1f",
  },
  {
    name: "Milky2018/xml",
    version: "0.6.1",
    checksum: "6427139625e62bdf1cd2e30ef9f6806c0503cecc1b2bfd6c9653ee9dc52f1b7b",
  },
  {
    name: "moonbitlang/lexer",
    version: "0.4.5",
    checksum: "40dc8d18fdbea9fc0915014b40acb045df05d482deda3a496b5dfdbe30fbd71d",
  },
  {
    name: "moonbitlang/moon_config",
    version: "0.4.6",
    checksum: "071475d523b5575dab65da3be87eadb92d3556f923ef9a5ffcd0df7aa32b8228",
  },
]

///|
pub let bootstrap : Array[Archive] = [
  {
    name: "moonbitlang/yacc",
    version: "0.7.26",
    checksum: "1834eeb7a6a2ab9cbbe1cbfdb2bc3df43fe296b5dfe89ec53cd2802a747657a7",
  },
  {
    name: "moonbitlang/async",
    version: "0.22.4",
    checksum: "2ffdb85cb229cfe9219161a7f2b959215a79a0d75b7e642cb346713f168a1457",
  },
]

///|
pub fn Archive::short(self : Archive) -> String {
  @path.Path(self.name).basename().to_owned()
}

///|
pub fn Archive::file(self : Archive) -> String {
  self.short() + "-" + self.version + ".zip"
}

///|
#derive(@json.FromJson, @json.ToJson)
pub(all) struct LockedModule {
  requested : String
  selected : Archive?
  source_dir : String?
  dependencies : Array[Archive]
  // None until manifests have been scanned. Some([]) locks an empty set.
  tools : Array[Tool]?
  error : String?
  failure : @model.StepKind?
}

///|
#derive(@json.FromJson, @json.ToJson)
pub(all) struct ModuleLock {
  format : Int32
  toolchain : String
  modules : Array[LockedModule]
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
pub fn module_spec(spec : String) -> (String, String?) raise {
  let parts = spec.split("@").collect()
  let path = parts[0].split("/").collect()
  guard parts.length() <= 2 &&
    path.length() == 2 &&
    path.all(@model.valid_token) else {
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
pub fn Archive::spec(self : Archive) -> String {
  self.name + "@" + self.version
}

///|
pub fn Archive::validate(self : Archive) -> Unit raise {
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
/// Version 3 distinguishes published Wasm assets from source ZIPs.
pub const LOCK_FORMAT = 3

///|
pub fn read_modules(text : String) -> Array[LockedModule] raise {
  let data = @json.parse(text)
  let entries : Array[LockedModule] = if data is Array(_) {
    let names : Array[String] = @json.from_json(data)
    names.map(requested => LockedModule::{
      requested,
      selected: None,
      source_dir: None,
      dependencies: [],
      tools: None,
      error: None,
      failure: None,
    })
  } else {
    let lock : ModuleLock = @json.from_json(data)
    guard lock.format == LOCK_FORMAT else {
      fail("Unsupported modules.lock.json format")
    }
    for item in lock.modules {
      let (name, v) = module_spec(item.requested)
      guard (item.error is Some(_)) == (item.failure is Some(_)) else {
        fail("Incomplete lock failure")
      }
      guard (match item.failure {
        Some(Resolve) => item.selected is None
        Some(Dependencies) | None => item.selected is Some(_)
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
        let requests : Map[String, Bool] = Map([])
        for t in item.tools.unwrap_or([]) {
          t.validate()
          guard !requests.contains(t.requested) else {
            fail("Duplicate tool request")
          }
          requests[t.requested] = true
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
pub fn graph_dependencies(
  text : String,
  archive : Archive,
) -> Array[String] raise {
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
pub fn root_packages(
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
pub fn verify_workspace(text : String, archives : Array[Archive]) -> Unit raise {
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
/// Choose one source for a run. Single and ListFile only accept bundled
/// fixtures. A list resolves paths relative to its own directory.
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
pub async fn inputs(input : Input) -> Array[String] {
  let (base, entries) : (String, Array[String]) = match input {
    Modules(_, _, false) => return []
    Modules(_, _, true) | Controlled | Mvp(_) =>
      return inputs(ListFile("fixtures/extended.json"))
    Single(path) => (".", [path])
    ListFile(path) =>
      (
        @path.Path(path).dirname().to_string(),
        @json.from_json(@json.parse(@fs.read_text(path))),
      )
  }
  guard !entries.is_empty() else { fail("Empty input list") }
  let root = @fs.realpath("fixtures")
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
      fail("Only bundled fixtures supported: " + path)
    }
    paths.push(path)
  }
  paths
}

///|
/// An input position is unique within this plan even for duplicate requests.
#derive(@json.FromJson, @json.ToJson)
pub(all) struct Target {
  // Present only for the three controlled registry requests.
  probe : String?
  id : Int32
  request : String
  synthetic : Bool
  scope : String
}

///|
#derive(@json.FromJson, @json.ToJson)
pub(all) struct Plan {
  format : Int32
  targets : Array[Target]
}

///|
pub fn schedule(
  modules : Array[String],
  probes : Bool,
  paths : Array[String],
) -> Plan {
  let targets : Array[Target] = []
  fn add(request : String, synthetic : Bool, scope : String, probe : String?) {
    targets.push({ id: targets.length(), request, synthetic, scope, probe, })
  }
  for spec in modules {
    add(spec, false, "module", None)
  }
  if probes {
    for name in ["fetch", "dependency", "install"] {
      add(name + "-error", true, "module", Some(name))
    }
  }
  for path in paths {
    add(path, true, "package", None)
  }
  { format: 1, targets, }
}
