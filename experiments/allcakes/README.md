# AllCakes 离线分析实验

[分析报告](report.md) · [历史快照](../../run/allcakes-20261222-002555-iwzI/summary.md) · [本地预览](http://127.0.0.1:8095/)

针对 2026-12-22 的 AllCakes 格式 2 快照。脚本不会运行 MoonBit 工具链或被测项目。原始快照、源码缓存、生成数据和前端依赖均未提交，只有 Git 检出无法复现历史数据。

## 复现

在 Linux / WSL2 使用 Git、curl、uv、Bubblewrap、prlimit 和系统 Python 3.10+（沙盒内的 `/usr/bin/python3`）。分析环境使用 Python 3.11+。从仓库根目录进入实验目录。

```sh
cd experiments/allcakes
uv sync --locked
uv run --locked python analyze.py all --fetch
uv run --locked python tests/validate.py
python3 -m http.server 8095 --bind 127.0.0.1 --directory ../../run/allcakes-analysis/dashboard
```

- 默认输入为 `run/allcakes-20261222-002555-iwzI` 和 `_build/modules`，可用 `--snapshot`、`--cache` 替换为相同结构的副本。缓存目录须存在。对照发布日志还会读取可选的同名站点报告。
- `--fetch` 只补齐未通过本地核验的目标 ZIP。每次下载限 32 MiB、30 秒、两次重试，最多两个并发。省略时缺失归档保留为空。首次导出还会取得固定摘要的 ECharts 5.6.0 及其授权文件。完全离线时需预置输出根下的 `echarts.tgz` 和 Python 依赖。
- 生成目录默认为 `run/allcakes-analysis/`，支持 `--out`。不要对同一个输出目录并发写入。这里只服务 `dashboard/`，含未按公开发布规则脱敏的诊断摘要，仅供本地使用。
- 可按顺序单独运行 `evidence`、`registry`、`dependencies`、`archives`、`statistics`、`export`。上游输入变化后重建后续各步。扫描器按代码与源码 SHA-256 复用成功记录，包括原扫描计时。要重新测量扫描开销请指定新目录。
- 默认输出中的 `data/modules.csv` 可直接筛选。JSON 和 SQLite 保留原值，CSV 对潜在公式文本加引号前缀。原始单位为毫秒、字节、物理行或个数，空白表示未取得。看板显示部分数值时换算为 MiB。

## 复核

`data/allcakes.sqlite` 的 `modules.id` 为统一结果的零基序号。`locks`、`edges`、`imports`、`commands` 和 `symptoms` 用该 ID 关联，`attempts` 按含版本的 `module` 关联。命令号和图的节点只在各自目标内有效。例如查看锁版本分散程度。

```sql
SELECT dependency, COUNT(DISTINCT id) AS targets,
       SUM(direct) AS observed_direct, COUNT(DISTINCT version) AS versions
FROM locks GROUP BY dependency ORDER BY targets DESC LIMIT 10;
```

`data/details.jsonl`、`graphs.jsonl`、`scans.jsonl` 按同一序号排列，分别记录命令、关系与源码细项。`data/stats.json` 含名单和相关系数，`diagnostics/` 记录覆盖和缺项。`daily.json` 仅为候选输入，未验证重复运行稳定性。

```sh
uv run --locked python -m unittest discover tests
uv run --locked python tests/validate.py
# 本地预览运行时执行。可用 CHROME 指向现有 Chromium。
uv run --locked python -m playwright install chromium
uv run --locked python tests/browser.py http://127.0.0.1:8095
```

后两项验收使用默认快照与输出路径。点击图形或框选散点查看表格，Shift 点击表头可追加排序。筛选条件、主题、图形和对照状态保存在 URL。PNG 导出所选图形，CSV 导出当前表格的全部匹配项。
