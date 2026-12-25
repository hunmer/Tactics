# 工作台入口

从 `game-archive/` 执行 `npm ci` 安装锁定依赖，`npm run dev` 同时启动 API 与 Vite。生产构建用 `npm run build` 先检查类型再打包，`npm start` 由 Node 提供 API 和 `dist/`。版本与脚本见 [package.json](../package.json)。

- [main.tsx](../src/main.tsx) 挂载 `StudioRouterProvider` 和 [App](../src/App.tsx)。路由编解码见 [routes.mjs](../src/router/routes.mjs)。
- [server/index.mjs](../server/index.mjs) 解析路径，调用 [createApp](../server/app.mjs)，绑定本机端口并接入项目变更通知。启动时重建 live 视图，监听内置内容的原件变化。
- [cli/index.mjs](../cli/index.mjs) 是命令行入口。使用 `npm run cli -- --help` 查命令。插件接入和本地工作区操作见 [README](../README.md)。
