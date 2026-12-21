///|
test "parse final text line after JSON diagnostics and tolerate CRLF" {
  let s = "{\"message\":\"failure\"}\r\nTotal tests: 3, passed: 1, failed: 1, skipped: 1.\r\n"
  assert_true(
    summary(s) ==
    Some({ total: 3, passed: 1, failed: 1, skipped: 1, unsupported: None, }),
  )
  assert_eq(classify("test", 2, false, summary(s)), "test_failure")
}

///|
test "reject invalid or incomplete evidence, even on successful exit" {
  for
    s in [
      "", "ok", "Total tests: 1, passed: 0, failed: 0.", "Total tests: 1, passed: 1, failed: 0.\ntruncated",
      "Total tests: 1, passed: 1, failed: -1.", "Total tests: 0, passed: 0, failed: 0x0.",
    ] {
    assert_true(summary(s) is None)
    assert_eq(classify("test", 0, false, summary(s)), "unknown")
  }
}

///|
test "distinguish skipped, absent and executed tests" {
  let zero = summary("Total tests: 0, passed: 0, failed: 0.")
  let skip = summary("Total tests: 1, passed: 0, failed: 0, skipped: 1.")
  let pass = summary("Total tests: 2, passed: 1, failed: 0, skipped: 1.")
  assert_eq(classify("test", 0, false, zero), "no_tests")
  assert_eq(classify("test", 0, false, skip), "skipped")
  assert_eq(classify("test", 0, false, pass), "passed")
  assert_eq(classify("test", 1, false, pass), "execution_error")
}

///|
test "compiler diagnosis has priority over generic output" {
  let (compiler, msg) = diagnostic(
    "warning\n{\"$message_type\":\"diagnostic\",\"level\":\"error\",\"path\":\"/dir/x.mbt\",\"loc\":\"1:1\",\"message\":\"bad type\"}",
  )
  assert_true(compiler)
  assert_eq(msg, "x.mbt:1:1 bad type")
  assert_eq(classify("build", 255, compiler, None), "compile_error")
  assert_eq(classify("test", 1, compiler, None), "test_compile_error")
  assert_eq(classify("build", 255, false, None), "build_error")
}

///|
test "round trip null fields, count packages and escape text" {
  let cases = [
    "passed", "compile_error", "test_failure", "test_compile_error", "no_tests",
    "skipped", "unknown",
  ]
  let run : Run = {
    cake_eval_version: None,
    termination: None,
    source: "controlled",
    elapsed_ms: None,
    preparation_ms: None,
    archive_ms: None,
    unpack_ms: None,
    bootstrap_ms: None,
    community_ms: None,
    cache_state: None,
    toolchain: "<fake>",
    backend: "wasm-gc",
    started_ms: "0",
    packages: cases.map(outcome => Package::{
      name: "<script>&",
      synthetic: Some(true),
      scope: Some("package"),
      version: None,
      path: "\"dir\"",
      outcome,
      limits: None,
      disk_peak_bytes: None,
      tests: None,
      stages: [
        {
          name: "test",
          status: "not_run",
          command: [],
          elapsed_ms: None,
          exit_code: None,
          reason: None,
          prebuild: None,
          prebuild_ms: None,
          diagnosis: "<img src=x>",
          log: None,
          disk_bytes: None,
          disk_delta_bytes: None,
          log_bytes: None,
        },
      ],
    }),
  }
  let text = @json.ToJson::to_json(run).stringify()
  assert_true(text.contains("\"exit_code\":null"))
  assert_eq(decode(text).packages.length(), cases.length())
  let page = @report.render_json(text)
  assert_true(page.contains("本次 3 个失败"))
  assert_true(
    page.contains("&lt;script&gt;&amp;") && page.contains("&lt;img src=x&gt;"),
  )
  assert_false(page.contains("<fake>") || page.contains("<script>&"))
  assert_true(page.contains("未运行"))
}

///|
test "decode legacy run without target metadata" {
  let run = decode(
    (
      #|{"source":"controlled","toolchain":"moon","backend":"wasm-gc","started_ms":"0","packages":[{"name":"ok","path":"ok","outcome":"passed","stages":[],"tests":null}]}
    ),
  )
  assert_true(run.packages[0].synthetic is None && run.elapsed_ms is None)
}

///|
test "registry evidence includes installation context and an archive request" {
  let cause = "Failed to resolve the module dependency graph\nWhen installing packages\nInvalid zip header"
  let (_, install, _) = registry_failure(255, cause, ["/user/demo.zip"])
  let (_, ambiguous, _) = registry_failure(255, cause, ["/api/info"])
  let (_, offline, _) = registry_failure(255, cause, [])
  let (_, success, _) = registry_failure(0, cause, ["/user/demo.zip"])
  assert_eq(install, "install_error")
  assert_eq(ambiguous, "acquire_error")
  assert_eq(offline, "execution_error")
  assert_eq(success, "unknown")
}

