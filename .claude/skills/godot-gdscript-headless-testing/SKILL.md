---
name: godot-gdscript-headless-testing
description: Tactics 的 Godot 契约选测、编写与 CI 验收。适用于 headless 挂起、脚本报错却返回 0、运行器与清单登记问题。
---

# Godot headless 契约

在仓库根使用[运行器](../../../tools/run_contracts.py)，通过 `GODOT` 或 `--godot` 指定控制台程序。示例只检查 UI。

```sh
python3 tools/run_contracts.py --list ui
python3 tools/run_contracts.py --test ui --junit
```

运行器负责导入、超时、脚本错误与报告。查看本次 `summary.json` 的各项状态，跳过和预演不能算通过。按变更选测时先 `--changed --dry-run`，若退回全选再明确指定契约。参数见 `--help` 和[测试选择](../../../claude/testing-and-quality.md)。

## 编写

- 参考 [同步断言](../../../game/tests/isometric_3d_contract.gd) 和 [入树后异步断言](../../../game/tests/game_sfx_contract.gd)。汇总失败并显式 `quit(1)`。仅靠 `assert()` 可能中断流程且未退出。经 `call()` 分发时检查返回值，避免把中途异常当作完成。
- 等节点入树后再启动计时器。对象可能在等待期间被释放，异步等待应设上限，按需使用树持有的 `create_timer()`。释放自建节点，区分脚本错误、预期诊断和退出泄漏。
- 在[清单](../../../game/tests/contract_manifest.json)登记新增契约，用 `python3 tools/check_repo.py` 检查。改变预期值做一次反例，确认失败再还原。运行器自身回归见 [test_run_contracts.py](../../../tools/test_run_contracts.py)。

未导入资源或缺失全局类时先重跑导入。`--check-only` 无法还原 autoload 上下文。运行态与视觉问题见 [godot-debug](../../../.dsh/skills/godot-debug/SKILL.md)。
