# CakeEval 集成与回归测试

在仓库根目录运行以下命令。主模块的 `moon test --target native` 只运行包内测试和文档测试，以下检查需单独执行。

## 下游 API

[独立下游模块](consumer/)通过局部 `moon.work` 引用当前仓库，只导入 CakeEval 根包。
它通过符号链接复用库的文档测试和受控样例，检查跨模块构造输入、读取结果和离线重分析。
无需先发布。

```sh
moon -C tests/consumer test --target native .
```

## CLI、重放与报告

脚本自身使用 Native。被测 CLI 默认使用 Native，可通过 `CAKE_EVAL_CLI_TARGET` 切换为 `wasm`。
脚本使用临时目录，结束后清理，已有报告和网站保持不变。

| 工具 | 用途 |
| --- | --- |
| [cli.mbtx](cli.mbtx) | 检查 CLI 参数、九个受控场景、回环包源和报告重建。需要本机回环网络。 |
| [replay.mbtx](replay.mbtx) | 默认离线重分析已有批次，逐字节比较结果和日志。 |
| [report.mbtx](report.mbtx) | 在临时目录验证站点导出、索引和日志。可追加 Chromium 路径，通过文件打开本地报告，通过临时回环 HTTP 服务检查网站分页、详情加载、重试及首页布局。 |

```sh
export CAKE_EVAL_CLI_TARGET=native  # 或 wasm
moon build --target "$CAKE_EVAL_CLI_TARGET"
moon run --target native tests/cli.mbtx -- "$(command -v moon)"
moon run --target native tests/replay.mbtx -- run/top
moon run --target native tests/report.mbtx -- run/top
```

已有[固定演示](../src/cmd/cake-eval/README.md#固定演示)时，可在运行受控场景的同时核对演示版本、测试计数和合成场景。

```sh
moon run --target native tests/cli.mbtx -- "$(command -v moon)" --mvp run/mvp
```

`run/top` 是[下载榜示例](../src/cmd/cake-eval/README.md#下载统计)生成的完整评测目录，可替换为已有评测目录。离线比对需要保留原始证据、结果和日志。
仅当需要实跑整份真实模块锁时，给重放脚本追加 `--rerun "$(command -v moon)"`。
该检查要求默认缓存完整。缺失资源可能触发下载，检测到联网命令后验证会失败。

## 本地验证 moonx

在仓库根目录构建 Release Wasm。通过 `with-moonx.sh` 运行任意一条集成命令，
脚本会选择 `moonx` 入口并创建独立的临时缓存。缓存布局依赖工具链版本。
Linux CI 断网验证启动、受控评测与报告重建。发布后另用空缓存验证注册表分发。

```sh
moon build --target wasm --release
tests/with-moonx.sh moon run --target native tests/cli.mbtx -- "$(command -v moon)"
```

## 比较同一模块锁的两次执行

```sh
moon run --target native tests/replay.mbtx -- run/native --compare run/wasm
```

两份完整报告都要保留原始证据。先分别重分析并逐字节核对结果和日志，
再比较模块锁、目标顺序、资源配置、阶段和子步骤状态、原因及测试计数。
跨次执行允许耗时、路径和磁盘采样值变化。中断阶段可能只写入部分任务事件，
仅在两次都能核对主日志中的停止记录时跳过该阶段的子步骤比较。
