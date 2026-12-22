///|
/// Choose one source for a run. Single and ListFile only accept bundled
/// fixtures. A list resolves paths relative to its own directory.
/// Controlled adds loopback registry probes. Mvp uses the cache from prepare.
/// Modules takes a JSON list or lock file, an archive cache directory, and
/// a flag selecting whether to append the controlled suite.
pub(all) enum Input {
  Single(String)
  ListFile(String)
  Controlled
  Mvp(String)
  Modules(String, String, Bool)
}
