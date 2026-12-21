///|
/// The backend owns the executable prefix and environment. Keep the logical
/// command separate so build/test evidence does not depend on the wrapper.
pub struct Command {
  priv prefix : Array[String]
  priv args : Array[String]
  priv cwd : String
  priv env : Map[String, String]
}

///|
/// Only for trusted local tools and bundled fixtures.
pub fn host(
  args : Array[String],
  cwd~ : String = ".",
  env~ : Map[String, String] = {},
) -> Command {
  { prefix: [], args, cwd, env, }
}

///|
pub fn Command::argv(self : Command) -> Array[String] {
  [..self.prefix, ..self.args]
}

///|
pub fn Command::logical(self : Command) -> Array[String] {
  self.args.copy()
}

///|
pub fn Command::context(self : Command) -> String {
  if self.prefix.is_empty() {
    ""
  } else {
    "[sandbox]\n" + self.prefix.join(" ") + "\n"
  }
}

///|
pub async fn Command::run(
  self : Command,
  ms : Int32,
  limit~ : Int32 = @policy.MAX_STREAM_BYTES,
) -> Capture {
  timed(self.argv(), self.cwd, ms, env=self.env, limit~)
}
