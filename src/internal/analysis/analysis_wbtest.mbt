///|
test "parse final text line after JSON diagnostics and tolerate CRLF" {
  let s = "{\"message\":\"failure\"}\r\nTotal tests: 3, passed: 1, failed: 1, skipped: 1.\r\n"
  assert_true(
    summary(s) ==
    Some({ total: 3, passed: 1, failed: 1, skipped: 1, unsupported: None, }),
  )
  assert_eq(classify(Test, 2, false, summary(s)).key(), "test_failure")
}

///|
test "reject invalid or incomplete evidence, even on successful exit" {
  for
    s in [
      "", "ok", "Total tests: 1, passed: 0, failed: 0.", "Total tests: 1, passed: 1, failed: 0.\ntruncated",
      "Total tests: 1, passed: 1, failed: -1.", "Total tests: 0, passed: 0, failed: 0x0.",
    ] {
    assert_true(summary(s) is None)
    assert_eq(classify(Test, 0, false, summary(s)).key(), "unknown")
  }
}

///|
test "distinguish skipped, absent and executed tests" {
  let zero = summary("Total tests: 0, passed: 0, failed: 0.")
  let skip = summary("Total tests: 1, passed: 0, failed: 0, skipped: 1.")
  let pass = summary("Total tests: 2, passed: 1, failed: 0, skipped: 1.")
  assert_eq(classify(Test, 0, false, zero).key(), "no_tests")
  assert_eq(classify(Test, 0, false, skip).key(), "skipped")
  assert_eq(classify(Test, 0, false, pass).key(), "passed")
  assert_eq(classify(Test, 1, false, pass).key(), "execution_error")
}

///|
test "compiler diagnosis has priority over generic output" {
  let (compiler, msg) = diagnostic(
    "warning\n{\"$message_type\":\"diagnostic\",\"level\":\"error\",\"path\":\"/dir/x.mbt\",\"loc\":\"1:1\",\"message\":\"bad type\"}",
  )
  assert_true(compiler)
  assert_eq(msg, "x.mbt:1:1 bad type")
  assert_eq(classify(Build, 255, compiler, None).key(), "compile_error")
  assert_eq(classify(Test, 1, compiler, None).key(), "test_compile_error")
  assert_eq(classify(Build, 255, false, None).key(), "build_error")
}

///|
test "registry evidence includes installation context and an archive request" {
  let cause = "Failed to resolve the module dependency graph\nWhen installing packages\nInvalid zip header"
  let (_, install, _) = registry_failure(255, cause, ["/user/demo.zip"])
  let (_, ambiguous, _) = registry_failure(255, cause, ["/api/info"])
  let (_, offline, _) = registry_failure(255, cause, [])
  let (_, success, _) = registry_failure(0, cause, ["/user/demo.zip"])
  assert_eq(install.key(), "install_error")
  assert_eq(ambiguous.key(), "acquire_error")
  assert_eq(offline.key(), "execution_error")
  assert_eq(success.key(), "unknown")
}

///|
test "prebuild is optional and measured within one command" {
  assert_eq(
    generator_time("warning\ncake-eval:yacc-ms=17\ncake-eval:yacc-ms=34\n"),
    Some(51),
  )
  assert_eq(generator_time("cake-eval:tool-ms=20000"), Some(20000))
  assert_true(
    generator_time("cake-eval:yacc-ms=2147483647\ncake-eval:yacc-ms=1") is None,
  )
  assert_true(generator_time("no generator") is None)
  assert_true(generator_time("cake-eval:yacc-ms=bad") is None)
}

///|
test "tool error wins over leading warnings and progress" {
  let result = assess(
    Build,
    1,
    (
      #|{"level":"warning","message":"deprecated"}
    ),
    "progress\nError: failed to run script\n",
    false,
    15000,
  )
  assert_eq(result.outcome.key(), "build_error")
  assert_eq(result.diagnosis, "Error: failed to run script")
  assert_eq(result.outcome.status().key(), "failed")
}

