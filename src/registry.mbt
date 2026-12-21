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
    text.contains("demo/lib@0.1.0") &&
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
  dir : String,
  meter : Meter,
) -> Package {
  let stages = meter.stages
  stages.push({ ..not_run("acquire"), status: "running", })
  @fs.write_text(
    dir + "/moon.mod",
    "name = \"demo/app\"\nimport { \"demo/lib@0.1.0\" }\n",
  )
  @fs.write_text(dir + "/moon.pkg", "")
  @fs.write_text(dir + "/app.mbt", "pub fn one() -> Int { 1 }\n")
  let requests = []
  let mut control = ""
  let command = if kind == "fetch" {
    [moon, "fetch", "demo/missing@0.1.0", "--no-update"]
  } else {
    [moon, "build", "--target", "wasm-gc"]
  }
  let start = @bench.monotonic_clock_start()
  let mut response = None
  @async.with_task_group() <| group => {
    let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever() <| ((req, conn) => {
        let available = kind == "install" ||
          (kind == "dependency" && req.path.has_suffix("version=0.0.9"))
        let entry = (if available { "200 " } else { "404 " }) + req.path
        if kind == "dependency" && available {
          control = "[control]\n" + entry + "\n"
        } else {
          requests.push(entry)
        }
        if !available {
          conn.send_response(404, "Not Found")
        } else {
          conn.send_response(200, "OK")
          if req.path.has_prefix("/api/") {
            let version = if kind == "install" { "0.1.0" } else { "0.0.9" }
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
    let base = "http://127.0.0.1:\{server.local_addr().port}"
    if kind == "dependency" {
      // A separate positive control proves the module has metadata for an
      // older version. Do not count our own request as evidence from moon.
      let (header, body) = @http.get(
        base + "/api/v0/registry/modules/demo/lib?version=0.0.9",
      )
      guard header.code == 200 &&
        body.json() is { "module": "demo/lib", "version": "0.0.9", .. } else {
        fail("Missing dependency control metadata")
      }
    }
    response = Some(
      @runner.host(command, cwd=dir, env={
        "PATH": @path.Path(moon).dirname().to_string() + ":/usr/bin",
        "HOME": dir,
        "MOON_HOME": dir + "/home",
        "MOON_REGISTRY_API": "1",
        "MOONCAKES_REGISTRY": base,
        "MOON_DEP_CACHE": dir + "/dep",
        "MOON_REGISTRY_CACHE": dir + "/reg",
        "NO_PROXY": "127.0.0.1",
        "no_proxy": "127.0.0.1",
        "NO_COLOR": "1",
        "LC_ALL": "C",
      }).run(15000),
    )
  }
  guard response is Some(result) else { fail("No registry response") }
  let elapsed = @runner.elapsed_ms(start)
  let evidence = save_evidence(
    out,
    index,
    "registry",
    result,
    "\{control}[requests]\n\{requests.join("\n")}\n",
  )
  let (name, outcome, diagnosis) = if result.expired() {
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
    reason: command_reason(outcome, None, ""),
    prebuild: None,
    prebuild_ms: None,
    log: Some(evidence.log),
    log_bytes: Some(evidence.log_bytes),
    disk_bytes: None,
    disk_delta_bytes: None,
    diagnosis: if outcome == "dependency_error" &&
      control != "" &&
      requests.any(p => p.has_prefix("404 ") && p.has_suffix("version=0.1.0")) {
      diagnosis +
      "\n包源对照：0.0.9 元数据返回 200，请求的 0.1.0 返回 404。单凭工具链诊断无法区分缺失与权限不足。"
    } else {
      diagnosis
    },
    status: category(outcome),
  }
  stages[0] = stage
  meter.snapshot()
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
    limits: None,
    disk_peak_bytes: None,
    tests: None,
    outcome,
    stages,
  }
}
