///|
pub async fn registry_probe(
  moon : String,
  kind : String,
  dir : String,
  meter : @collect.Trial,
) -> Unit {
  let stages = meter.stages
  let o = @records.observation(Install, 0)
  stages.push(o)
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
    [moon, "build", "--target", @policy.BACKEND]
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
      meter.session.run(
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
        }),
        @policy.WORKSPACE_CHECK_MS,
      ),
    )
  }
  guard response is Some(result) else { fail("No registry response") }
  let elapsed = @runner.elapsed_ms(start)

  stages[0] = {
    ..o,
    command,
    end: meter.session.position(),
    elapsed_ms: Some(elapsed),
    exit_code: Some(result.exit_code),
    timed_out: result.expired(),
    requests: Some(requests),
    control: Some(control),
  }
  meter.path = if kind == "fetch" {
    "demo/missing@0.1.0"
  } else {
    "demo/app → demo/lib@0.1.0"
  }
  meter.snapshot()
}
