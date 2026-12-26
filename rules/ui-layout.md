# 固定 UI 布局

固定控件在[布局场景](../game/ui/layouts/README.md)或入口场景里排版，直接打开 Godot 2D 视图即可调整。脚本绑定数据和信号，禁止通过工厂、循环或 `.new()` 重建固定结构。

以整备页为例，[名册容器与出征按钮](../game/ui/layouts/prep.tscn)一直存在，即使文字、血量或可用性会变化。[刷新逻辑](../game/ui/srpg/views/srpg_prep_view.gd)只替换数据决定数量的成员行，保留容器和同级控件。动态列表预览时可为空。布局适配与例外见[设计约定](../DESIGN.md)。

- `node --test tools/game_rules.test.mjs` 检查布局命名、唯一名冲突及同一函数内直接实例化后调用 `get_node("%名称")` 的字面引用。工厂、动态路径和跨函数引用由场景契约覆盖关键路径。
- `python3 tools/run_contracts.py --test ui` 检查独立实例化和注入数据前的关键节点。新增关键节点时扩充 [ui_contract.gd](../game/tests/ui_contract.gd) 的 `_check_layouts`。布局可加载仍需按改动验证交互和视觉。
