# 战役发布与读档

先确定要看的版本。远程玩家只能看数字版，同机预览优先读 live，玩家进度跨版本共享。用[工作台配置](../game-archive/claude/dependencies-and-config.md)核对实际目录，再查[来源与安装契约](content_sdk_acceptance.md)。

## 剧情视频

将 H.264 视频、AAC 音频的 MP4 放入项目资源目录，字幕放在同目录的同名 `.srt` 文件。网页预览和 Godot 桌面试玩都引用该 MP4。旧项目仍可选 OGV。桌面版需要[解码扩展](../game/addons/ffmpeg/README.md)。

live 和数字版本按内容哈希保存独立快照。支持写时复制的同卷文件系统可共享视频数据块，其他情况会复制文件以保护旧版本。独立 Web 样章构建需要带 libtheora 和 libvorbis 的 FFmpeg，只在构建目录生成 OGV。

## 遇到不同步

| 现象 | 先查 |
| --- | --- |
| 草稿变了，live 没变 | [live 重建](../game-archive/server/live-sync.mjs)沿用推荐版的关卡列表与规则，按当前草稿重编，跳过缺失或无效关卡。新增关卡和规则快照要重新发布。保存成功仍可能重建失败。重新选档才能读新清单，开发模式可按[热重载流程](campaign_loop.md#战役热重载)重开战场 |
| 发布成功，远程玩家还在旧版 | [发布](../game-archive/server/releases.mjs)会复用相同快照。复用旧版本时推荐指针保持原值，在版本历史单独切换。HTTP 和 ZIP 共用[安装器](../game/scripts/studio/studio_installer.gd)，检查激活版本及安装登记 |
| 开场或后续章节缺失 | [打包逻辑](../game-archive/server/story.mjs)从入口沿流程连线收集可达章节。检查[章回登记](chapter_registry.md)和[舞台](map_cutscenes.md#章回舞台)。本地旧包完全缺开场可补读实时开场，已有开场却缺后续组时只接受同版本、既有内容相符的补充。导出包不读本机草稿 |
| 换版本后找不到进度 | [项目键与迁移](../game/scripts/campaign/campaign_project.gd)按服务器和项目生成 `user://campaign_saves/studio/<scope>/`。核对服务器身份、项目 ID、旧目录的 `.migrated` 备份及同目录的剧情记录。激活成功才切换存档目录 |

## 查文件

[服务端](../game-archive/server/index.mjs)默认数据库是工作台下的 `game_data/projects.json`。项目所有者可查 `GET /api/v1/projects/<项目>/storage`。Godot 选择含 `projects.json` 的目录，[本机来源](../game/scripts/studio/studio_local_sync.gd)自动选择时依次查 `STUDIO_SYNC_ROOT`、同仓库数据、系统用户数据。

[发布根](../game/scripts/studio/archive_paths.gd)在同一仓库读取 `STUDIO_RELEASES_ROOT`，默认 `~/.tactics/studio/releases/`。独立数据包读取自身 `releases/`。跨机器复制草稿后需要单独准备发布根。

| 内容 | 清单 | 按清单中逻辑路径查到的 SHA-256 定位字节 |
| --- | --- | --- |
| 数字版 | `<项目>/releases/<版本>/manifest.json` | `blobs/<哈希>` |
| 本机 live | `<项目>/live/manifest.json` | `<项目>/live/blobs/<哈希>` |

改草稿或源素材，直接改 blob 会使校验失败。旧会话按内存中的清单延迟读取，运行中清理 live 字节会导致缺图。[发布契约](../game-archive/server/releases.test.mjs)验证版本、依赖及 ZIP，[实时契约](../game-archive/server/live-sync.test.mjs)验证隔离和旧会话可读性。

## 查缺图

项目素材从 `chapter.user_assets` 查描述符和版本字节，再查[裁切与锚点](../game/scripts/assets/user_asset_visual_adapter.gd)或[单位贴图](../game/scripts/studio/studio_unit_visual.gd)。内置媒体由[解析器](../game/scripts/studio/seed_content_resolver.gd)把逻辑路径转成相对键，开发时查固定项目的 `content/`，导出时挂载可执行文件旁的 `seed_content.pck`。见[素材迁移](asset_entity_migration.md)。

独立游戏使用[通用内容 SDK](../examples/content_sdk_demo/README.md)，额外按游戏划分项目。切回已安装内容版本后，游戏自行判断存档兼容性。
