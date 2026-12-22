///|
/// Local report detail headings.
fn Stage::caption(self : Stage) -> String {
  label(self.name) + " · " + label(self.status)
}

///|
fn Stage::metrics(self : Stage) -> String {
  let parts = []
  if self.exit_code is Some(code) {
    parts.push("exit \{code}")
  }
  if self.elapsed_ms is Some(ms) {
    parts.push("\{ms} ms")
  }
  if self.passed_tasks is Some(n) {
    parts.push("\{n} 项任务通过")
  }
  parts.join(" · ")
}

///|
fn Stage::cause(self : Stage) -> String? {
  self.reason.map(r => {
    "原因 · " + label(r.code) + r.subject.map(v => " · " + v).unwrap_or("")
  })
}