///|
test "avoid counting partial evidence following interrupted or failed compilation" {
  let out = "Total tests: 1, passed: 1, failed: 0."
  let interrupted = assess(Test, 124, out, "", true, 15000)
  assert_eq(interrupted.outcome.key(), "timeout")
  assert_true(interrupted.tests is None)
  let compile = assess(
    Test,
    1,
    out,
    (
      #|{"$message_type":"diagnostic","level":"error","path":"foo/bar.mbt","loc":"1:2","message":"bad type"}
    ),
    false,
    15000,
  )
  assert_eq(compile.outcome.key(), "test_compile_error")
  assert_true(compile.tests is None)
  let other = assess(Test, 1, out, "Error: execution failed", false, 15000)
  assert_eq(other.outcome.key(), "execution_error")
  assert_true(other.tests is Some({ passed: 1, .. }))
}

///|
test "unknown and omitted stage statuses are not successes" {
  let empty = assess(Test, 0, "", "", false, 15000)
  assert_eq(empty.outcome.key(), "unknown")
  assert_false(empty.diagnosis.is_empty())
}

///|
test "test output is not automatically compiler or assertion evidence" {
  let noise =
    #|{"level":"error","path":"demo.json","loc":"1:1","message":"expected"}
    #|{"test_name":"logger","message":"unrelated"}
  let pass = assess(
    Test,
    0,
    noise + "\nTotal tests: 1, passed: 1, failed: 0.",
    "",
    false,
    15000,
  )
  assert_eq(pass.outcome.key(), "passed")
  let failure =
    #|{"package":"demo/ok","filename":"math.mbt","index":"0","test_name":"real","message":"4 != 5"}
    #|Total tests: 1, passed: 0, failed: 1.
  let result = assess(Test, 2, noise + "\n" + failure, "", false, 15000)
  assert_eq(result.diagnosis, "real · 4 != 5")
}

