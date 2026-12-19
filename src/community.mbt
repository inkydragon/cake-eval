///|
/// The last two archives bootstrap the offline code generator only.
priv struct Archive {
  name : String
  version : String
  checksum : String
}

///|
let community : Array[Archive] = [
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
let bootstrap : Array[Archive] = [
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
fn Archive::short(self : Archive) -> String {
  @path.Path(self.name).basename().to_owned()
}

///|
fn Archive::file(self : Archive) -> String {
  self.short() + "-" + self.version + ".zip"
}

///|
fn check_success(
  result : @process.ProcessResult,
  action : String,
) -> Unit raise {
  guard result.exit_code == 0 else {
    fail("\{action} · exit \{result.exit_code}\n\{result.stderr_text()}")
  }
}

///|
/// The downloader is the only networked sandbox. No project, toolchain,
/// credentials or writable host paths are mounted. Only its stdout is cached.
async fn download(archive : Archive) -> Bytes {
  let args = [
    ..isolation(),
    "--share-net",
    "--ro-bind",
    "/etc/ssl/certs",
    "/etc/ssl/certs",
    "--ro-bind",
    "/etc/resolv.conf",
    "/etc/resolv.conf",
    "--ro-bind",
    "/etc/hosts",
    "/etc/hosts",
    "--",
    "/usr/bin/curl",
    "-qfsSL",
    "--proto",
    "=https",
    "--proto-redir",
    "=https",
    "--retry",
    "2",
    "--max-time",
    "30",
    "--max-filesize",
    "5000000",
    "https://download.mooncakes.io/user/\{archive.name}/\{archive.version}.zip",
  ]
  let result = timed(args, ".", 95000)
  check_success(result, "Download " + archive.name)
  result.stdout_binary()
}

///|
async fn verify(archive : Archive, path : String) -> Unit {
  guard @fs.kind(path, follow_symlink=false) == Regular else {
    fail("Expected file: " + path)
  }
  let sum = @process.run(
    "/usr/bin/sha256sum",
    ["--", path],
    stdout=Collect,
    stderr=Collect,
  )
  check_success(sum, "SHA-256")
  guard sum.stdout_text().has_prefix(archive.checksum + " ") else {
    fail("SHA-256 mismatch: " + path)
  }
}

///|
async fn ensure_archive(archive : Archive, cache : String) -> Unit {
  let path = cache + "/" + archive.file()
  if @fs.exists(path) {
    return verify(archive, path)
  }
  let data = download(archive)
  let tmp = path + ".part-\{@env.now()}"
  @fs.write_binary(tmp, data, create_mode=CreateNew)
  defer @fs.remove(tmp, allow_missing=true)
  verify(archive, tmp)
  @fs.rename(tmp, path, replace=false)
}

///|
#derive(@json.FromJson, @json.ToJson)
priv struct Prepared {
  generation : String
  toolchain : String
  preparation_ms : Int32
  archive_ms : Int32
}

///|
/// Materialize a fresh generation. Publish the pointer only after a successful
/// bootstrap so a failed preparation cannot invalidate a working offline run.
pub async fn prepare(cache~ : String, toolchain~ : String) -> Unit {
  let start = @env.now()
  let moon = @fs.realpath(toolchain)
  guard @path.Path(moon).basename() == "moon" else {
    fail("Expected the toolchain bin/moon executable")
  }
  let toolchain = version(moon)
  guard !cache.trim().is_empty() else { fail("Empty cache path") }
  @fs.mkdir(cache, recursive=true, allow_existing=true)
  let cache = @fs.realpath(cache)
  let generation = start.to_string()
  let root = cache + "/work-" + generation
  let mut mounts = []
  for archive in [..community, ..bootstrap] {
    ensure_archive(archive, cache)
    mounts = [
      ..mounts,
      "--ro-bind",
      cache + "/" + archive.file(),
      "/input/" + archive.short() + ".zip",
    ]
  }
  let archive_ms = (@env.now() - start).to_int()
  @fs.mkdir(root, allow_existing=false)
  let command = [
    ..sandbox(moon),
    ..mounts,
    "--bind",
    root,
    "/work",
    "--chdir",
    "/work",
    "--",
    "/bin/bash",
    "-ec",
    setup,
  ]
  let result = timed(command, ".", 60000)
  check_success(result, "Prepare isolated module tree")
  let state : Prepared = {
    generation,
    toolchain,
    archive_ms,
    preparation_ms: (@env.now() - start).to_int(),
  }
  let tmp = cache + "/ready-" + generation + ".json"
  @fs.write_text(
    tmp,
    @json.ToJson::to_json(state).stringify(indent=2),
    create_mode=CreateNew,
  )
  @fs.rename(tmp, cache + "/ready.json", replace=true)
}

///|
async fn community_targets(
  moon : String,
  toolchain : String,
  cache : String,
) -> (Prepared, Array[Target]) {
  guard @fs.exists(cache + "/ready.json") else {
    fail("Run cake-eval prepare --suite mvp first")
  }
  let cache = @fs.realpath(cache)
  let state : Prepared = @json.from_json(
    @json.parse(@fs.read_text(cache + "/ready.json")),
  )
  guard state.toolchain == toolchain &&
    state.generation.iter().all(c => c >= '0' && c <= '9') else {
    fail("Cache and toolchain mismatch. Repeat prepare --suite mvp.")
  }
  let root = cache + "/work-" + state.generation
  let targets = []
  let tools = root + "/bin"
  guard @fs.realpath(tools) == tools && @fs.exists(tools + "/stage") else {
    fail("Missing tools. Repeat prepare --suite mvp.")
  }
  for archive in community {
    let dir = root + "/" + archive.short()
    guard @fs.realpath(dir) == dir else { fail("Invalid module directory") }
    let workspace = archive.short() == "moon_config"
    let prefix = [
      ..sandbox(moon),
      "--ro-bind",
      tools,
      "/tools",
      "--bind",
      dir,
      "/work",
      "--chdir",
      if workspace {
        "/work/app"
      } else {
        "/work"
      },
      "--",
      "/tools/stage",
    ]
    targets.push(Target::{
      name: archive.name,
      path: archive.name + "@" + archive.version,
      version: Some(archive.version),
      synthetic: false,
      cwd: ".",
      prefix,
      options: if workspace {
        [".", "--frozen"]
      } else {
        ["--frozen"]
      },
    })
  }
  let probe = timed([..sandbox(moon), "--", "/bin/true"], ".", 5000)
  check_success(probe, "Bubblewrap unavailable")
  (state, targets)
}
