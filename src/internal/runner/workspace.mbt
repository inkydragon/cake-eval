///|
/// Only workspaces created by temporary() may be removed or populated.
pub struct Workspace {
  priv root : String
  priv cwd : String
  priv owned : Bool
}

///|
pub async fn temporary() -> Workspace {
  { root: @fs.tmpdir(prefix="cake-eval-work"), cwd: "/work/m0", owned: true, }
}

///|
pub fn prepared(root : String, app~ : Bool) -> Workspace {
  { root, cwd: if app { "/work/app" } else { "/work" }, owned: false, }
}

///|
pub async fn Workspace::close(self : Workspace) -> Unit nocancel {
  if self.owned {
    @async.protect_from_cancel(() => {
      @fs.remove(self.root, recursive=true, allow_missing=true)
    })
  }
}

///|
/// Expose just the new member to unzip, never the other archives or moon.work.
pub async fn Workspace::extract_member(
  self : Workspace,
  index : Int32,
  file : String,
) -> Command {
  guard self.owned && index >= 0 else { fail("Invalid workspace member") }
  let dest = self.root + "/m\{index}"
  @fs.mkdir(dest)
  extract(file, dest)
}

///|
pub async fn Workspace::write_manifest(self : Workspace, text : String) -> Unit {
  guard self.owned else { fail("Cannot replace prepared workspace") }
  @fs.write_text(self.root + "/moon.work", text, create_mode=CreateNew)
}
