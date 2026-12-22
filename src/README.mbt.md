# CakeEval

CakeEval 用指定的 MoonBit 工具链在隔离环境中编译和测试 Mooncakes 模块，帮助维护者发现下游回归。每次评测都会生成可离线查看的 HTML 报告。

[浏览在线报告 (CakeEval Reports)](https://inkydragon.github.io/cake-eval-reports/)

## 快速开始

从 Mooncakes 近七天下载榜选取前 10 名，生成第一份离线评测报告。

### 安装 CLI

完整评测需要 Linux 或 WSL2。请安装 MoonBit 工具链和 C 编译器，并将 MoonBit 的可执行文件目录（默认 `~/.moon/bin`）加入 `PATH`。
Bubblewrap 等系统依赖及检查命令见 [CLI 使用指南](https://mooncakes.io/docs/inkydragon/cake-eval/cmd/cake-eval)。

```sh
moon install inkydragon/cake-eval/cmd/cake-eval
cake-eval --version
```

也可以用 `moonx` 免安装运行 CakeEval，将 `--version` 换成下文的子命令即可。

```sh
moonx inkydragon/cake-eval/cmd/cake-eval@0.5.0 --version
```

### 评测周榜 Top 10

在可写目录中生成固定版本名单并运行评测。筛选后的名单保存在 `run/top.json`。

```sh
cake-eval downloads --top 10 --out run/top.csv --modules run/top.json &&
  cake-eval run --modules run/top.json --out run/top
```

用浏览器打开 `run/top/index.html` 查看报告。
单个模块失败后评测会继续，整批停止原因见 `run/top/run.log`。

## MoonBit API

> CakeEval 的 MoonBit API 仍在快速迭代，**1.0 发布前不保证向后兼容**。

在 MoonBit 项目中使用评测库时，用 `moon add inkydragon/cake-eval` 添加依赖。仅使用 CLI 时无需此步骤。

`run` 按输入顺序评测目标并生成离线报告，`report` 从已保存的结果重建页面。
固定演示需要先调用 `prepare` 准备缓存。

在 CakeEval 仓库根目录运行以下命令，使用受控样例验证开发中的 MoonBit API。
测试结束后会删除临时报告。要保留报告，参见 CLI 使用指南的「评测本地样本」。

```sh
moon test --target native src/README.mbt.md
```

### 执行阶段与失败原因

`stages` 固定为安装、编译、测试。按枚举读取 `name`、`status` 和 `reason.code`。
只有观测到的操作才进入 `steps`，无法细分的失败保留在父阶段。编译和测试都可能触发预构建，
用 `steps[].actions` 查看任务。预构建的计时只覆盖已计时的生成器，包含在父命令时间内。

`record` 保存命令、耗时、诊断和资源观测。日志只记录在拥有它的层级。
字段含义见[数据契约](https://mooncakes.io/docs/inkydragon/cake-eval/model)，判定规则见仓库中的 `src/internal/analysis/README.mbt.md`。

### 选择工具链

下游示例在 `tests/consumer/moon.pkg` 中用 `"inkydragon/cake-eval" @eval` 导入根包，无需导入内部包。
评测器和被测工具链可以不同，这里从 `MOON_HOME` 或默认安装目录找到被测的 `moon`。

```mbt check
///|
fn toolchain() -> String raise {
  if @env.get_env_var("MOON_HOME") is Some(home) {
    return home + "/bin/moon"
  }
  guard @env.get_env_var("HOME") is Some(home) else {
    fail("Set MOON_HOME or HOME")
  }
  home + "/.moon/bin/moon"
}
```

### 评测单个 Package 并调整预算

`Single` 对应 CLI 的 `--package`。这里把单目标预算设为 600 秒、512 MiB，
同时取消整批时限。整批磁盘和沙盒限制依然生效。
`limits` 记录实际预算，阶段的 `disk_bytes` 和 `log_bytes` 分别记录结束时工作区占用和日志大小。

```mbt check
///|
async test "evaluate one package with custom limits" {
  let out = @fs.tmpdir(prefix="cake-eval-one")
  defer @fs.remove(out, recursive=true)
  let limits = @eval.target_limits(timeout_seconds=600, disk_mib=512)
  let run = @eval.run(
    toolchain=toolchain(),
    input=Single("fixtures/ok"),
    out~,
    limits~,
    unlimited=true,
  )
  assert_true(run.termination is None)
  let policy : @eval.PolicySnapshot = run.environment.unwrap().policy.unwrap()
  assert_eq(policy.resources.target_disk_bytes, limits.disk_bytes)
  assert_eq(policy.execution.backend, run.backend)
  assert_true(policy.capture.max_stream_bytes > 0L)
  assert_eq(run.packages.length(), 1)
  let pkg = run.packages[0]
  assert_eq(pkg.outcome.key(), "passed")
  assert_true(pkg.limits == Some(limits))
  for stage in pkg.stages[1:] {
    assert_true(stage.record.disk_bytes is Some(_))
    assert_true(stage.record.log_bytes is Some(_))
  }
  assert_true(pkg.tests is Some({ passed: 1, failed: 0, .. }))
}
```

### 按名单评测并重建报告

`ListFile` 对应 `--list`。`fixtures/demo.json` 中的路径相对于名单所在目录解析。
第一项故意编译失败。评测应按顺序继续，最后一项在测试中失败。

```mbt check
///|
async test "evaluate a list and rebuild its report" {
  let out = @fs.tmpdir(prefix="cake-eval-demo")
  defer @fs.remove(out, recursive=true)
  let run = @eval.run(
    toolchain=toolchain(),
    input=ListFile("fixtures/demo.json"),
    out~,
  )
  assert_true(run.termination is None)
  assert_eq(run.packages.map(p => p.outcome.key()), [
    "compile_error", "passed", "test_failure",
  ])
  assert_true(run.packages[0].stages[2].status == NotRun)
  assert_true(run.packages[2].tests is Some({ failed: 1, .. }))
  let temp = @fs.tmpdir(prefix="cake-eval-replay")
  defer @fs.remove(temp, recursive=true)
  let replay = @eval.analyze(out, out=temp + "/analysis")
  assert_true(
    replay.packages[0].stages[1].steps
    is [
      {
        name: Compile,
        status: Failed,
        reason: Some({ code: CompilerDiagnostic, .. }),
        ..
      },
    ],
  )
  let rebuilt = out + "/rebuilt"
  @eval.report(out + "/results.json", out=rebuilt)
  let page = @fs.read_text(rebuilt + "/index.html")
  assert_true(page.contains("../logs/0-build.log"))
  assert_true(@fs.exists(out + "/logs/0-build.log"))
}
```

`report` 只读取已保存的结果。新页面仍引用原目录的阶段日志，分享时请保留相对路径。
