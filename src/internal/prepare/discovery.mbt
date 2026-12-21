///|
/// Discover simple literal command fields only. Nested shell syntax and local
/// scripts are left to the toolchain in the network-isolated workspace.
pub fn discover(lines : String) -> Array[@plan.Request] {
  let result = []
  let seen : Map[String, Bool] = Map([])
  for line in lines.split("\n") {
    let s = line.trim()
    if s.has_prefix("//") || s.has_prefix("#") {
      continue
    }
    let fields = s.split("\"moonx ").collect()
    for i, fragment in fields {
      if i == 0 {
        continue
      }
      guard fields[i - 1].trim().strip_suffix(":") is Some(key) &&
        (
          key.trim().has_suffix("command") ||
          key.trim().has_suffix("\"command\"")
        ) else {
        continue
      }
      let raw = fragment.trim().split(" ").collect()[0].split("\"").collect()[0].to_owned()
      if seen.contains(raw) {
        continue
      }
      let req = @plan.request(raw) catch { _ => continue }
      seen[raw] = true
      result.push(req)
    }
  }
  result
}
