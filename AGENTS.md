# Tactics

从仓库根执行命令，Godot 的 `res://` 指向 `game/`。先查 [实现边界](claude/overview.md) 和 [专题索引](claude/file-map.md)。

- 用户点名 `godot_ui` 或「UI 助手」改界面时，主会话将原需求、参考图和验收目标交给 [godot_ui](.codex/agents/godot_ui.toml)。若客户端不支持自定义子代理，主会话读取该文件的 `developer_instructions` 并直接执行。
- 只测相关功能。先用 `python3 tools/run_contracts.py --test <name>`，缺入口先补用例。再用函数或 API 驱动并断言。仅真实输入、焦点、画面无法覆盖时才说明原因并交互。跳过、超时、只看日志均不算通过。
- 运行态、画面或断点先读 [godot-debug](.dsh/skills/godot-debug/SKILL.md)。图形调试走 MCP，禁止用 shell 绕过。工具按会话激活，仅用户明确指定精确工具后才可确认。headless 无需 MCP。
- 固定 UI 在场景排版，列表按数据生成。所有玩家可见 UI 按[布局与组件总览规则](rules/ui-layout.md)拆分，增删改时同步维护 [GameUIShowcase](game/scenes/test/GameUIShowcase.tscn) 的独立预览标签和契约。
- 游戏展示改动验收后按 [实录规则](rules/game-recording.md) 询问一次，用户已表态则跳过。
- `python3 tools/check_repo.py` 检查工程、架构、契约登记和说明入口。[测试选择](claude/testing-and-quality.md) · [剧情舞台](.claude/skills/story-map-stage/SKILL.md)
