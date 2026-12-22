///|
let categories : Array[String] = [
  "passed", "failed", "resources", "unsupported_backend", "environment_error", "no_tests",
  "skipped", "unknown",
]

///|
fn validate(m : Metadata) -> Unit raise {
  let mut sum = 0L
  for key, n in m.counts {
    guard categories.contains(key) && n >= 0 else {
      fail("Invalid report count: " + m.id)
    }
    sum += n.to_int64()
  }
  guard sum == m.total.to_int64() &&
    m.detail_chunks >= 0 &&
    m.detail_chunks <= m.issues &&
    (m.detail_chunks == 0) == (m.issues == 0) &&
    m.issues >= 0 &&
    m.issues <= m.total &&
    m.real_passed >= 0 &&
    m.real_passed <= m.real &&
    m.real_passed <= m.counts.get("passed").unwrap_or(0) &&
    m.synthetic >= 0 &&
    m.real <= m.total - m.synthetic &&
    m.logs.files >= 0 &&
    m.logs.bytes >= 0 &&
    m.logs.omitted >= 0 else {
    fail("Inconsistent metadata: " + m.id)
  }
}

///|
/// Stage both files before changing either one. Keep backups outside
/// the scratch directory so a failed restore never deletes original data.
async fn save_index(root : String, page : String, data : String) -> Unit {
  let files = ["reports.json", "index.html"]
  let stage = root + "/.index-\{@env.now()}"
  @fs.mkdir(stage)
  defer @fs.remove(stage, recursive=true)
  @fs.write_text(stage + "/index.html", page)
  @fs.write_text(stage + "/reports.json", data)
  let saved = []
  let written = []
  try {
    for file in files {
      let dest = root + "/" + file
      if @fs.exists(dest) {
        guard @fs.kind(dest, follow_symlink=false) == Regular else {
          fail("Invalid index destination")
        }
        let old = @fs.read_text(dest)
        guard (
            file == "index.html" &&
            old.contains("<title>CakeEval Reports</title>")
          ) ||
          (
            file == "reports.json" &&
            @json.parse(old)
            is { "generator": "CakeEval", "format": 3, "reports": Array(_), .. }
          ) else {
          fail("Refusing to replace unrelated file: " + file)
        }
        @fs.rename(dest, stage + "-" + file, replace=false)
        saved.push(file)
      }
      @fs.rename(stage + "/" + file, dest, replace=false)
      written.push(file)
    }
  } catch {
    e => {
      for file in written {
        @fs.remove(root + "/" + file)
      }
      for file in saved {
        @fs.rename(stage + "-" + file, root + "/" + file, replace=false)
      }
      fail(e.to_string())
    }
  }
  for file in saved {
    @fs.remove(stage + "-" + file)
  }
}

///|
async fn rebuild(root : String) -> Unit {
  let items = []
  let reports = root + "/reports"
  for id in @fs.readdir(reports) {
    let meta = read_metadata(reports + "/" + id, id)
    validate(meta)
    items.push(meta)
  }
  // IDs start with a fixed-width UTC timestamp including milliseconds.
  items.sort_by((a, b) => b.id.lexical_compare(a.id))
  let index : Json = {
    "generator": "CakeEval",
    "format": SITE_FORMAT,
    "reports": items,
  }
  let data = index.stringify() + "\n"
  let page = home_template
  let check = redactor(root)
  if check.rejects(data) || check.rejects(page) {
    fail("Unsafe site metadata")
  }
  let installed = install_assets(root)
  save_index(root, page, data) catch {
    e => {
      if installed {
        @fs.remove(root + "/assets/v1", recursive=true)
      }
      fail(e.to_string())
    }
  }
}

///|
pub async fn site_index(out~ : String) -> Unit {
  rebuild(site_root(out))
}