///|
test "prebuild is optional and measured within one command" {
  assert_eq(
    generator_time("warning\ncake-eval:yacc-ms=17\ncake-eval:yacc-ms=34\n"),
    Some(51),
  )
  assert_true(generator_time("no generator") is None)
  assert_true(generator_time("cake-eval:yacc-ms=bad") is None)
}

///|
async test "a timed out target retains logs, skips tests and permits the next target" {
  let root = @fs.realpath(".") + "/_build/timeout-\{@env.now()}"
  @fs.mkdir(root, allow_existing=false, recursive=true)
  defer @fs.remove(root, recursive=true)
  @fs.mkdir(root + "/logs")
  let tool = root + "/mock-moon"
  @fs.write_text(
    tool,
    (
      #|#!/bin/sh
      #|echo "started $1"
      #|if [ "$1" = build ]; then sleep 8; fi
      #|echo 'Total tests: 1, passed: 1, failed: 0.'
    ),
    permission=0o755,
  )
  let first = evaluate(tool, local_target(root), root, 0, budget_ms=150)
  assert_eq(first.outcome, "timeout")
  assert_eq(first.stages[1].status, "not_run")
  assert_true(first.tests is None)
  assert_true(
    @fs.read_text(root + "/logs/0-build.log").contains("started build"),
  )
  assert_true(first.stages[0].elapsed_ms.unwrap() < 4000)
  let next = evaluate("/bin/echo", local_target(root), root, 1)
  assert_eq(next.stages[0].status, "passed")
  assert_eq(next.outcome, "unknown")
}

///|
test "tool error wins over leading warnings and progress" {
  let result = assess(
    "build",
    1,
    (
      #|{"level":"warning","message":"deprecated"}
    ),
    "progress\nError: failed to run script\n",
    false,
    15000,
  )
  assert_eq(result.outcome, "build_error")
  assert_eq(result.diagnosis, "Error: failed to run script")
  assert_eq(category(result.outcome), "failed")
}

///|
test "avoid counting partial evidence following interrupted or failed compilation" {
  let out = "Total tests: 1, passed: 1, failed: 0."
  let interrupted = assess("test", 124, out, "", true, 15000)
  assert_eq(interrupted.outcome, "timeout")
  assert_true(interrupted.tests is None)
  let compile = assess(
    "test",
    1,
    out,
    (
      #|{"$message_type":"diagnostic","level":"error","path":"foo/bar.mbt","loc":"1:2","message":"bad type"}
    ),
    false,
    15000,
  )
  assert_eq(compile.outcome, "test_compile_error")
  assert_true(compile.tests is None)
  let other = assess("test", 1, out, "Error: execution failed", false, 15000)
  assert_eq(other.outcome, "execution_error")
  assert_true(other.tests is Some({ passed: 1, .. }))
}

///|
test "unknown and omitted stage statuses are not successes" {
  assert_eq(category("not_run"), "unknown")
  assert_eq(category("new_outcome"), "unknown")
  assert_eq(category("built"), "unknown")
  let empty = assess("test", 0, "", "", false, 15000)
  assert_eq(empty.outcome, "unknown")
  assert_false(empty.diagnosis.is_empty())
}

///|
test "test output is not automatically compiler or assertion evidence" {
  let noise =
    #|{"level":"error","path":"demo.json","loc":"1:1","message":"expected"}
    #|{"test_name":"logger","message":"unrelated"}
  let pass = assess(
    "test",
    0,
    noise + "\nTotal tests: 1, passed: 1, failed: 0.",
    "",
    false,
    15000,
  )
  assert_eq(pass.outcome, "passed")
  let failure =
    #|{"package":"demo/ok","filename":"math.mbt","index":"0","test_name":"real","message":"4 != 5"}
    #|Total tests: 1, passed: 0, failed: 1.
  let result = assess("test", 2, noise + "\n" + failure, "", false, 15000)
  assert_eq(result.diagnosis, "real · 4 != 5")
}

///|
test "unsupported test cases do not hide executed tests" {
  let text = "Total tests: 101, passed: 95, failed: 0, unsupported: 6."
  assert_eq(classify("test", 0, false, summary(text)), "passed")
  let both = summary(
    "Total tests: 3, passed: 0, failed: 0, skipped: 1, unsupported: 2.",
  )
  assert_true(both is Some({ skipped: 1, unsupported: Some(2), .. }))
  let failed = summary(
    "Total tests: 658, passed: 587, failed: 12, unsupported: 59.",
  )
  assert_eq(classify("test", 1, false, failed), "test_failure")
  assert_eq(classify("test", 0, false, both), "skipped")
  assert_true(
    summary(
      "Total tests: 2, passed: 0, failed: 0, unsupported: 1, unsupported: 1.",
    )
    is None,
  )
  assert_true(
    summary("Total tests: 1, passed: 1, failed: 0, unsupported: 1.") is None,
  )
}

