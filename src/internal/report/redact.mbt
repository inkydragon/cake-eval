///|
/// Only use trusted paths from the exporting host. An imported report can
/// mention a different user's home, in which case omit the affected field.
priv struct Redactor {
  paths : Array[(String, String)]
}

///|
async fn redactor(input : String) -> Redactor {
  let paths = [(input, "$WORKSPACE"), (@fs.realpath("."), "$WORKSPACE")]
  if @env.get_env_var("HOME") is Some(home) {
    paths.push((home + "/.moon", "$MOON_HOME"))
    paths.push((home, "$HOME"))
  }
  if @env.get_env_var("MOON_HOME") is Some(moon) {
    paths.push((moon, "$MOON_HOME"))
  }
  if @env.get_env_var("TMPDIR") is Some(tmp) {
    paths.push((tmp, "$TMPDIR"))
  }
  paths.push(("/tmp/", "$TMPDIR/"))
  paths.sort_by((a, b) => b.0.length().compare(a.0.length()))
  { paths: paths.filter(x => x.0.length() > 1 && x.0.has_prefix("/")), }
}

///|
/// Conservative rejection, not a guarantee against arbitrary test output.
/// Reject entire logs rather than attempting to parse multiline secrets.
fn sensitive(text : String) -> Bool {
  let lower = text.to_lower()
  let compact = lower
    .replace_all(old=" ", new="")
    .replace_all(old="\t", new="")
    .replace_all(old="\"", new="")
    .replace_all(old="'", new="")
  if [
      "--password", "--token", "secret_access_key=", "private_key=", "authorization:",
      "authorization=", "bearer", "privatekey-----", "password=", "password:", "passwd=",
      "secret=", "secret:", "token=", "token:", "api_key=", "api_key:", "apikey=",
      "apikey:", "api-key:", "api-key=", "access_key_id=", "set-cookie:", "cookie:",
      "ghp_", "github_pat_", "glpat-", "xoxb-", "sk-proj-", "--setenv", "--ro-bind",
      "/usr/bin/bwrap", "/home/", "/users/", "/root/", "/mnt/", "/var/tmp/", "/tmp/",
      "file://",
    ].any(s => compact.contains(s)) {
    return true
  }
  for part in lower.split("://").drop(1) {
    let host = part.split("/").next().unwrap_or("")
    if host.contains("@") {
      return true
    }
  }
  false
}

///|
fn Redactor::rejects(self : Redactor, text : String) -> Bool {
  self.paths.any(pair => text.contains(pair.0)) || sensitive(text)
}

///|
fn Redactor::clean(self : Redactor, text : String) -> String? {
  if text.contains("\u0000") {
    return None
  }
  let mut scrubbed = text
  for (prefix, label) in self.paths {
    scrubbed = scrubbed.replace_all(old=prefix, new=label)
  }
  if self.rejects(scrubbed) {
    None
  } else {
    Some(scrubbed)
  }
}

///|
fn Redactor::field(self : Redactor, text : String) -> String {
  self.clean(text).unwrap_or("[已省略]")
}

///|
fn Redactor::log(self : Redactor, bytes : Bytes) -> String? {
  let raw = @utf8.decode(bytes) catch { _ => return None }
  let body = match raw.split_once("[stdout]\n") {
    Some((_, body)) => "[stdout]\n" + body.to_owned()
    None => raw
  }
  guard self.diagnostics(body) is Some(clean) else { return None }
  if !clean.contains("n2::work:") {
    return Some(clean)
  }
  let lines = []
  for line in clean.split("\n") {
    if published_task_line(line) is Some(text) {
      lines.push(text)
    }
  }
  Some(lines.join("\n"))
}

///|
/// Match only Moon's known n2 task records after redaction. Preserve unrelated
/// INFO, partial lines and new event types so diagnostics aren't silently lost.
fn published_task_line(line : StringView) -> String? {
  let event = lexmatch line with longest {
    (
      re"^([0-9]+-[0-9]+-[0-9]+T[0-9:.]+Z +)?INFO (work\.run:work\.run_with_logger: )?n2::work:[0-9]+: ",
      after=rest,
    ) => rest
    _ => return Some(line.to_owned())
  }
  guard event.split_once(" buildid=BuildId(") is Some((action, fields)) else {
    return Some(line.to_owned())
  }
  // Cache hits carry a BuildId but no location.
  if action == "build up to date, skipping" {
    return lexmatch fields with longest {
      (re"^[0-9]+\)( |$)", after=_) => None
      _ => Some(line.to_owned())
    }
  }
  let location = lexmatch fields with longest {
    (re"^[0-9]+\) location=", after=rest) =>
      rest.split(" ").next().unwrap_or("")
    _ => return Some(line.to_owned())
  }
  guard !location.is_empty() else { return Some(line.to_owned()) }
  match action {
    "build failed" => Some("[build failed] \{location}")
    "executing build" | "build succeeded" => None
    _ => Some(line.to_owned())
  }
}

///|
fn Redactor::diagnostics(self : Redactor, body : String) -> String? {
  // Compiler JSON can contain entire source lines (including literals)
  // in context. Keep the diagnostic and location, never that source excerpt.
  if !body.contains("\"$message_type\"") {
    return self.clean(body)
  }
  let lines = []
  for line in body.split("\n") {
    let text = line.to_owned()
    if text.has_prefix("{") && text.contains("\"$message_type\"") {
      let diagnostic = @json.parse(text) catch { _ => return None }
      if diagnostic
        is {
          "$message_type": "diagnostic",
          "level": String(level),
          "message": String(message),
          "path": String(path),
          "loc": String(loc),
          ..
        } {
        lines.push("\{level} \{path}:\{loc} \{message}")
        continue
      }
    }
    lines.push(text)
  }
  self.clean(lines.join("\n"))
}

///|
/// Strip commands and log references before rendering. The export step
/// restores only links for files that actually passed its policy.
fn Redactor::target(self : Redactor, p : Package) -> Package {
  {
    ..p,
    name: self.field(p.name),
    version: p.version.map(v => self.field(v)),
    path: self.field(p.path),
    outcome: self.field(p.outcome),
    scope: p.scope.map(s => self.field(s)),
    stages: p.stages.map(s => self.clean_stage(s)),
  }
}

///|
fn Redactor::clean_stage(self : Redactor, s : Stage) -> Stage {
  {
    ..s,
    steps: s.steps.map(items => items.map(child => self.clean_stage(child))),
    name: self.field(s.name),
    status: self.field(s.status),
    reason: s.reason.map(r => {
      code: self.field(r.code),
      subject: r.subject.map(v => self.field(v)),
    }),
    command: [],
    diagnosis: self.field(s.diagnosis),
    log: None,
  }
}

///|
fn Redactor::header(self : Redactor, run : Run) -> Run {
  {
    ..run,
    packages: [],
    source: self.field(run.source),
    backend: self.field(run.backend),
    termination: run.termination.map(s => self.field(s)),
    cake_eval_version: run.cake_eval_version.map(v => self.field(v)),
    toolchain: run.toolchain
    .split("\n")
    .map(line => {
      let info = line
        .split_once(")")
        .map(pair => pair.0.to_owned() + ")")
        .unwrap_or(line.to_owned())
      self.field(info)
    })
    .collect()
    .join("\n"),
  }
}
