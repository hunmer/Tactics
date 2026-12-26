# UI 组件

先看[布局规则](../../rules/ui-layout.md)和[设计约定](../../DESIGN.md)。画廊展示可调样例，正式界面由模型提供数值。

| 需要 | 真实用法 | 实现 |
| --- | --- | --- |
| 通用按钮、输入、页签、媒体和容器 | [通用画廊](../scenes/test/UIComponentGallery.tscn) · [组件契约](../tests/ui_components_contract.gd) | [Pixel 组件](components/) · [UIFactory](../scripts/ui/ui_factory.gd) |
| 技能槽、物品格、资源条、状态、目标、光环头像、纸张装饰 | [战棋画廊](../scenes/test/gameuicomponentgallery.tscn) · [参数与预设](../scripts/scenes/game_ui_component_gallery.gd) | [SrpgUi](srpg/srpg_ui.gd) · [SrpgFrame](srpg/srpg_frame.gd) |

- 动态通用按钮走 `UIFactory.button`，全局 `Sfx` 已负责发声。单独使用 [PixelButton](components/pixel_button.gd) 时避免叠加组件音效。未配置独立总线时走 `Master`。
- [横向页签](components/pixel_tabs.gd) 使用原生 TabContainer 信号。[竖向页签](components/pixel_tabs_vertical.gd) 的真实页容器在 `tabs`。单值选择用 `PixelOptionButton`，动作菜单用 `PixelDropdown`。
- 画廊的尺寸、色调和不透明度对所有示例生效。分类预设在切换时保留，重置会清空各分类。头像状态层默认隐藏，纸面装饰通过 `set_paper_decor` 切换，关闭后恢复原边框。用 `set_border_color(Color.TRANSPARENT)` 恢复主题色。
- 内置视频示例使用 Theora `.ogv`。headless 能断言播放状态、信号与进度，听感和画面仍需单独验收。
