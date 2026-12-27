# 游戏配置

| 文件 | 读取位置 | 作用 |
| --- | --- | --- |
| [battlefield_materials.json](battlefield_materials.json) | [战场渲染器](../scripts/iso/battlefield_renderer.gd) | 战场表面材质 |
| [sunlight.json](sunlight.json) | [日照系统](../scripts/sunlight_system.gd) | 户外日光、月光和环境光 |
| [startup.cfg](startup.cfg) | [StartupConfig](../scripts/scenes/startup_config.gd) | 最近场景记录及过滤 |

户外白月光默认开启，随夜色渐亮。人物迎光侧的轮廓与衣甲高光跟随月光方向，受击时优先显示闪白。`moon_enabled` 控制开关，`moon_energy` 和 `moon_color` 同时控制场景月光和人物高光，`night_ambient_energy` 单独控制夜间背光面的亮度。

## 最近场景记录

带 `editor` 特性的进程读写 `res://config/startup.cfg`，导出后使用 `user://startup.cfg`。`[startup]` 中的 `excluded_scenes` 按完整路径过滤记录。`record_scene` 写入前重读配置，解析失败时避免覆盖。

[SceneArgs](../scripts/scenes/scene_args.gd) 监听场景切换，跳过地图预览、世界地图、剧情预览和 Game 中转。Game 实际显示战场列表时另行记录。`auto_open_last_scene` 和 `last_scene` 由 `launch_scene()` 解释，当前启动路由没有调用该方法。默认入口和显式战场参数见[启动流程](../claude/entrypoints.md)。

群系生成位于[工作台 biomes](../../game-archive/src/features/maps/biomes/)，战役内容通过工作室项目加载。
