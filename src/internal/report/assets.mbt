///|
/// A version is immutable once installed. Never silently change the renderer
/// used by an earlier report when adding a new one to the same site.
async fn install_assets(root : String) -> Bool {
  let parent = root + "/assets"
  @fs.mkdir(parent, allow_existing=true)
  guard @fs.kind(parent, follow_symlink=false) == Directory else {
    fail("Invalid assets directory")
  }
  let dest = parent + "/v1"
  let files = [
    ("common.css", styles),
    ("common.js", common_script),
    ("report.css", report_styles),
    ("report.js", report_script),
    ("index.css", home_styles),
    ("index.js", home_script),
  ]
  if @fs.exists(dest) {
    guard @fs.kind(dest, follow_symlink=false) == Directory else {
      fail("Invalid asset version")
    }
    for (name, content) in files {
      let path = dest + "/" + name
      guard @fs.kind(path, follow_symlink=false) == Regular &&
        @fs.read_text(path) == content else {
        fail("Conflicting site asset: " + path)
      }
    }
    return false
  }
  let temp = root + "/.assets-\{@env.now()}"
  @fs.mkdir(temp)
  defer @fs.remove(temp, recursive=true, allow_missing=true)
  for (name, content) in files {
    @fs.write_text(temp + "/" + name, content)
  }
  @fs.rename(temp, dest, replace=false)
  true
}
