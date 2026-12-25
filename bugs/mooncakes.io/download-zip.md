# “Download zip” returns 404 for a version containing `+`

### Reproduction

1. Open [bzy-debug/hello](https://mooncakes.io/docs/bzy-debug/hello) on Mooncakes.
2. Select version `0.1.20240510+81e045f4e` if it is not already selected.
3. Click **Download zip**.

The [link on the page](https://download.mooncakes.io/user/bzy-debug/hello/0.1.20240510+81e045f4e.zip) returns HTTP 404. The [same URL with `+` encoded as `%2B`](https://download.mooncakes.io/user/bzy-debug/hello/0.1.20240510%2B81e045f4e.zip) returns HTTP 200 and downloads the published ZIP.

### Verification

```sh
base=https://download.mooncakes.io/user/bzy-debug/hello
curl -sSL -o /dev/null -w '%{http_code}\n' "$base/0.1.20240510+81e045f4e.zip"
curl -fsSL -o hello.zip -w '%{http_code}\n' "$base/0.1.20240510%2B81e045f4e.zip"
sha256sum hello.zip
```

The 1,323-byte ZIP matches the checksum reported by `moon view --json bzy-debug/hello` for this version.

```text
404
200
8b8f5bed8489bc7b272f1ad8071ab9a5af42587e86586f6477eb07a82c43517f  hello.zip
```

### Suggested fix

Both download links in [metainfo.mbt:161](https://github.com/moonbitlang/mooncakes.io/blob/177b6c11ee40dbd61ee0419a35f853c552fa4305/src/page/docs/metainfo.mbt#L161-L162) and [metainfo.mbt:262](https://github.com/moonbitlang/mooncakes.io/blob/177b6c11ee40dbd61ee0419a35f853c552fa4305/src/page/docs/metainfo.mbt#L262-L263) interpolate `metadata.version` directly. Encode the version as a URL path segment in both links so the SemVer build separator becomes `%2B`. Keep the displayed version unchanged.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)
