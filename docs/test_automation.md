# 契约运行器与批量模拟

日常选测见[测试选择](../claude/testing-and-quality.md)。早期性能实验与 gdtest 试点见[历史台账](test_automation_results.md)。命令从仓库根运行。

## 运行方式

从仓库根调用 [运行器](../tools/run_contracts.py)。[契约清单](../game/tests/contract_manifest.json) 决定可选择的测试，Godot 从 `game/` 解析 `res://`。

| 目的 | 命令 |
| --- | --- |
| 查找契约 | `python3 tools/run_contracts.py --list campaign` |
| 运行单项 | `python3 tools/run_contracts.py --test campaign` |
| 按组预览 | `python3 tools/run_contracts.py --group campaign --dry-run` |
| 查看改动影响 | `python3 tools/run_contracts.py --changed --dry-run` |
| 独立脚本 | `godot --headless --path game --script res://tests/campaign_contract.gd` |

### 全参数

```
python3 tools/run_contracts.py [--test NAME ...] [--group GROUP|TAG ...] [--changed [FILE ...]]
                                [--all] [--list [子串]] [--dry-run]
                                [--jobs N(1-4)] [--timeout 秒] [--out 目录]
                                [--fast-fps N] [--disable-render-loop] [--run-env-skip]
                                [--junit] [--no-warmup] [--verbose]
                                [--backend native|gdtest] [--gdtest 路径]
                                [--godot 路径] [--repo 目录]
```

- 选择类：`--test`（契约名，`--list` 查询）、`--group`（组名或标签）、`--changed`
  （文件路径列表；**无参数时自动取 `git diff HEAD` + 未跟踪文件**）、`--all`。
  至少给一个。多项选择取并集，按清单顺序去重。
- `--list [子串]`：列 manifest 全部契约（名称/组/known_status/parallel_safe），不执行。
- `--timeout`：单契约秒数，默认 `CONTRACT_TIMEOUT` 环境变量或 900。
- `--out`：日志与汇总目录（默认 `/tmp/contract_run_<时间戳>`），每契约一份 `<name>.log`。
- `--fast-fps N` / `--disable-render-loop`：**只作用于 manifest `fast_flag_safe=true`
  的白名单契约**（其余契约忽略并注明），见下文 fast flag 白名单。
- `--run-env-skip`：实际执行 manifest 标记 environment-skip 的项（默认不执行直接标记）。
- `--backend gdtest`：带 `gdtest` 映射的契约改走 gdtest 持久 worker；无映射自动回落
  native 并在 reason 注明；`--gdtest` 指定可执行（默认 `GDTEST` 环境变量或 PATH）。
- `--no-warmup`：跳过跑前 `godot --headless --import` 预热（~9s；冷仓必跑，热仓可省）。

### 五种状态与退出码

| 状态 | 判定 |
| --- | --- |
| `pass` | 进程退出码 0（对 environment-skip 项：`--run-env-skip` 下跑过也记 pass 并提示更新 manifest） |
| `fail` | 进程退出码非 0（含已知红项——保持 fail 可见，不静默） |
| `timeout` | 超过 `--timeout`，进程组被 SIGKILL 整组杀掉，exit_code 记 124 |
| `environment-skip` | manifest `known_status=environment-skip` 且未加 `--run-env-skip`（不执行，exit_code 记 -1）；或 `--run-env-skip` 下跑挂/超时 |
| `executor-error` | runner 自身无法启动/执行命令（如 godot 路径不存在、OSError） |

退出码：**0** = 全部 pass 或仅 environment-skip；**1** = 存在 fail / timeout /
executor-error；**2** = 用法错误（无选择、jobs 越界、未知名/组、backend=gdtest 但
找不到 gdtest 可执行）。

### 并发规则

- `--jobs 1-4`，默认 1。执行分两阶段：阶段一并发跑 `parallel_safe=true` 的契约，
  阶段二**串行**跑 `parallel_safe=false` 的契约（首行打印串行阶段提示）。
- 是否可并发以清单登记为准。共享用户目录或依赖帧时序的用例需单独评估。

