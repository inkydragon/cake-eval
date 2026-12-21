///|
/// Resolve an omitted release with the selected toolchain. The sidecar
/// authenticates the downloaded bytes only relative to this registry.
async fn Resolution::resolve_tool(
  self : Resolution,
  r : @plan.Request,
  trace : Trace,
) -> @plan.Tool {
  let version = match r.version {
    Some(v) => v
    None => self.view(r.module_name, trace).archive.version
  }
  let sidecar = trace.exec(
    transfer(r.asset(version) + ".sha256", report_status=true),
    @policy.DOWNLOAD_TIMEOUT_MS,
  )
  let checksum = sidecar.trim().split(" ").collect()[0].to_owned()
  let tool : @plan.Tool = { requested: r.raw, version, checksum, }
  tool.validate()
  tool
}

///|
async fn Resolution::materialize(
  self : Resolution,
  r : @plan.Request,
  tool : @plan.Tool,
  trace : Trace,
) -> Unit {
  let version = tool.version
  let cache = self.cache + "/" + tool.checksum + ".wasm"
  let dest = self.bin +
    "/assets/" +
    r.module_name +
    "/" +
    version +
    "/" +
    r.package_path
  let file = dest + r.filename
  let identity : Archive = {
    name: r.module_name,
    version,
    checksum: tool.checksum,
  }
  if !@fs.exists(cache) {
    let data = fetch_bytes(r.asset(version), trace~)
    let tmp = cache + ".part-\{@env.now()}"
    @fs.write_binary(tmp, data, create_mode=CreateNew)
    defer @fs.remove(tmp, allow_missing=true)
    verify(identity, tmp, trace~)
    @fs.rename(tmp, cache, replace=false)
  }
  verify(identity, cache, trace~)
  @fs.mkdir(dest, recursive=true, allow_existing=true)
  if !@fs.exists(file) {
    @fs.write_binary(file, @fs.read_binary(cache), create_mode=CreateNew)
  }
  verify(identity, file, trace~)
  trace.log.write_string(
    "\{r.raw} -> \{version} wasm sha256 \{tool.checksum}\n",
  )
}

///|
/// Forward native options and scripts verbatim. Only validated coordinates
/// can appear in the generated case arms.
async fn Resolution::install(
  self : Resolution,
  requests : Array[@plan.Request],
  locked : Array[@plan.Tool]?,
  trace : Trace,
) -> Array[@plan.Tool] {
  let pins : Map[String, @plan.Tool] = Map([])
  for t in locked.unwrap_or([]) {
    guard requests.any(r => r.raw == t.requested) else {
      fail("Unexpected locked tool: " + t.requested)
    }
    pins[t.requested] = t
  }
  if requests.is_empty() {
    return []
  }
  @fs.mkdir(self.bin + "/assets")
  let script = StringBuilder()
  script.write_string("#!/bin/bash\ncase \"$1\" in\n")
  let resolved = []
  for r in requests {
    let tool = if locked is Some(_) {
      pins.get(r.raw)
    } else {
      Some(self.resolve_tool(r, trace)) catch {
        e => {
          if trace.expired ||
            trace.exit != Some(22) ||
            !e.to_string().trim().has_suffix("cake-eval:http=404") {
            raise e
          }
          trace.log.write_string("Unavailable \{r.raw}: \{e}\n")
          None
        }
      }
    }
    script.write_string("'\{r.raw}') ")
    if tool is Some(t) {
      self.materialize(r, t, trace)
      resolved.push(t)
      let exact = r.module_name +
        (if r.package_path.is_empty() {
          ""
        } else {
          "/" + r.package_path.strip_suffix("/").unwrap().to_owned()
        }) +
        "@" +
        t.version
      script.write_string("shift; set -- '\{exact}' \"$@\" ;;\n")
    } else {
      trace.unavailable_tools.push(r.raw)
      script.write_string(
        "echo 'cake-eval:unsupported-moonx=\{r.raw}' >&2; exit 2 ;;\n",
      )
    }
  }
  script.write_string(
    (
      #|esac
      #|read -r begin _ </proc/uptime
      #|status=0
      #|/moon/bin/moonx "$@" || status=$?
      #|read -r end _ </proc/uptime
      #|echo "$(( (10#${end/./} - 10#${begin/./}) * 10 ))" >>/tmp/tool.ms
      #|exit "$status"
    ),
  )
  let stage =
    #|#!/bin/sh
    #|status=0
    #|"$@" || status=$?
    #|if [ -f /tmp/tool.ms ]; then
    #|  while read -r ms; do printf 'cake-eval:tool-ms=%s\n' "$ms" >&2; done </tmp/tool.ms
    #|fi
    #|exit "$status"
  @fs.write_text(self.bin + "/moonx", script.to_string(), permission=0o755)
  @fs.write_text(self.bin + "/stage", stage, permission=0o755)
  resolved
}
