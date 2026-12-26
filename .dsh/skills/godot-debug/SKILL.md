---
name: godot-debug
description: Tactics 的 Godot 运行态、画面、断点与 MCP 调试。纯逻辑和契约先用仓库测试入口。
---

# Godot 调试

按 [AGENTS.md](../../../AGENTS.md) 选最小验证层级。先确认目标、正在运行的实例和新脚本版本。仅确诊编辑器旧缓存后清理 `.godot/editor` 并重启编辑器。保留用户实例、存档和持久设置，结束时关闭自己启动的测试实例。

## 会话授权

1. 从仓库根用 `python3 tools/godot_debug.py --list` 查精确名称。工具默认隐藏，勿逐个猜。已知配置只包含 runtime、dap、knowledge，现场以连接器 schema 为准。
2. `python3 tools/godot_debug.py --scenes` 查目标。`python3 tools/godot_debug.py --scene battle --log runtime_call_method runtime_assert_node_state` 生成预览与参数。仅按需选工具和场景。把输出的 `mcp_connector_session_tools` 参数交给同名工具预览。
3. 仅用户明确指定这些精确工具后，才对同一清单用 `action="activate"`、`expectedRevision` 取预览 revision、`ttlMinutes=30`、`confirmed=true`。已有对应授权不重复问。下一轮生效，不跨会话。工具自己的 `confirm:true` 只用于已授权的可恢复实验。

## 现场验收

- 索引用 `find_symbol`，实例用 `runtime_get_monitors` 或 `runtime_get_tree`。9080 检查编辑器与插件，9081 检查游戏实例。不要用 shell 绕过图形桥接。headless 可独立指定 `--godot`。
- `dbg_launch` 必传目标 `scene`。战斗无参启动为单挑示例，指定战场用载入的 chapter 准备 `SceneArgs.battle_args`。见 [托管](../../../rules/autoplay-hosting.md)。历史技能场景有 [验收限制](../../../rules/skill-item-system.md)。
- 核对实际节点与签名，用 `runtime_call_method` 推进。用有超时的 `runtime_await_condition` 等待，再用 `runtime_assert_*` 验证最终状态。仅验证输入链路时用 `runtime_inject_input`。
- `runtime_get_log` 必带 `levels`，后续用 `--since <latest_seq>` 生成增量参数，区分既有和新增错误。日志不能代替断言。
- 仅状态不足以判定视觉问题时截图。沿用当前任务的明确截图授权，缺少授权时说明原因并征得同意。有参考图时用 `runtime_screenshot_diff` 和阈值，否则只报告实际观察。
- 断点前核对行号。设 `dbg_set_breakpoints`，复现并确认 stopped，依次读 `dbg_stack_trace`、`dbg_scopes`、`dbg_variables`。仅暂停后用 `dbg_evaluate`，随后单步或继续。`dbg_restart` 用于重启。