///|
test "unsupported test cases do not hide executed tests" {
  let text = "Total tests: 101, passed: 95, failed: 0, unsupported: 6."
  assert_eq(classify(Test, 0, false, summary(text)).key(), "passed")
  let both = summary(
    "Total tests: 3, passed: 0, failed: 0, skipped: 1, unsupported: 2.",
  )
  assert_true(both is Some({ skipped: 1, unsupported: Some(2), .. }))
  let failed = summary(
    "Total tests: 658, passed: 587, failed: 12, unsupported: 59.",
  )
  assert_eq(classify(Test, 1, false, failed).key(), "test_failure")
  assert_eq(classify(Test, 0, false, both).key(), "skipped")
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
test "ge70: distinguish graph and extern backend failures from ordinary diagnostics" {
  let graph = "1: Selected backend 'wasm-gc' is incompatible with the dependency graph. Dependency path: a -> b"
  assert_eq(
    assess(Build, 1, "", "Caused by:\n    " + graph, false, 5000).outcome.key(),
    "unsupported_backend",
  )
  for
    (stage, lang) in [
      (@model.StageKind::Build, "C"),
      (@model.StageKind::Test, "js"),
    ] {
    let diagnostic = "{\"$message_type\":\"diagnostic\",\"level\":\"error\",\"path\":\"ffi.mbt\",\"loc\":\"1:1\",\"message\":\"extern \\\"" +
      lang +
      "\\\" is unsupported in wasm-gc backend.\"}"
    let result = assess(stage, 1, diagnostic, "", false, 5000)
    assert_eq(result.outcome.key(), "unsupported_backend")
    assert_true(result.diagnosis.has_prefix("ffi.mbt:1:1"))
  }
  assert_eq(
    assess(Test, 2, "Total tests: 1, passed: 0, failed: 1.", graph, false, 5000).outcome.key(),
    "test_failure",
  )
}

///|
test "prebuild evidence belongs to the invoking command" {
  let start = "INFO n2::work:774: executing build buildid=BuildId(1) location=a/b@RunPrebuild_0:0\n"
  let done = "INFO n2::work:858: build succeeded buildid=BuildId(1) location=a/b@RunPrebuild_0:0\n"
  assert_true(
    prebuild_observation(start, 1, false) is Some({ status: Unknown, }),
  )
  assert_true(
    prebuild_observation(start + done, 1, false) is Some({ status: Passed, }),
  )
  for
    line in [
      "Error: failed to run script a/b out.mbt (prebuild): tool exec", "1: a/b@RunPrebuild_1:0: input /work/m0/tests/x missing",
      "INFO n2::work:841: build failed buildid=BuildId(1) location=a/b@RunPrebuild_0:0",
    ] {
    assert_true(
      prebuild_observation(start + done + line, 1, true)
      is Some({ status: Failed, }),
    )
  }
  assert_true(prebuild_observation("", 0, false) is None)
  assert_true(prebuild_observation("", 0, true) is Some({ status: Passed, }))
}

///|
test "separate unsupported backends, infrastructure errors and compiler diagnostics" {
  let diagnostic = "Package 'x' does not support target backend 'wasm-gc'. Supported backends: [native, wasm]"
  let target = assess(
    Build,
    1,
    "",
    "Error: failed to run build\n" + diagnostic,
    false,
    15000,
  )
  assert_eq(target.outcome.key(), "unsupported_backend")
  assert_eq(target.diagnosis, diagnostic)
  assert_eq(
    assess(Build, 1, "", "bwrap: unavailable", false, 15000).outcome.key(),
    "environment_error",
  )
}

///|
test "selected packages can collectively reject wasm-gc" {
  let msg = "Selected package(s) do not support target backend 'wasm-gc': a/b ([js]), a/b/c ([native])"
  let result = assess(
    Build,
    1,
    "",
    "Error: failed to run build\n    " + msg,
    false,
    1000,
  )
  assert_eq(result.outcome.key(), "unsupported_backend")
  assert_eq(result.diagnosis, msg)
}

///|
test "moon tree manifest failures identify the locked member and retain evidence" {
  let members = Array::make(12, "moonbit-community/prettyprinter@0.4.12")
  members[11] = "Milky2018/xml@0.6.1"
  let raw =
    #|{"status":"failure","error":"failed to load `/work/m11/moon.mod`: `exclude` is no longer supported"}
  assert_eq(
    workspace_diagnosis(raw, members).0,
    "依赖 Milky2018/xml@0.6.1 · failed to load `/work/m11/moon.mod`: `exclude` is no longer supported",
  )
  assert_true(
    workspace_diagnosis(raw, members).1
    is Some(
      {
        code: UnsupportedManifest,
        module_name: Some("Milky2018/xml"),
        version: Some("0.6.1"),
        ..
      },
    ),
  )
  let old = "`moon.mod.json` at '/work/m0' is no longer supported."
  assert_eq(
    workspace_diagnosis(old, members).0,
    "目标 moonbit-community/prettyprinter@0.4.12 · " + old,
  )
  let unknown = "failed to load `/work/m12/moon.mod`"
  assert_eq(workspace_diagnosis(unknown, members).0, unknown)
  assert_eq(
    workspace_diagnosis("Timeout during workspace", members).0,
    "Timeout during workspace",
  )
}

///|
test "prebuild causes require a failed generator, regardless of parent command" {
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
    assert_eq(prebuild_reason(log).code.key(), code)
    assert_eq(prebuild_reason(log).subject, Some(subject))
  }
}