///|
async test "large diagnostics retain the actual final test summary" {
  let root = @fs.tmpdir(prefix="cake-eval-tail")
  defer @fs.remove(root, recursive=true)
  @fs.mkdir(root + "/logs")
  let tool = root + "/moon"
  @fs.write_text(
    tool,
    (
      #|#!/bin/sh
      #|head -c 1100000 /dev/zero
      #|echo
      #|if [ "$1" = test ]; then echo 'Total tests: 1, passed: 1, failed: 0.'; fi
    ),
    permission=0o755,
  )
  let item = evaluate(tool, local_target(root), root, 0)
  assert_eq(item.outcome, "passed")
  assert_true(item.stages[1].diagnosis.contains("截断"))
  assert_true(item.tests is Some({ passed: 1, .. }))
}

///|
fn decode(text : String) -> Run raise {
  // Derived FromJson expects absent optional fields for None.
  let data = @json.parse(text).transform(
    Replacer((key, v) => {
      match v {
        Null => None
        Number(_, ..) if key == "disk_bytes" ||
          key == "disk_delta_bytes" ||
          key == "log_bytes" ||
          key == "disk_peak_bytes" => Some(Json::string(v.stringify()))
        _ => Some(v)
      }
    }),
  )
  @json.from_json(data)
}

///|
test "ge70: distinguish graph and extern backend failures from ordinary diagnostics" {
  let graph = "1: Selected backend 'wasm-gc' is incompatible with the dependency graph. Dependency path: a -> b"
  assert_eq(
    assess("build", 1, "", "Caused by:\n    " + graph, false, 5000).outcome,
    "unsupported_backend",
  )
  for (stage, lang) in [("build", "C"), ("test", "js")] {
    let diagnostic = "{\"$message_type\":\"diagnostic\",\"level\":\"error\",\"path\":\"ffi.mbt\",\"loc\":\"1:1\",\"message\":\"extern \\\"" +
      lang +
      "\\\" is unsupported in wasm-gc backend.\"}"
    let result = assess(stage, 1, diagnostic, "", false, 5000)
    assert_eq(result.outcome, "unsupported_backend")
    assert_true(result.diagnosis.has_prefix("ffi.mbt:1:1"))
  }
  assert_eq(
    assess(
      "test", 2, "Total tests: 1, passed: 0, failed: 1.", graph, false, 5000,
    ).outcome,
    "test_failure",
  )
}

///|
test "prebuild evidence belongs to the invoking command" {
  let start = "INFO n2::work:774: executing build buildid=BuildId(1) location=a/b@RunPrebuild_0:0\n"
  let done = "INFO n2::work:858: build succeeded buildid=BuildId(1) location=a/b@RunPrebuild_0:0\n"
  assert_true(
    prebuild_observation(start, 1, false) is Some({ status: "unknown", }),
  )
  assert_true(
    prebuild_observation(start + done, 1, false) is Some({ status: "passed", }),
  )
  for
    line in [
      "Error: failed to run script a/b out.mbt (prebuild): tool exec", "1: a/b@RunPrebuild_1:0: input /work/m0/tests/x missing",
      "INFO n2::work:841: build failed buildid=BuildId(1) location=a/b@RunPrebuild_0:0",
    ] {
    assert_true(
      prebuild_observation(start + done + line, 1, true)
      is Some({ status: "failed", }),
    )
  }
  assert_true(prebuild_observation("", 0, false) is None)
  assert_true(prebuild_observation("", 0, true) is Some({ status: "passed", }))
}

///|
test "prebuild causes require a failed generator, regardless of parent command" {
  let failed = Some(Prebuild::{ status: "failed", })
  for
    (log, code, subject) in [
      ("/bin/sh: 1: node: not found", "missing_tool", "node"),
      ("gen-fonts: 115: awk: not found", "missing_tool", "awk"),
      (
        "cake-eval:unsupported-moonx=owner/tool@0.2.0", "unsupported_tool", "owner/tool@0.2.0",
      ),
      (
        "1: a/b@RunPrebuild_1:0: input /work/m0/tests/a.mly missing", "missing_input",
        "/work/m0/tests/a.mly",
      ),
      (
        "Failed to resolve registry dependency `owner/lib` for module `a/b`", "dependency_error",
        "owner/lib",
      ),
    ] {
    for outcome in ["build_error", "execution_error"] {
      assert_true(
        command_reason(outcome, failed, log) == Some(cause(code, subject~)),
      )
      assert_true(
        command_reason(outcome, None, log) == Some(cause("command_failed")),
      )
    }
    assert_true(command_reason("passed", None, log) is None)
    assert_true(
      command_reason("timeout", failed, log) == Some(cause("timeout")),
    )
  }
}
