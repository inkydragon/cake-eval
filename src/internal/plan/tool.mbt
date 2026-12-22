///|
/// Literal registry invocation. The package path is relative to owner/module.
pub struct Request {
  raw : String
  module_name : String
  package_path : String
  version : String?
  filename : String
}

///|
/// Only accept complete literal coordinates. Never interpolate arbitrary
/// manifest text into a URL, path or shell command.
pub fn request(raw : String) -> Request raise {
  let parts = raw.split("@").collect()
  let path = parts[0].split("/").collect()
  guard parts.length() <= 2 &&
    path.length() >= 2 &&
    path.all(@records.valid_token) else {
    fail("Expected registry tool coordinate")
  }
  let module_name = path[0].to_owned() + "/" + path[1].to_owned()
  let suffix = if parts.length() == 2 { "@" + parts[1].to_owned() } else { "" }
  let (_, version) = module_spec(module_name + suffix)
  let mut package_path = ""
  for i = 2; i < path.length(); i = i + 1 {
    package_path += path[i].to_owned() + "/"
  }
  {
    raw,
    module_name,
    package_path,
    version,
    filename: path.last().unwrap().to_owned() + ".wasm",
  }
}

///|
/// A released Wasm digest, independent of the module ZIP digest.
#derive(Eq, @json.FromJson, @json.ToJson)
pub(all) struct Tool {
  requested : String
  version : String
  checksum : String
}

///|
pub fn Tool::validate(self : Tool) -> Unit raise {
  let r = request(self.requested)
  guard r.version is None || r.version == Some(self.version) else {
    fail("Locked tool version mismatch")
  }
  Archive::{
    name: r.module_name,
    version: self.version,
    checksum: self.checksum,
  }.validate()
}

///|
pub fn Request::asset(self : Request, version : String) -> String {
  "/prebuild/" +
  self.module_name +
  "@" +
  version +
  "/" +
  self.package_path +
  self.filename
}
