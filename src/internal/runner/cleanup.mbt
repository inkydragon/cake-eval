///|
/// Diagnostics must never replace the original error, including during
/// cancellation or when the log itself is unavailable. Keep one line per event.
pub async fn framework(log : String, message : String) -> Unit nocancel {
  let line = "\{@env.now()} FRAMEWORK " +
    message.replace_all(old="\r", new="\\r").replace_all(old="\n", new="\\n")
  @async.protect_from_cancel(() => {
    if log.is_empty() {
      println(line)
      return
    }
    try {
      if @fs.exists(log) {
        guard @fs.kind(log, follow_symlink=false) == Regular else {
          fail("Invalid run.log")
        }
        @fs.write_text(log, line + "\n", append=true, create_mode=OpenExisting)
      } else {
        @fs.write_text(log, line + "\n", create_mode=CreateNew)
      }
    } catch {
      e => println("\{line} (cannot write run.log: \{e})")
    }
  })
}

///|
/// Only after sandbox processes have exited. Archives may contain directories
/// with mode 0644. Repair directories top down, never files or symlink targets.
async fn repair_directories(root : String) -> Unit {
  let pending = [root]
  while pending.pop() is Some(dir) {
    if @fs.kind(dir, follow_symlink=false) == Directory {
      @fs.chmod(dir, 0o700)
      for name in @fs.readdir(dir, include_hidden=true) {
        pending.push(dir + "/" + name)
      }
    }
  }
}

///|
/// Only for disposable paths created by this invocation. Never use for
/// publication rollback, where a failed removal affects report integrity.
pub async fn cleanup(
  path : String,
  log : String,
  context : String,
  recursive~ : Bool = false,
) -> Unit nocancel {
  @fs.remove(path, recursive~, allow_missing=true) catch {
    e => {
      let detail = "WARN operation=cleanup \{context} path=\{path} error=\{e}"
      if !recursive {
        framework(log, detail)
        return
      }
      @async.protect_from_cancel(() => {
        try {
          repair_directories(path)
          @fs.remove(path, recursive=true, allow_missing=true)
        } catch {
          retry => {
            framework(log, "\{detail} retry=failed retry_error=\{retry}")
            return
          }
        }
        framework(log, "\{detail} retry=removed")
      })
    }
  }
}