### 只跑受影响测试（--changed 影响分析）

- `--changed` 无参数时自动取 `git diff HEAD --name-only` + `git ls-files --others`
  （即工作树全部变更）。
- 影响分析：runner 构建全仓 `res://`/`uid://` 引用图（含 macOS `/var`→`/private/var`
  symlink 归一），对每个契约求"它能到达的文件集合"（依赖闭包）；改动文件落在闭包内
  → 该契约受影响。
- 保守回退：改动落在源码根（scripts/、tests/、ui/、scenes/、config/、data/、addons/、
  tools/、main.gd、project.godot）但映射不到任何契约 → **全选**并打印理由（宁可多跑）；
  改动在源码根之外（docs/、.codegraph/ 等）→ 不选任何契约并说明。
- 习惯用法：改完代码 `python3 tools/run_contracts.py --changed --no-warmup`，预览先加
  `--dry-run`。

### fast flag 白名单

- 只有 `fast_flag_safe=true` 的契约会应用 `--fast-fps` 和 `--disable-render-loop`。涉及渲染和计时时保留默认运行方式。

### 报告字段解读

- `summary.tsv`（旧 4 列，baseline 兼容）：`name / exit_code / seconds / status`
  （未执行的 skip 记 -1，timeout 记 124）。
- `summary.json`：每契约含 `command`（实际 argv）、`reason`（skip/回落/加速说明）、
  `log`（日志文件路径）、`status`、`exit_code`、`seconds`；头部 meta 含 godot 路径、
  backend、超时、并发等运行参数。
- `junit.xml`（`--junit`）：testsuites/testcase 结构，failure/skipped 按状态映射，
  供 CI 消费。
- 终端行格式：`[status] name (exit=N, Ns)`。

## 运行后端

`native` 默认按契约启动独立 Godot 进程。只有显式声明 `gdtest` 映射的契约才会使用对应后端。当前清单没有此类映射。核验时先用 `--list` 确认登记，再查看本次退出码和报告。

## 批量模拟

从仓库根执行下列命令。下表路径相对 `game/`。

```sh
godot --headless --path game --script res://tools/run_simulations.gd -- --batch res://tests/fixtures/simulations/battle_determinism_fixed.json
```

| 文件 | 职责 |
| --- | --- |
| `tools/simulation_batch.gd` | 批量模拟核心（RefCounted）：batch JSON 解析校验、顺序执行 N 次、逐次 JSON 指标、不变量评估；不写盘不打印 |
| `tools/run_simulations.gd` | CLI 包装（SceneTree --script）：`--batch/--runs/--out/--help`；退出码 0=不变量全过 1=不变量失败 2=输入错误 4=运行/输出失败 |
| `tests/fixtures/simulations/battle_determinism_fixed.json` | fixed 批（quick_duel seed=7 × 6 次，5 条不变量） |
| `tests/fixtures/simulations/battle_smoke_sequential.json` | sequential 批（deterministic_replay seed 42..46 × 5 次） |
| `tests/simulation_contract.gd` | 契约：fixtures schema、非法拒绝、指标形态、不变量、A→B→A 同进程 RNG 隔离证据；已入 manifest |

batch schema：`{version:1, id, mode:"battle", scenario:<路径>, runs:5-20, seed:{strategy:fixed|sequential, base}, invariants:[...]}`；
不变量位：`deterministic_events` / `stop_reason_in{allowed}` / `steps_bound` / `assertions_pass` / `exit_code_zero`。
默认次数必须在 5-20（batch 文件越界即拒），大容量（如 1000）只能经 CLI `--runs` 显式指定。

### 战斗随机流隔离

每次对局按场景种子初始化随机流。同进程的批次顺序执行，避免并发使用全局随机流。`simulation` 契约通过 A→B→A 对比事件摘要。跨契约并发由 `--jobs` 控制。

单场参数、场景断言和输出文件见[战场自动化](battle_automation.md)。模拟入口与批次校验分别见 [run_simulations.gd](../game/tools/run_simulations.gd) 和 [simulation_batch.gd](../game/tools/simulation_batch.gd)。
