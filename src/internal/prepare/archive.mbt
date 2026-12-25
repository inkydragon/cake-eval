///|
pub fn check_success(result : @runner.Capture, action : String) -> Unit raise {
  guard !result.truncated && result.exit_code == 0 else {
    fail("\{action} · exit \{result.exit_code}\n\{result.stderr_text()}")
  }
}

///|
pub async fn download(archive : Archive, trace? : Trace) -> Bytes {
  fetch_bytes("/user/\{archive.name}/\{archive.version}.zip", trace?)
}

///|
fn transfer(path : String, report_status~ : Bool = false) -> @runner.Command {
  // Mooncakes requires the SemVer '+' to be escaped in download paths.
  // Keep the original version in locks, cache identities and moonx arguments.
  let url = @policy.DOWNLOAD_ROOT + path.replace_all(old="+", new="%2B")
  @runner.downloader(
    [
      "/usr/bin/curl",
      "-qfsSL",
      "--proto",
      "=https",
      "--proto-redir",
      "=https",
      "--retry",
      @policy.DOWNLOAD_RETRIES.to_string(),
      "--max-time",
      @policy.DOWNLOAD_ATTEMPT_SECONDS.to_string(),
      "--max-filesize",
      @policy.MAX_ARCHIVE_BYTES.to_string(),
      ..if report_status {
        ["--write-out", "%{stderr}\ncake-eval:http=%{http_code}\n"]
      } else {
        []
      },
      url,
    ],
  )
}

///|
async fn fetch_bytes(path : String, trace? : Trace) -> Bytes {
  let command = transfer(path)
  let result = if trace is Some(t) {
    t.session.run(
      command,
      @policy.DOWNLOAD_TIMEOUT_MS,
      archive_limit=@policy.MAX_ARCHIVE_BYTES,
    )
  } else {
    command.run(@policy.DOWNLOAD_TIMEOUT_MS, limit=@policy.MAX_ARCHIVE_BYTES)
  }
  if trace is Some(t) && result.expired() {
    t.expired = true
  }
  check_success(result, "Download " + path)
  result.stdout
}

///|
pub async fn verify(archive : Archive, path : String, trace? : Trace) -> Unit {
  guard @fs.kind(path, follow_symlink=false) == Regular else {
    fail("Expected file: " + path)
  }
  let command = ["/usr/bin/sha256sum", "--", path]
  let sum = if trace is Some(t) {
    t.session.run(@runner.host(command), @policy.CHECKSUM_TIMEOUT_MS)
  } else {
    @runner.host(command).run(@policy.CHECKSUM_TIMEOUT_MS)
  }
  if trace is Some(t) && sum.expired() {
    t.expired = true
  }
  guard sum.exit_code == 0 else { fail(sum.stderr_text()) }
  guard sum.stdout_text().has_prefix(archive.checksum + " ") else {
    fail("SHA-256 mismatch: " + path)
  }
}
