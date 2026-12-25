# Published parser and cmark releases reference dependency versions that return HTTP 404

Mooncakes serves the following release manifests, but the exact dependency versions listed in `metadata.deps` are unavailable. [Moon requires every declared version to exist](https://github.com/moonbitlang/moon/pull/2360), even when another dependency requests a higher version.

| Published manifest | Dependency returning HTTP 404 | Affected downstream example |
| --- | --- | --- |
| [moonbitlang/parser@0.2.5](https://mooncakes.io/api/v0/manifest/moonbitlang/parser@0.2.5) | `moonbitlang/x@0.4.39` | [oboard/moonbit-eval@0.8.26](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-280) |
| [moonbit-community/cmark@0.4.5](https://mooncakes.io/api/v0/manifest/moonbit-community/cmark@0.4.5), [0.4.6](https://mooncakes.io/api/v0/manifest/moonbit-community/cmark@0.4.6) | `moonbit-community/charclass@0.1.2` | [conglinyizhi/rootwarren@0.1.0](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-1737) |

### Reproduction

```sh
base=https://mooncakes.io/api/v0/manifest
for release in moonbitlang/x@0.4.39 moonbit-community/charclass@0.1.2; do
  for query in "${release%@*}" "$release"; do
    curl -sS -o /dev/null -w '%{http_code} %{url_effective}\n' "$base/$query"
  done
done
```

Both unversioned requests returned 200. Both exact requests returned 404 with `{"detail":"Package not found"}`. The corresponding ZIP downloads also returned 404.

In the AllCakes snapshot, 21 downstream modules failed to resolve `x@0.4.39` and 2 failed to resolve `charclass@0.1.2`. One encountered both errors.

Could you check whether these releases were ever published? If the original artifacts and metadata are recoverable, could they be restored with their original checksums? Otherwise, a registry notice on the affected releases would help downstream users identify which dependencies to upgrade.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes log](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/logs/866-0-1.log)
