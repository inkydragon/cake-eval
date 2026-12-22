# CakeEval 评测库

`run` 按输入顺序评测目标并生成离线报告，`report` 从已保存的结果重建页面。
固定演示需要先调用 `prepare` 准备缓存。

在项目根目录运行以下命令。示例使用开发中的 MoonBit API，只执行仓库内的受控样本。
每个测试结束时删除临时报告。要保留看板，请用 [CLI 本地样例](cmd/cake-eval/README.md#评测本地样本)。

```sh
moon test --target native src/README.mbt.md
```

## 真实模块的单文件限制

在 Linux 沙盒中，解包、工作区检查、编译和测试进程的单文件写入上限为实际单目标工作区预算的 60%，按字节向下取整。
默认 100 MiB 对应 60 MiB。设置 `--target-disk-mib 512` 且可用空间充足时，单文件最多写入 322,122,547 字节。
工作区总量限制仍独立生效。此限制不适用于直接在宿主机执行的内置样例。

## 执行阶段与失败原因

`stages` 固定为安装、编译、测试。按枚举读取 `name`、`status` 和 `reason.code`。
只有观测到的操作才进入 `steps`，无法细分的失败保留在父阶段。编译和测试都可能触发预构建，
用 `steps[].actions` 查看任务。预构建的计时只覆盖已计时的生成器，包含在父命令时间内。

`record` 保存命令、耗时、诊断和资源观测。日志只记录在拥有它的层级。
详见[数据契约](model/README.mbt.md)和[判定规则](internal/analysis/README.mbt.md)。

## 选择工具链

示例在 [moon.pkg](moon.pkg) 中用 `"inkydragon/cake-eval" @eval` 导入根包，无需导入内部包。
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

## 评测单个 Package 并调整预算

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

## 按名单评测并重建报告

`ListFile` 对应 `--list`。[名单](../fixtures/demo.json) 中的路径相对名单文件解析。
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

## 包内假设索引

| 包 | 约束与依据 |
| --- | --- |
| [policy](internal/policy/README.mbt.md) | 跨包默认值与预算优先级 |
| [budget](internal/budget/README.mbt.md) | 墙钟时限、采样与中止 |
| [fixtures](internal/fixtures/README.mbt.md) | 受控场景和信任边界 |
| [prepare](internal/prepare/README.mbt.md) | 真实模块解析、校验与工作区准备 |
| [downloads](internal/downloads/README.mbt.md) | 下载统计口径与评测名单过滤 |
| [plan](internal/plan/README.mbt.md) | 目标选择、版本和依赖范围 |
| [environment](internal/environment/README.mbt.md) | 工具链、主机及可选探测 |
| [runner](internal/runner/README.mbt.md) | 隔离、网络和工作区权限 |
| [collect](internal/collect/README.mbt.md) | 输出保留、事件及截断 |
| [store](internal/store/README.mbt.md) | 封存、路径和重放 |
| [model](model/README.mbt.md) | 公开输入、结果类型和阶段关系 |
| [records](internal/records/raw.mbt) | 内部观测记录与文件编解码 |
| [analysis](internal/analysis/README.mbt.md) | 任务归因与证据可信度 |
| [report](internal/report/README.mbt.md) | 统计、日志和发布边界 |
