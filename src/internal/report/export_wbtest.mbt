///|
async fn sample(root : String) -> String {
  let src = root + "/input"
  @fs.mkdir(src + "/logs", recursive=true)
  @fs.write_text(
    src + "/results.json",
    (
      #|{
      #|  "source": "community",
      #|  "toolchain": "moon",
      #|  "backend": "wasm-gc",
      #|  "started_ms": "7",
      #|  "packages": [
      #|    {
      #|      "synthetic": false,
      #|      "name": "hidden-ok",
      #|      "path": "ok",
      #|      "outcome": "passed",
      #|      "stages": [
      #|        {
      #|          "name": "install",
      #|          "status": "not_run",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        },
      #|        {
      #|          "name": "build",
      #|          "status": "not_run",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        },
      #|        {
      #|          "name": "test",
      #|          "status": "not_run",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        }
      #|      ]
      #|    },
      #|    {
      #|      "synthetic": false,
      #|      "name": "module",
      #|      "path": "m",
      #|      "outcome": "execution_error",
      #|      "stages": [
      #|        {
      #|          "name": "install",
      #|          "status": "not_run",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        },
      #|        {
      #|          "name": "build",
      #|          "status": "passed",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "log": "logs/build.log",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        },
      #|        {
      #|          "name": "test",
      #|          "status": "failed",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "<error>",
      #|            "log": "logs/test.log",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        }
      #|      ]
      #|    }
      #|  ],
      #|  "format": 2
      #|}
    ),
  )
  @fs.write_text(src + "/logs/build.log", "build")
  @fs.write_text(src + "/logs/test.log", "test")
  src
}

///|
async test "export with site symlink, filtering, collision and replacement" {
  let root = @fs.tmpdir(prefix="export")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  @fs.mkdir(root + "/real")
  let out = root + "/site"
  @fs.symlink(target=root + "/real", out)
  let id = export_report(src, out~, name="demo")
  let dir = out + "/reports/" + id
  let meta = read_metadata(dir, id)
  assert_eq(meta.total, 2)
  assert_eq(meta.issues, 1)
  assert_eq(meta.logs.files, 1)
  assert_eq(meta.logs.bytes, 4.0)
  let html = @fs.read_text(dir + "/index.html")
  assert_true(html.contains("demo · 评测报告"))
  assert_true(html.contains("&lt;error&gt;") && html.contains("logs/1-2.log"))
  assert_false(html.contains("hidden-ok"))
  assert_true(
    (Some(export_report(src, out~, name="demo")) catch { _ => None }) is None,
  )
  for (logs, n) in [("none", 0), ("all", 2)] {
    ignore(export_report(src, out~, name="demo", logs~, overwrite=true))
    assert_eq(@fs.readdir(dir + "/logs").length(), n)
  }
  @fs.remove(src + "/logs/test.log")
  @fs.symlink(target=src + "/results.json", src + "/logs/test.log")
  assert_true(
    (Some(export_report(src, out~, name="demo", overwrite=true)) catch {
      _ => None
    })
    is None,
  )
  assert_eq(@fs.readdir(dir + "/logs").length(), 2)
}

///|
async test "strict byte threshold, unavailable and rejected logs" {
  let root = @fs.tmpdir(prefix="logs")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  let out = root + "/site"
  let path = src + "/logs/test.log"
  for size in [1048575, 1048576, 1048577] {
    @fs.write_binary(path, Bytes::make(size, 65))
    let id = export_report(src, out~, name="cap", overwrite=true)
    let meta = read_metadata(out + "/reports/" + id, id)
    assert_eq(meta.logs.files, if size < 1048576 { 1 } else { 0 })
  }
  @fs.write_text(path, "api_key=private")
  let id = export_report(src, out~, name="cap", overwrite=true)
  let page = out + "/reports/" + id + "/index.html"
  assert_true(@fs.read_text(page).contains("未通过脱敏"))
  @fs.remove(path)
  ignore(export_report(src, out~, name="cap", overwrite=true))
  assert_true(@fs.read_text(page).contains("文件缺失"))
}

///|
async test "publishing never follows external destinations or writes into its input" {
  let root = @fs.tmpdir(prefix="bounds")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  let out = root + "/site"
  @fs.mkdir(out)
  @fs.symlink(target=src, out + "/reports")
  for dest in [src, src + "/nested", out] {
    assert_true(
      (Some(export_report(src, out=dest, name="test")) catch { _ => None })
      is None,
    )
  }
  assert_false(@fs.exists(src + "/nested") || @fs.exists(src + "/reports"))
  let input = src + "/results.json"
  let edited = @fs.read_text(input).replace(
    old="logs/test.log",
    new="logs/../outside.log",
  )
  @fs.write_text(input, edited)
  assert_true(
    (Some(export_report(src, out=root + "/other", name="test")) catch {
      _ => None
    })
    is None,
  )
  assert_eq(@fs.readdir(root + "/other/reports").length(), 0)
}

///|
async test "an all-successful report has statistics but no details or logs" {
  let root = @fs.tmpdir(prefix="success")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  @fs.write_text(
    src + "/results.json",
    (
      #|{
      #|  "source": "community",
      #|  "backend": "wasm-gc",
      #|  "toolchain": "moon",
      #|  "started_ms": "10",
      #|  "packages": [
      #|    {
      #|      "name": "hidden-module",
      #|      "path": "hidden-path",
      #|      "synthetic": false,
      #|      "outcome": "passed",
      #|      "stages": [
      #|        {
      #|          "name": "install",
      #|          "status": "not_run",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        },
      #|        {
      #|          "name": "build",
      #|          "status": "not_run",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        },
      #|        {
      #|          "name": "test",
      #|          "status": "not_run",
      #|          "record": {
      #|            "command": [],
      #|            "diagnosis": "",
      #|            "truncated": false
      #|          },
      #|          "steps": [],
      #|          "actions": []
      #|        }
      #|      ]
      #|    }
      #|  ],
      #|  "format": 2
      #|}
    ),
  )
  let id = export_report(src, out=root + "/site", name="passed", logs="all")
  let dir = root + "/site/reports/" + id
  let meta = read_metadata(dir, id)
  assert_eq(meta.issues, 0)
  assert_eq(meta.real_passed, 1)
  assert_eq(meta.logs.files, 0)
  let text = @fs.read_text(dir + "/index.html")
  assert_false(text.contains("hidden-module") || text.contains("hidden-path"))
  assert_true(text.contains("本次没有异常目标"))
}
