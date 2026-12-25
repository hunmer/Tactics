# Godot 用户素材库

[UserAssetService](../game/scripts/assets/user_asset_service.gd) 管理本地导入、远程方块清单和按需加载。[UserAssetCatalog](../game/scripts/assets/user_asset_catalog.gd) 校验描述符并保存库，[视觉适配器](../game/scripts/assets/user_asset_visual_adapter.gd) 将描述符和图片转换为运行时资源。工作台档案素材的编辑与发布见[内容流程](archive_flow.md)。

## 本地缓存和来源

- `import_local_file()` 校验 PNG、JPG 或 WebP 字节，按内容哈希去重。原件不变，副本存入 `user://custom_assets/blobs/<哈希前两位>/<哈希>`。
- `request_manifest()` 拉取元数据。服务只接受 HTTP(S) 源。URL 依次取用户库根目录的 `asset_source.cfg`、库内 `settings.source_url` 和默认值 `http://127.0.0.1:8076/blocks.json`。这个端口与工作台 API 独立。
- 网络图片按需请求，校验通过后缓存。断网时仍可读取已缓存内容。用 `get_asset_state()` 区分 `missing`、`pending`、`ready`。移除条目默认保留 blob，历史地图可能仍引用它。

```ini
[asset_source]
source_url="http://127.0.0.1:8076/blocks.json"
remote_enabled=true
```

关闭远程访问时设 `remote_enabled=false`。

## 清单协议（blocks.json）

- 顶层 `{ "blocks": [...] }`；service 也接受裸数组或 `assets/images/items/files/entries` 键（宽容解析，
  `extract_manifest_entries`）。
- 每条 descriptor 字段（对齐 `UserAssetCatalog.validate_descriptor`）：
  `id`（`^[a-z0-9][a-z0-9_.-]{0,63}$`）、`kind`（`terrain|plant`）、`name`、`tags`、`image`（相对 URL，
  由 `resolve_url` 拼到源目录）、`sha256`（64 hex）、`bytes`、`width`、`height`、`render`。
- `render` 默认（`default_render()`）：`{mode:"full", crop:null, pivot:{x:0.5,y:1.0}, scale:1.0, footprint:{w:1,h:1}}`。
  方块图一律 **整图 full 模式**——图片本身已含等距顶面，不做四向展开、不抠白底（单图视角限制）。
- 下载图片时 service 校验 sha256（`_handle_image_body`），不符即 `asset_failed(sha256_mismatch)`，不落盘。

## 生成 / 重跑清单

```bash
node tools/build_blocks_manifest.mjs --root F:/blocks --out F:/blocks/blocks.json   # 生成或增量重跑
node tools/build_blocks_manifest.mjs --root F:/blocks --check                        # 只校验不写
node --test tools/build_blocks_manifest.test.mjs                                     # Node 契约
```

- 扫描 `*.png`，魔数 + IHDR 校验，坏图剔除并计入 `anomalies`（退出码 1）。
- 确定性排序（id 升序）、字节/PNG 尺寸/SHA256/相对 image、稳定 id（文件名 slugify）。
- **重跑幂等**：按 id 保留用户改过的 `name/tags/render/kind`（与 service `_merge_net_descriptor` 同语义），
  源侧 `image/sha256/bytes/width/height` 始终以磁盘为准；磁盘消失的文件剔除并列入 `removed`。
- 原子写：`blocks.json.tmp` → 回读校验 → 备份旧文件为 `blocks.json.bak` → rename。
- 前缀 11 类（grassland/elfland/rainforest/desert/snow/swamp/volcano/ocean/vanilla/creative/basic）只作 tags。



## 恢复与验证

清单重建前确认源目录和输出位置，示例中的 `F:/blocks` 需对应实际素材目录。恢复清单前核对 `blocks.json.bak`，用户库需同时保留描述符与 blob。服务生命周期按当前进程管理器中的实际实例处理。

从仓库根执行 `python3 tools/run_contracts.py --test user_asset_catalog user_asset_editor user_asset_runtime`。需要验证在线源时先确认清单与图片可访问，再用 `--test user_asset_source_live --run-env-skip`，单独检查该项是否为 `pass`。
