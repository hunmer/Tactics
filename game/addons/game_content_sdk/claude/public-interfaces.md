# SDK 调用顺序

[distribution/content_sdk.gd](../distribution/content_sdk.gd) 是通用分发入口。把节点加入场景树后调用下列方法。

1. `configure(options)` 设置服务、游戏、项目、公钥和缓存根。检查结果的 `ok`，失败时保留错误供界面展示。
2. `await sync(version)` 获取清单与启动资源。省略版本时使用推荐版。同步期间旧版资源仍可用，登记完成后再切换激活版本。
3. `texture(path)`、`audio(path)`、`json(path)` 和 `blob_bytes(path)` 按逻辑路径读取本地资源。进入按需区域前调用 `await ensure_group(group)`。通过 `has_group` 与 `active_version` 查询状态。
4. `cancel()` 取消任务，`rollback()` 回到上一安装，`prune_cache()` 清理缓存。存档兼容性由使用方判断。

进度、失败与可用更新分别由 `download_progress`、`download_failed`、`update_available` 通知。可执行示例见 [main.gd](../../../../examples/content_sdk_demo/main.gd)。

## 工作室适配

[providers/local_source.gd](../providers/local_source.gd) 负责本机版本与 live 的原位读取。[studio_local_sync.gd](../../../scripts/studio/studio_local_sync.gd) 注入战役入口与素材校验。[development/manifest_watcher.gd](../development/manifest_watcher.gd) 监听清单变化，战场是否重开由游戏层决定。
