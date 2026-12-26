# 契约与模拟

[选测](../claude/testing-and-quality.md) 后从仓库根执行 `python3 tools/run_contracts.py --help` 查参数。选择条件取并集。无参数的 `--changed` 检查工作区含新文件，依据 Godot 资源引用推断，无法识别所有动态依赖。源码无法映射时回退全选。

查看输出目录的 `summary.json` 和单项日志。退出码 0 允许 environment-skip，1 表示失败、超时或执行异常，2 表示用法或清单错误。运行器也检查退出码为 0 的脚本报错。复测关注资源泄漏，多个实例争用端口时用 `--jobs 1`。共享用户目录或依赖帧时序的测试应保守登记。

## 批量模拟

```sh
godot --headless --path game --script res://tools/run_simulations.gd -- --batch res://tests/fixtures/simulations/battle_determinism_fixed.json
```

按 [固定种子](../game/tests/fixtures/simulations/battle_determinism_fixed.json) 或 [顺序种子](../game/tests/fixtures/simulations/battle_smoke_sequential.json) 编批次。大批量用 `--runs` 显式覆盖。进程内按序运行，避免共享随机流相互干扰。[simulation 契约](../game/tests/simulation_contract.gd) 检查非法输入、指标和 A→B→A 事件摘要。

[批次校验](../game/tools/simulation_batch.gd) · [单场断言与战报](battle_automation.md) · [历史实验](test_automation_results.md)