///|
test "linking belongs to test compilation and ambiguous failures stay on parent" {
  let events = "n2::work:841: build failed buildid=BuildId(1) location=org/pkg@Source@LinkCore:0"
  let e : Evidence = {
    stdout: "",
    stderr: "",
    tasks: events,
    truncated: false,
    log: None,
    log_bytes: None,
  }
  let o = { ..@records.observation(Test, 0), exit_code: Some(1), }
  let (test_stage, _) = command(o, e, 100)
  assert_true(test_stage.steps is [{ name: Compile, status: Failed, .. }])
  let (build, _) = command({ ..o, stage: Build, }, e, 100)
  assert_true(build.steps is [{ name: Link, status: Failed, .. }])
  let extra = "\nn2::work:841: build failed buildid=BuildId(2) location=org/lib@Source@Future:0"
  let (ambiguous, _) = command(o, { ..e, tasks: events + extra, }, 100)
  assert_true(ambiguous.reason is Some(_))
  assert_true(ambiguous.actions is [{ kind: Other("Future"), .. }])
}

///|
test "indexed C tasks and future target identifiers round trip" {
  let items = actions(
    "n2::work:841: build failed buildid=BuildId(1) location=a/b@FutureTarget@BuildCStub_2:0",
  )
  let restored : Array[@model.Action] = @records.decode(@records.encode(items))
  assert_true(
    restored
    is [
      {
        kind: BuildCStub,
        target: Some(Other("FutureTarget")),
        raw_id: "a/b@FutureTarget@BuildCStub_2:0",
        ..
      },
    ],
  )
}

///|
test "only a matching offline adapter refusal changes prebuild failure ownership" {
  let e : Evidence = {
    stdout: "",
    stderr: "Error: failed to run script a/b out.mbt (prebuild): tool exec\ncake-eval:unsupported-moonx=a/tool@1.0.0",
    tasks: "",
    truncated: false,
    log: None,
    log_bytes: None,
  }
  for stage in [@model.StageKind::Build, Test] {
    let o = { ..@records.observation(stage, 0), exit_code: Some(1), }
    let (_, other) = command(o, e, 100, unavailable_tools=["a/tool@2.0.0"])
    assert_false(other.outcome == EnvironmentError)
    let (s, a) = command(o, e, 100, unavailable_tools=["a/tool@1.0.0"])
    assert_true(a.outcome == EnvironmentError)
    assert_true(
      s.steps
      is [
        {
          name: Prebuild,
          status: Failed,
          reason: Some({ code: UnsupportedTool, .. }),
          ..
        },
      ],
    )
  }
}

///|
test "target disk stop after a failed command requires a matching final sample" {
  let e : Evidence = {
    stdout: "",
    stderr: "",
    truncated: false,
    log: None,
    log_bytes: None,
    tasks: "n2::work:841: build failed buildid=BuildId(1) location=org/pkg@Source@LinkCore:0",
  }
  let o = {
    ..@records.observation(Test, 0),
    exit_code: Some(255),
    disk_bytes: Some(100L),
  }
  let t : @records.RawTarget = {
    id: 0,
    name: "org/pkg",
    path: "org/pkg",
    scope: "module",
    synthetic: false,
    version: None,
    members: [],
    disk_peak_bytes: Some(100L),
    limits: { timeout_ms: 100, disk_bytes: 100L, },
    observations: [o],
    termination: Some({
      code: TargetDiskLimit,
      stage: None,
      limit: Some(100L),
      observed: Some(100L),
      detail: "target_disk_limit",
    }),
  }
  let s = analyze(t, [e]).stages[2]
  assert_true(s.reason is Some({ code: TargetDiskLimit, .. }))
  assert_true(s.steps is [{ name: Compile, reason: None, .. }])
  let missing = { ..o, disk_bytes: None, }
  let interrupted = analyze({ ..t, observations: [missing], }, [e])
  assert_true(
    interrupted.stages[2].reason is Some({ code: TargetDiskLimit, .. }),
  )
  for obs in [{ ..o, disk_bytes: Some(99L), }, { ..o, exit_code: Some(0), }] {
    let s = analyze({ ..t, observations: [obs], }, [e]).stages[2]
    assert_false(s.reason is Some({ code: TargetDiskLimit, .. }))
  }
}
