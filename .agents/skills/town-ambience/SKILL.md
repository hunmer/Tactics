---
name: town-ambience
description: 為 Tactics 的 Godot 自由移動地圖製作、替換或接入可循環環境音。適用於用 LibTV Seed Audio 1.5 生成音效、處理循環接點、登記種子資源，以及依聲源距離和晝夜混音。
---

# 自由移動地圖環境音製作

從倉庫根目錄用 PowerShell 7 執行。只調整觸發條件或音量時，直接使用現有 OGG。只交付素材時，完成循環和試聽即可。

## 1. 確定聲源

先看 `game/scripts/audio/town_ambience.gd` 和 `game/scripts/scenes/campaign_town.gd`。核對用 `game-archive/server/map-storage.mjs` 的 `readMapEnvelope` 讀取 `maps/<UUID>/info.json` 後得到的完整 `document`，以及 `game/scripts/core/battlefield_loader.gd` 解析後的欄位。先找到聲源位置，再決定半徑與播放時段。

| 現有音軌 | 位置與條件 | 半徑 |
|---|---|---|
| chatter | 存活 NPC 的當前格位 | 5 格 |
| water | water 地形 | 6 格 |
| fire | 帶 fire 標籤的建築、營火或壁爐，排除冷壁爐 | 5 格 |
| leaves | forest 地形、獨立松樹及樹木建築 | 6 格 |
| birds / crickets | 森林、樹木及草地，日間鳥鳴、夜間蟲鳴 | 6 格 |

新增聲源用簡短的 snake_case 鍵。優先使用素材標籤，舊地圖缺標籤時再按已核實的素材 ID 匹配。例：松溪行營的松樹是 `pine_pine`，同套其他建築也有 `pine` 標籤。

## 2. 用 LibTV 生成

使用者指定 LibTV 或 Seed Audio 1.5 時，按 `libtv-cli` 技能操作。先核對目前目錄的畫布綁定和 `libtv model seed-audio-1.5`。音訊節點明確設定 `scene=Sound-Effect`。每條音軌只描述一種聲源，保留距離感與自然變化，避免加入其他軌道已有的聲音。

以下以海浪為例。先確認使用者要生成新素材，再執行建立與生成命令。

```powershell
$key = 'surf'
$name = "漫步環境音-$key-$(Get-Date -Format yyyyMMddHHmmss)"
$out = Join-Path $env:TEMP $name
$prompt = '24秒可循環環境音。中距離海浪緩慢拍打沙岸，浪花細碎回流，強弱自然，整段持續。無海鷗、風聲、人聲、音樂、片頭或淡出。'
libtv node create $name -t audio -s 'model=Seed Audio 1.5' -s scene=Sound-Effect --prompt $prompt -r
$node = libtv node $name | ConvertFrom-Json
if (-not $node.data.url.Count) { throw "尚無成品，查詢 $name 的 taskInfo" }
libtv download -n $node.nodeKey -o $out --watermark false
```

`create -r` 可能連續輸出兩份 JSON。單獨查詢節點取得結果，逾時先查原任務，避免重複生成。下載的 `--watermark` 按帳戶會員狀態填寫，會員為 false，非會員為 true。

## 3. 做成循環

先用 FFmpeg 檢查實際長度、靜音與峰值。選出一段穩定錄音，在中間切開，將後半放前面，讓原尾端與原開頭等功率交叉淡化。新的循環邊界落在原本連續的取樣點。下例需要至少 19.6 秒的原音，取 19.2 秒，重疊 1.2 秒，輸出 18 秒。

```powershell
$src = (Get-ChildItem -LiteralPath $out -Filter '*.wav' | Select-Object -First 1).FullName
$ogg = Join-Path $out "amb_town_$key.ogg"
ffmpeg -hide_banner -i $src -af 'silencedetect=n=-50dB:d=0.4,volumedetect' -f null -
$filter = '[0:a]atrim=start=0.4:end=19.6,asetpts=PTS-STARTPTS,volume=-3dB,asplit[a][b];[a]atrim=start=9.6,asetpts=PTS-STARTPTS[t];[b]atrim=end=9.6[h];[t][h]acrossfade=d=1.2:c1=qsin:c2=qsin'
ffmpeg -n -v error -i $src -filter_complex $filter -c:a libvorbis -q:a 4 $ogg
ffmpeg -hide_banner -i $ogg -af volumedetect -f null -
```

依原音調整裁切、音量和重疊長度。營火等瞬間峰值較高的素材先控制突發響聲。檢查解碼後的時長、削波與首尾取樣跳變，連播至少兩輪聽接點及重複感。未試聽時在交付中註明。

## 4. 登記與接入

種子內容根目錄為 `game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content`。

1. 將成品放在內容根目錄下的 `audio/ambience/amb_town_<key>.ogg`。原始 WAV 和試聽檔留在暫存目錄。
2. 更新 `media_manifest.json` 的 `files`，填寫相對路徑、成品 SHA-256 小寫十六進位值與位元組數。更新 `resources.index.json` 的 `entries`，填入實測秒數 `duration`。新增時用 `res_<nextId>` 並遞增 `nextId`，替換時保留原 ID。沿用既有順序與格式。
3. 在 `town_ambience.gd` 用 `_layer(key)` 建立循環播放器，沿用 Resolver 和 Effects 音效總線。將播放器納入 `stop()`。同類取最近聲源，避免多個物件疊加音量。
4. 靜態建築在 `setup()` 透過 `Layout.occupied_cells()` 收集佔地格，地形距離在 `_sample_ground()` 更新。移動聲源和晝夜權重在 `advance()` 更新，玩家站著不動時也要生效。沿用 `_fade()` 與對話、劇場期間的降音係數。

## 5. 驗收

在 `game/tests/campaign_town_npc_contract.gd` 加入新聲源的近距離、超出半徑、無聲源、混播及停播斷言。涉及時間時測試原地跨越晝夜。執行 `python3 tools/run_contracts.py --test campaign_town_npc`，必要時用 `--godot` 指定本機執行檔。核對資源清單與實際成品，報告觸發條件、測試結果和試聽狀態。
