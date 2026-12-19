///|
/// Classify observed evidence, never the fixture name. The outer error can be
/// dependency resolution even when the inner failure came from ZIP extraction.
fn registry_failure(
  code : Int32,
  text : String,
  requests : Array[String],
) -> (String, String, String) {
  if code == 0 {
    return ("acquire", "unknown", "命令成功，未观察到预期的失败")
  }
  let cause = text.trim().to_owned()
  if requests.is_empty() {
    return ("acquire", "execution_error", "未收到包源请求\n" + cause)
  }
  if text.contains("When installing packages") &&
    requests.any(p => p.has_suffix(".zip")) {
    let msg = if text.contains("Invalid zip header") {
      "Invalid zip header"
    } else {
      "When installing packages"
    }
    return ("install", "install_error", msg + "\n" + cause)
  }
  if text.contains("Failed to read registry dependency") &&
    !requests.any(p => p.has_suffix(".zip")) {
    return (
      "resolve",
      "dependency_error",
      "demo/lib@0.1.0 · Failed to read registry dependency\n" + cause,
    )
  }
  if text.contains("Fetching demo/missing@0.1.0") &&
    text.contains("not found or access denied") {
    return (
      "fetch",
      "fetch_error",
      "demo/missing@0.1.0 · not found or access denied\n" + cause,
    )
  }
  (
    "acquire",
    "acquire_error",
    "获取或安装失败，具体步骤未定位\n" + cause,
  )
}

///|
async fn registry_probe(
  moon : String,
  kind : String,
  out : String,
  index : Int32,
) -> Package {
  let dir = @fs.realpath(out) + "/probe-\{index}-\{@env.now()}"
  @fs.mkdir(dir, allow_existing=false)
  defer @fs.remove(dir, recursive=true)
  @fs.write_text(
    dir + "/moon.mod",
    "name = \"demo/app\"\nimport { \"demo/lib@0.1.0\" }\n",
  )
  @fs.write_text(dir + "/moon.pkg", "")
  @fs.write_text(dir + "/app.mbt", "pub fn one() -> Int { 1 }\n")
  let requests = []
  let command = if kind == "fetch" {
    [moon, "fetch", "demo/missing@0.1.0", "--no-update"]
  } else {
    [moon, "build", "--target", "wasm-gc"]
  }
  let start = @env.now()
  let mut response = None
  @async.with_task_group() <| group => {
    let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever() <| ((req, conn) => {
        requests.push(req.path)
        let available = kind == "install" ||
          (kind == "dependency" && req.path.has_suffix("version=0.1.1"))
        if !available {
          conn.send_response(404, "Not Found")
        } else {
          conn.send_response(200, "OK")
          if req.path.has_prefix("/api/") {
            let version = if kind == "install" { "0.1.0" } else { "0.1.1" }
            // SHA-256 of the six bytes served in place of a zip archive.
            conn.text.write(
              (
                $|{"module":"demo/lib","visibility":"PUBLIC","version":"\{version}","checksum":"f526795c95399cea27c055c842c3d6ab018ed0fa4f66f701c28ab22dec28237b"}
              ),
            )
          } else {
            conn.text.write("broken")
          }
        }
      })
    }
    response = Some(
      timed(command, dir, 15000, env={
        "PATH": @path.Path(moon).dirname().to_string() + ":/usr/bin",
        "HOME": dir,
        "MOON_HOME": dir + "/home",
        "MOON_REGISTRY_API": "1",
        "MOONCAKES_REGISTRY": "http://127.0.0.1:\{server.local_addr().port}",
        "MOON_DEP_CACHE": dir + "/dep",
        "MOON_REGISTRY_CACHE": dir + "/reg",
        "NO_PROXY": "127.0.0.1",
        "no_proxy": "127.0.0.1",
        "NO_COLOR": "1",
        "LC_ALL": "C",
      }),
    )
  }
  guard response is Some(result) else { fail("No registry response") }
  let elapsed = (@env.now() - start).to_int()
  let evidence = save_evidence(
    out,
    index,
    "registry",
    result,
    "[requests]\n\{requests.join("\n")}\n",
  )
  let (name, outcome, diagnosis) = if expired(result) {
    ("acquire", "timeout", "包源命令超时")
  } else {
    registry_failure(
      result.exit_code,
      evidence.stdout + "\n" + evidence.stderr,
      requests,
    )
  }
  let stage : Stage = {
    name,
    command,
    elapsed_ms: Some(elapsed),
    exit_code: Some(result.exit_code),
    prebuild_ms: None,
    log: Some(evidence.log),
    diagnosis,
    status: if outcome == "unknown" {
      "unknown"
    } else {
      "failed"
    },
  }
  let stages = [stage]
  if outcome != "unknown" {
    stages.push(not_run("build"))
  }
  stages.push(not_run("test"))
  {
    name: kind + "-error",
    path: if kind == "fetch" {
      "demo/missing@0.1.0"
    } else {
      "demo/app → demo/lib@0.1.0"
    },
    synthetic: Some(true),
    scope: Some("module"),
    version: None,
    tests: None,
    outcome,
    stages,
  }
}
