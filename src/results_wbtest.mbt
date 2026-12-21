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
  let saved = decode(text)
  let counts = summarize(saved).counts
  assert_eq(counts["failed"], 3)
  for key in ["passed", "skipped", "no_tests", "unknown"] {
    assert_eq(counts[key], 1)
  }
  let page = render(saved, "")
  assert_true(
    page.contains("&lt;script&gt;&amp;") && page.contains("&lt;img src=x&gt;"),
  )
  assert_false(page.contains("<fake>") || page.contains("<script>&"))
  assert_true(page.contains("未运行"))
}

///|
test "report timestamp is UTC including leap days" {
  assert_eq(utc("0"), "1970-01-01  00:00:00 UTC")
  assert_eq(utc("951782400000"), "2000-02-29  00:00:00 UTC")
  assert_eq(utc("invalid"), "—")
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
test "log links stay within the logs directory" {
  assert_true(safe_log("logs/10-registry.log"))
  for
    path in [
      "logs/../private.log", "logs/%2e%2e/secret.log", "//bad", "logs/a\\b.log",
      "logs/\".log",
    ] {
    assert_false(safe_log(path))
  }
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
test "relative log paths encode fragment and query delimiters" {
  assert_eq(log_base("."), "")
  assert_eq(log_base("../run #1?100%"), "../run%20%231%3F100%25/")
}

///|
test "budget hints keep cache states and failure causes separate" {
  let run = decode(
    (
      #|{"source":"mixed","backend":"wasm-gc","started_ms":"0","toolchain":"moon","community_ms":11000,"cache_state":"warm",
      #| "packages":[{"synthetic":false,"name":"lib<a>","path":"src","outcome":"passed",
      #| "stages":[{"name":"build","status":"passed","command":[],"diagnosis":"","elapsed_ms":500},
      #| {"name":"test","status":"passed","command":[],"diagnosis":"","elapsed_ms":2000}]}]}
    ),
  )
  assert_eq(run.packages[0].elapsed(), Some(2500))
  let note = budget_note(run)
  assert_true(note.contains("lib&lt;a&gt; · 测试 2000 ms"))
  assert_eq(budget_note({ ..run, cache_state: Some("cold"), }), "")
  assert_eq(budget_note({ ..run, cache_state: Some("partial"), }), "")
  assert_eq(budget_note({ ..run, cache_state: None, }), "")
  assert_eq(summarize(run).counts["passed"], 1)
}

///|
test "summaries distinguish module failures from test counts and exclude fixtures" {
  let run = decode(
    (
      #|{"source":"mixed","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[
      #|{"synthetic":false,"name":"a","path":"a","outcome":"execution_error","stages":[],"tests":{"total":3,"passed":2,"skipped":1,"failed":0}},
      #|{"synthetic":true,"name":"b","path":"b","outcome":"test_failure","stages":[],"tests":{"total":1,"passed":0,"skipped":0,"failed":1}}]}
    ),
  )
  let summary = summarize(run)
  assert_eq(summary.counts["failed"], 2)
  assert_true(summary.headline.contains("1 个真实模块评测失败"))
  assert_true(
    summary.headline.contains("3 条测试，2 通过、0 失败、1 跳过"),
  )
  let partial = summarize({
    ..run,
    packages: [{ ..run.packages[0], tests: None, }],
  })
  assert_true(partial.headline.contains("缺少测试计数"))
  assert_false(partial.headline.contains("0 条测试"))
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
  assert_eq(label(result.outcome), "测试失败")
}

///|
test "only preparation stages participate in the installation summary" {
  let run = decode(
    (
      #|{"source":"community","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[
      #|{"synthetic":false,"name":"a","path":"a","outcome":"failed","stages":[]}]}
    ),
  )
  let installed = { ..not_run("install"), status: "passed", }
  let cleanup = { ..not_run("cleanup"), status: "failed", }
  let pkg = { ..run.packages[0], stages: [installed, cleanup], }
  assert_eq(install_step(pkg, run), flow_step("install", "passed", "通过"))
  for
    name in [
      "resolve", "dependencies", "fetch", "install", "workspace", "acquire",
    ] {
    let failure = { ..not_run(name), status: "failed", }
    assert_eq(
      install_step({ ..pkg, stages: [cleanup, failure], }, run),
      flow_step(name, "failed", "失败"),
    )
  }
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
test "report separates limits, unsupported backends and environment errors" {
  let run = decode(
    (
      #|{"source":"community","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[
      #|{"name":"a","path":"a","outcome":"target_disk_limit","stages":[]},
      #|{"name":"b","path":"b","outcome":"timeout","stages":[]},
      #|{"name":"c","path":"c","outcome":"unsupported_backend","stages":[]},
      #|{"name":"d","path":"d","outcome":"environment_error","stages":[]},
      #|{"name":"e","path":"e","outcome":"test_failure","stages":[]}]}
    ),
  )
  let counts = summarize(run).counts
  assert_eq(counts["failed"], 1)
  assert_eq(counts["resources"], 2)
  let page = render(run, "")
  for key in ["failed", "resources", "unsupported_backend", "environment_error"] {
    assert_true(page.contains("data-status=\"" + key + "\""))
    assert_true(page.contains("<option value=\"" + key + "\""))
  }
}
