# 选测

从仓库根查 `python3 tools/run_contracts.py --list 出入口`，可换成契约名、组、标签或证据关键词。按变更查用 `--changed --dry-run`，若回退到全选则核对原因并缩小范围。用 `--test <name> ...` 执行。设 `GODOT` 或传 `--godot` 指向本机控制台程序。

- `python3 tools/check_repo.py` 检查工程、层间依赖、[清单](../game/tests/contract_manifest.json) 和代理指引。登记状态只供选测，跳过不算通过。命令与实验见 [上下文审计](../docs/agent_context.md)。
- [工作台验证](../game-archive/claude/testing-and-quality.md) 覆盖内容接缝。[布局](../rules/ui-layout.md) 与 [技能](../rules/skill-item-system.md) 另有专项检查。
- 场景契约用 [存档故障夹具](../game/tests/fixtures/faulty_profile_store.gd) 验证回滚和重试。销毁场景后用 [音效夹具](../game/tests/fixtures/sfx_cleanup.gd) 检查播放实例释放，自建的会话节点自行释放。

[运行器与模拟](../docs/test_automation.md) · [战场自动化](../docs/battle_automation.md) · [图形调试](../.dsh/skills/godot-debug/SKILL.md)
