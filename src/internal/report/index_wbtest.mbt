///|
async test "rebuild a deterministic newest-first index, including partial and empty runs" {
  let root = @fs.tmpdir(prefix="index")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  let out = root + "/site"
  site_index(out~)
  let home = out + "/reports.json"
  assert_true(
    @json.parse(@fs.read_text(home)) is { "format": 3, "reports": [], .. },
  )
  let a = export_report(src, out~, name="a")
  let b = export_report(src, out~, name="before-latest")
  @fs.write_text(
    src + "/results.json",
    (
      #|{
      #|  "source": "controlled",
      #|  "termination": "run_timeout",
      #|  "toolchain": "<x>",
      #|  "backend": "wasm-gc",
      #|  "started_ms": "10",
      #|  "packages": [],
      #|  "format": 2
      #|}
    ),
  )
  let c = export_report(src, out~, name="c")
  let page = @fs.read_text(home)
  assert_true(
    @json.parse(page)
    is {
      "reports": [
        { "complete": false, "toolchain": "<x>", "real": 0, .. },
        { "real_passed": 1, "real": 2, .. },
        _,
      ],
      ..
    },
  )
  assert_eq(@fs.read_text(out + "/index.html"), home_template)
  assert_true(
    page.find(c).unwrap() < page.find(b).unwrap() &&
    page.find(b).unwrap() < page.find(a).unwrap(),
  )
  site_index(out~)
  assert_eq(@fs.read_text(home), page)
  @fs.remove(out + "/reports/" + c, recursive=true)
  site_index(out~)
  assert_false(@fs.read_text(home).contains(c))
}

///|
async test "bad metadata rolls back export and preserves the last valid index" {
  let root = @fs.tmpdir(prefix="rollback")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  let out = root + "/site"
  let id = export_report(src, out~, name="first")
  let dir = out + "/reports/" + id
  let index = @fs.read_text(out + "/reports.json")
  let page = @fs.read_text(out + "/index.html")
  let original = @fs.read_text(dir + "/index.html")
  @fs.mkdir(out + "/reports/bad")
  @fs.write_text(out + "/reports/bad/index.html", "")
  @fs.write_text(
    out + "/reports/bad/metadata.json",
    @fs.read_text(dir + "/metadata.json"),
  )
  assert_true((Some(site_index(out~)) catch { _ => None }) is None)
  @fs.write_text(out + "/reports/bad/metadata.json", "{")
  for name in ["other", "first"] {
    assert_true(
      (Some(export_report(src, out~, name~, logs="none", overwrite=true)) catch {
        _ => None
      })
      is None,
    )
  }
  assert_eq(@fs.readdir(out + "/reports").length(), 2)
  assert_eq(@fs.read_text(out + "/reports.json"), index)
  assert_eq(@fs.read_text(out + "/index.html"), page)
  assert_eq(@fs.read_text(dir + "/index.html"), original)
  @fs.remove(out + "/reports/bad", recursive=true)
  @fs.write_text(out + "/index.html", "unrelated")
  assert_true(
    (Some(export_report(src, out~, name="other")) catch { _ => None }) is None,
  )
  assert_eq(@fs.read_text(out + "/reports.json"), index)
  assert_eq(@fs.read_text(out + "/index.html"), "unrelated")
}

///|
async test "refuse legacy websites and keep original reports and index intact" {
  let root = @fs.tmpdir(prefix="legacy")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  let out = root + "/site"
  let old = out + "/reports/old"
  @fs.mkdir(old, recursive=true)
  @fs.write_text(old + "/index.html", "old")
  @fs.write_text(out + "/index.html", "<title>CakeEval Reports</title>")
  for format in [1, 2, 4] {
    let data = "{\"format\":\{format}}"
    @fs.write_text(old + "/metadata.json", data)
    assert_true((Some(site_index(out~)) catch { _ => None }) is None)
    assert_true(
      (Some(export_report(src, out~, name="new")) catch { _ => None }) is None,
    )
    assert_eq(@fs.read_text(old + "/metadata.json"), data)
    assert_eq(@fs.readdir(out + "/reports"), ["old"])
    assert_false(@fs.exists(out + "/assets"))
    assert_eq(
      @fs.read_text(out + "/index.html"),
      "<title>CakeEval Reports</title>",
    )
  }
}

///|
async test "changed assets and unmanaged detail files prevent overwrite" {
  let root = @fs.tmpdir(prefix="immutable")
  defer @fs.remove(root, recursive=true)
  let src = sample(root)
  let out = root + "/site"
  let id = export_report(src, out~, name="first")
  let dir = out + "/reports/" + id
  let asset = out + "/assets/v1/report.js"
  let original = @fs.read_text(dir + "/metadata.json")
  let index = @fs.read_text(out + "/reports.json")
  @fs.write_text(asset, "changed")
  assert_true(
    (Some(export_report(src, out~, name="first", logs="none", overwrite=true)) catch {
      _ => None
    })
    is None,
  )
  assert_eq(@fs.read_text(dir + "/metadata.json"), original)
  assert_eq(@fs.read_text(out + "/reports.json"), index)
  assert_eq(@fs.read_text(asset), "changed")
  @fs.write_text(asset, report_script)
  let extra = dir + "/details/extra.json"
  @fs.write_text(extra, "unmanaged")
  assert_true(
    (Some(export_report(src, out~, name="first", overwrite=true)) catch {
      _ => None
    })
    is None,
  )
  assert_eq(@fs.read_text(extra), "unmanaged")
  @fs.remove(extra)
  @fs.remove(dir + "/details/000.json")
  @fs.symlink(target=src + "/results.json", dir + "/details/000.json")
  assert_true(
    (Some(export_report(src, out~, name="first", overwrite=true)) catch {
      _ => None
    })
    is None,
  )
}
