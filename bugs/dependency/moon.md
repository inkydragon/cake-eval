# HTTP registry lookup reports a missing version as a missing or inaccessible module

With `MOON_REGISTRY_API=1`, `moon tree` reports that `moonbitlang/x` may be missing or inaccessible. The module is public. The lookup that returns HTTP 404 is for [version 0.4.39](https://mooncakes.io/api/v0/manifest/moonbitlang/x@0.4.39), required by `moonbitlang/parser@0.2.5`.

### Reproduction

Run in an empty directory with a populated local registry index. Tested with Moon 0.1.20261207 (454d7df) on Linux x86_64.

```sh
echo 'name = "test/probe"' > moon.mod
echo 'import { "moonbitlang/parser@0.2.5" }' >> moon.mod
touch moon.pkg
unset MOON_REGISTRY_API
moon tree --json
MOON_REGISTRY_API=1 MOON_REGISTRY_CACHE="$PWD/reg" moon tree --json
```

Both commands fail as expected under [moon#2360](https://github.com/moonbitlang/moon/pull/2360). The local index identifies the missing version.

```text
Failed to resolve registry dependency `moonbitlang/x` for module `moonbitlang/parser`: version `0.4.39` was not found in the registry
```

The HTTP diagnostic includes the version in the dependency path but drops it from the cause.

```text
Failed to read registry dependency `moonbitlang/x@0.4.39` for module `moonbitlang/parser`: Module `moonbitlang/x` not found or access denied
```

Could the HTTP diagnostic preserve the exact release and status code? For example, `Registry returned HTTP 404 for moonbitlang/x@0.4.39` would identify the failed lookup without assuming whether the module is private or the version is missing.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes report](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-280)
