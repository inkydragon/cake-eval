# Migrate bikallem/blit from `moon.mod.json` to `moon.mod`

`bikallem/blit@0.2.2` still ships `moon.mod.json`, which Moon 0.1.20261207 no longer supports. This blocked dependency resolution for 5 downstream modules, including [`oboard/mio@0.5.4`](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-542).

Please run `moon fmt` to migrate the manifest to `moon.mod` and publish an updated release.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes report](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-921)
