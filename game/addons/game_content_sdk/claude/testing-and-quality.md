# 验证范围

从仓库根运行 `python3 tools/run_contracts.py --test content_sdk`。调整本地读取、安装或监听时，按范围选择 `studio_local_sync`、`studio_install`、`studio_zip`、`studio_live_watcher`。

- 发布端的通用内容协议见 [content_routes.mjs](../../../../game-archive/server/content_routes.mjs)，对应 `node --test game-archive/server/content_routes.test.mjs`。
- 跨来源一致性、离线恢复、版本隔离与热更新验证见[接入验收](../../../../docs/content_sdk_acceptance.md)。
- 独立接入用 [Tide Pool](../../../../examples/content_sdk_demo/CLAUDE.md)。检查导出的资源边界，避免带入业务数据与发布端私钥。
