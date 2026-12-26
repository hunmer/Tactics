# 提升整體完成度的十一件事

2026-12-25 · 玩法、介面、畫面、聲音、內容

**建議先做第 1 到 5 項。** 前四項的素材和程式大多已經在專案裡，只差接上。第 5 項是目前最大的玩法缺口：劇情裡加入的同伴，出征時大多不在隊伍裡。

**離「完成」最遠的是後半段主線。** 設計了 18 場主線戰鬥，目前做好 9 場。A 線在 12A 之後、B 線在第十章之後只剩對話。這一段要排在後面，因為新地圖會用到第 6 項的敵人分工和第 10 項的任務規則。

| 順序 | 要做的事 | 類別 | 最直接的好處 | 投入 |
| ---: | --- | --- | --- | --- |
| 1 | 配樂接齊 | 聲音 | 72 幕劇情和所有主線戰鬥都有合適的音樂 | 小 |
| 2 | 每章有自己的天氣與時段 | 畫面 | 九張戰場不再是同一個晴朗早晨 | 小 |
| 3 | 目標與增援畫在地圖上 | 介面 | 玩家知道往哪走、敵人從哪來 | 小 |
| 4 | 打擊感分出輕重 | 畫面 | 暴擊、擊殺、擊破首領一眼可辨 | 小 |
| 5 | 讓同伴真的入隊 | 玩法 | 隊伍從 6 人變成 12 人，編隊和養成有得選 | 中 |
| 6 | 敵人分工 | 玩法 | 大地圖不再是幾十人一起衝過來 | 中 |
| 7 | 羈絆與高低差影響戰鬥 | 玩法 | 站位和搭檔有回報 | 中 |
| 8 | 在戰場上演劇情 | 畫面、劇情 | 用上已寫好的 21 場演出 | 中 |
| 9 | 設定頁、改鍵與手把 | 介面 | 玩家能照自己的習慣玩 | 中 |
| 10 | 任務目標與戰場事件 | 玩法 | 做得出護送、撤離和限時任務 | 大 |
| 11 | 補齊九場主線戰鬥 | 內容 | 兩條路線都能一路打到結局 | 大 |

小、中、大只表示彼此的相對工作量。

## 第一批：接上已經做好的東西

### 1. 配樂接齊

每一幕劇情都寫了曲名，但第三章到尾聲的 72 幕找不到對應檔案，遊戲會沿用當下那首。九張主線戰場沒有指定曲子，也是沿用當下那首，預設是主選單曲。專案裡有 24 首成品，其中 16 首從沒用到，包括戰鬥、首領、勝敗結算和四首結局曲。

**【好處】**

- 第三章以後的劇情、所有主線戰鬥和四個結局都有合適的音樂。
- 不用作新曲，玩家從頭到尾都感受得到。

**【代價】** 投入小。

- 現在只有一個播放器，直接切曲會很突兀，要加第二個播放器做淡入淡出。
- 網頁版首次載入已約 35 MB，每首戰鬥曲再加約 4 MB，要挑著放。

**【實現思路】**

1. 在 [story_tracks.json](../game/data/story_tracks.json) 補上缺的 61 個曲名，指到現有曲子。照[配樂設計](../story/12_audio_design.md) 3.3 節分配：真相揭露用 `bgm_story_reveal`，抉擇用 `bgm_story_choice`，營地用 `bgm_story_bond`，死亡與告別用 `bgm_story_sad`。戰鬥途中的幕改用戰鬥曲。
2. 四個結局先這樣對：斷脈之誓用 `bgm_end_severed_ley`，斷裂的和約用 `bgm_end_broken_pact`，孤王之願用 `bgm_end_ashen_king`，微光代價用 `bgm_end_lone_witness`。設計文件的結局名稱和現在的不同，這組是按意思推的，請試聽後再定。
3. 新增 `battle_music.gd`，依戰況選曲。我方回合用 `bgm_battle_player_adv`，存活不到四成或有人血量低於 25% 時換 `bgm_battle_player_dis`，與首領交戰後換 `bgm_battle_boss`，結算用勝敗曲。地圖已經指定配樂時，以地圖為準。第二個播放器和淡入淡出做在 [game_bgm.gd](../game/scripts/audio/game_bgm.gd)，劇情幕和戰場共用。
4. 在 [battle.gd](../game/scripts/scenes/battle.gd) 的 `_on_player_phase`、`_on_enemy_phase` 和結算處呼叫它。切曲仍走 `_apply_battle_bgm`，離開戰場時才能還原原曲。前五章的敵方回合很短，先不切敵方曲，避免來回跳。
5. 在 [build_web.py](../tools/build_web.py) 把樣章會用到的兩三首戰鬥曲加進網頁包。它目前只收劇情幕引用的曲子。
6. 驗收：加一條契約，確認 83 幕的曲名都找得到檔案，再跑 `story_captions` 和 `battle_presentation_hooks`。

### 2. 每章有自己的天氣與時段

引擎已經有晝夜光照、雨雪、積水和火把，但九張主線戰場都沒有設定天氣與時段，全部從早上八點多的晴天開始。光照每 15 秒走一小時，所以只填「深夜」的話，大約兩分鐘後就天亮了。

**【好處】**

- 黎明渡口、深夜奴隸營、灰雪祭壇各有樣子，畫面和劇情描述一致。
- 已經做好的夜景和雨雪在主線裡真的看得到，宣傳截圖也不再是同一種光線。

**【代價】** 投入小。

- 新欄位要同時改遊戲和工作台的解析。
- 第四、十章的地圖沒有火把，第五章只有三支。變成夜戰後要補光源，並確認範圍色和血條看得清。
- 目前天氣只有晴、雨、雪。劇情裡的濃霧要另外做，先不碰。

**【實現思路】**

1. 關卡加一個選填欄位 `hours_per_turn`，代表每輪前進幾小時。填 0 就鎖定時段，沒填則維持現在的即時循環。小鎮場景共用同一個時鐘，沒填就不受影響。
2. 時段用「開場小時＋（輪數－1）× 每輪小時」算出，讀檔和悔棋後自然正確。[battle.gd](../game/scripts/scenes/battle.gd) 的 `_process` 遇到這個欄位就停下即時時鐘，換輪時花約一秒過渡到新時段。
3. 同步修改 [battlefield_loader.gd](../game/scripts/core/battlefield_loader.gd)、[battlefield.mjs](../game-archive/shared/battlefield.mjs)、[levels.mjs](../game-archive/server/levels.mjs) 和 [levelLogic.mjs](../game-archive/src/features/campaigns/levelLogic.mjs)，並在[關卡設定視窗](../game-archive/src/features/maps/MapLevelDialog.tsx)的「時間」旁加一欄。
4. 先填下表的起始值，再逐張試看。

| 章 | 開場 | 天氣 | 每輪小時 | 想要的感覺 |
| --- | ---: | --- | ---: | --- |
| 一 | 6 時 | 晴 | 0.25 | 天色漸亮的渡口 |
| 二 | 16 時 | 晴 | 0.25 | 午後走到傍晚 |
| 三 | 7 時 | 晴 | 0 | 清冷的早晨 |
| 四 | 23 時 | 晴 | 0 | 深夜的奴隸營 |
| 五 | 17 時 | 晴 | 0.5 | 殘陽轉入夜戰 |
| 七 | 6 時 | 雨 | 0 | 雨中黎明守城 |
| 九 | 12 時 | 雪 | 0 | 灰雪下的祭壇 |
| 十 | 1 時 | 晴 | 0 | 無月的夜襲 |
| 12A | 14 時 | 晴 | 0.25 | 午後打到黃昏 |

5. 第四、五、十章用工作台的[火把筆刷](../game-archive/src/features/maps/AssetBrushPanel.tsx)在營地和山道補光。
6. 驗收：跑 `battlefields`、`battle_environment` 和工作台的 `battlefield.test.mjs`。九張圖各截一張，確認範圍色和血條清楚。

### 3. 目標與增援畫在地圖上

第九章的佔領目標在畫面上只寫「占领 (24, 25)」，56×56 的地圖和小地圖都沒有標記。增援在敵方回合出現後立刻行動，事前沒有提示。

**【好處】**

- 玩家一眼知道要去哪裡，不用數格子。
- 增援到達前有一輪可以調整站位，不會覺得敵人是憑空冒出來的。

**【代價】** 投入小。

- 地圖上多了兩種標記，顏色和形狀要與移動範圍、危險範圍分得開。
- 提前告知會降低難度。建議簡易和正常顯示位置，困難只顯示輪數。

**【實現思路】**

1. 在 [range_overlay.gd](../game/scripts/battle/range_overlay.gd) 仿照 `show_danger_tiles` 加一個常駐的目標圖層，用金色外框標出目標格，切換範圍時不清除。
2. [srpg_battle_adapter.gd](../game/scripts/battle/srpg_battle_adapter.gd) 的 `minimap_model` 帶出目標格和即將到來的增援，由 [srpg_minimap.gd](../game/ui/srpg/srpg_minimap.gd) 畫成不同符號。小地圖已經支援按住預看，玩家按住標記就能看到那一帶。
3. 勝利條件加選填的 `label`，例如「純白祭壇」。[srpg_campaign_adapter.gd](../game/scripts/campaign/srpg_campaign_adapter.gd) 有名稱就顯示名稱，沒有才顯示座標。遊戲和工作台兩端都要保留這個欄位。
4. 增援到達的那一輪，在我方行動開始時就畫出刷新格。落點被佔時，[reinforcement_spawner.gd](../game/scripts/core/reinforcement_spawner.gd) 會往旁邊找最多 3 格，所以標記要寫成「附近」。
5. 驗收：跑 `victory_conditions`、`reinforcement`、`minimap_preview` 和 `srpg_ui`，並檢查 1024×640、1280×800、1920×1080 三種版面。

### 4. 打擊感分出輕重

閃白、震動和暴擊字體都有了，但命中瞬間的停頓只給弱點攻擊。暴擊、擊殺和擊破首領都沒有停頓。

**【好處】**

- 不看數字也能分出普通命中、暴擊、擊殺和擊破首領。
- 攻擊是玩家重複最多次的動作，改一次，每場戰鬥都受益。

**【代價】** 投入小。

- 近戰普攻演出約 1.03 秒，契約上限是 1.2 秒，只剩約 0.15 秒可用。
- 敵人多的地圖會變慢，2×、4× 和跳過敵方演出時要跟著縮短。
- 有些玩家怕震動和閃光，要提供開關。

**【實現思路】**

1. 在 [attack_event.gd](../game/scripts/systems/attack_event.gd) 把固定的 `WEAKNESS_HITSTOP_SECONDS` 改成依結果取值。起始值：弱點 0.08 秒、暴擊 0.10 秒、擊殺 0.12 秒、首領 0.15 秒，同時成立時只取最大的一個。
2. [action_anim.gd](../game/scripts/battle/action_anim.gd) 的受擊後退、護盾裂紋和邊框閃光直接用了同一個常數，一起改成讀事件上的停頓時間。
3. [immersive_stage.gd](../game/scripts/battle/immersive_stage.gd) 目前把整次攻擊的停頓套到每一下，改成逐下計算，追擊時才不會重複停。
4. 擊破首領時放慢演出並推近鏡頭。用現有的演出倍速控制，不改 `Engine.time_scale`，以免影響音效和計時器。
5. 設定頁加「畫面震動與閃光」開關。
6. 驗收：跑 `attack_event`、`action_anim` 和 `immersive_stage`，再錄一段普通命中、暴擊、擊殺、擊破首領的對照。

## 第二批：加深玩法

### 5. 讓同伴真的入隊

出征只用存檔裡的隊伍，加上地圖的固定角色。第二章以後的同伴寫在地圖的 `initialRoster` 裡，戰役出征時不會讀取。會永久加入的只有隨軍司祭，而且是寫死在程式裡的。第二章劇情中，主角付三百金幣僱了傭兵弓手，隊伍裡卻沒有這個人。

結果是從第三章起，正常難度的出戰名額一次都填不滿：

| 章 | 一 | 二 | 三 | 四 | 五 | 七 | 九 | 十 | 12A |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 出戰名額 | 5 | 6 | 7 | 7 | 8 | 9 | 9 | 8 | 14 |
| 最多上場 | 5 | 6 | 6 | 6 | 6 | 6 | 7 | 6 | 7 |
| 開場敵人 | 4 | 3 | 3 | 7 | 5 | 34 | 22 | 24 | 22 |
| 增援 | 4 | 2 | 0 | 0 | 0 | 18 | 9 | 10 | 10 |

第九章和 12A 的 7 人各含一名劇情客串角色。

失敗規則也有缺口。[角色設定](../story/04_characters.md)寫明主角陣亡就 Game Over，程式還沒有做，現在要全員陣亡才算失敗。困難難度下主角也會永久離隊，後面的劇情卻照樣有他。

**【好處】**

- 隊伍從 6 人變成 12 人，編隊、轉職、裝備和商店才有選擇可做。
- 已經寫好的 24 對羈絆對話，現在只湊得齊 4 對，全員入隊後有 21 對。
- 困難難度多了能輪替的人手，不必每一場都派同樣六個人。

**【代價】** 投入中。

- 要先統一資料。精靈同伴在第五章是弓手，第七章起變成法師。老將盾衛只在第七章變成槍騎兵。
- 隊伍變強後，前五章的平衡要重跑，第七章以後要補測。
- 困難難度會難上許多，必須重調。前五章的隊伍有 6 人，其中 4 人屬於下面的關鍵角色。[現有模擬](battle_automation.md)裡困難通關的 23 檔平均只剩 1.3 人，套用新規則後，至少 21 檔會改判失敗。

**【實現思路】**

1. 關卡加 `recruits` 清單，寫明角色和加入時機。時機照[章節登記表](chapter_registry.md)和劇情幕：

| 時機 | 加入的同伴 |
| --- | --- |
| 第二章戰前 | 傭兵弓手 |
| 第二章首勝 | 老將盾衛 |
| 第三章戰前 | 天馬斥候 |
| 第四章首勝 | 精靈同伴 |
| 第六章首勝（地圖做好前，先放第七章戰前） | 黑市竊賊 |
| 第九章首勝 | 燼民狂戰士 |

2. [campaign_settlement.gd](../game/scripts/campaign/campaign_settlement.gd) 的 `_healer_from_chapter` 已經會從 `initialRoster` 建出司祭，改成可以指定任何角色。`_recruit_next_chapter_healer` 改讀上面的清單，拿掉寫死的章節 ID。戰前加入的，沿用司祭在整備時入隊的流程 `prepare_pending_recruit`。
3. 存檔的 `pending_healer_index` 只能記一個人，改成記錄每位同伴是否發放過，並同步修改 [campaign_profile_codec.gd](../game/scripts/campaign/campaign_profile_codec.gd)。這六位以前從沒發放過，舊檔依已通關章節補發，不會復活陣亡的人。司祭維持現有規則。
4. 部署不用大改。[campaign_roster.gd](../game/scripts/campaign/campaign_roster.gd) 會先配對固定角色，再從隊伍補滿名額，整備畫面也已經能選人和換位置。
5. 困難難度加上關鍵角色規則：上場的關鍵角色一陣亡，立刻 Game Over，走現有的戰敗流程，回到出征前重打，不刪存檔。
   - 名單先用角色設定裡的七名主力：主角、主角摯友、騎士團副官、隨軍司祭、傭兵弓手、天馬斥候、精靈同伴。其餘五人照舊永久離隊。名單放在資料檔，部署時依角色身分標記，舊存檔不用轉換。
   - [campaign_difficulty.gd](../game/scripts/campaign/campaign_difficulty.gd) 的 `apply_chapter` 已經會在永久陣亡時改寫失敗條件，新規則加在同一處。[turn_manager.gd](../game/scripts/systems/turn_manager.gd) 的 `check_victory` 最先檢查它，戰鬥場景和無頭模擬就會一起生效。
   - 沒上場的人不算，所以主角缺席的 13A、13B 不受影響。精靈同伴在 14A、15B 的犧牲屬於劇情離場，也不算陣亡。
   - 戰前目標、單位標記和敗北畫面都要寫清楚是誰不能倒下。
6. 順手補上第五、七、九、十章和 12A 的首勝獎勵。這五關目前沒有填，只有擊殺掉落，隊伍變大後錢會不夠用。
7. 驗收：跑 `campaign`、`campaign_save_recovery`、`campaign_battle_integration` 和 `victory_conditions`。加兩條契約：連過兩章後同伴還在、等級有保留；困難難度下關鍵角色陣亡當下判敗，老將盾衛陣亡則繼續打、戰後離隊。再用 [campaign_balance.gd](../game/tools/campaign_balance.gd) 比較改動前後的通關率。

### 6. 敵人分工

正常和困難難度的敵人從第一輪起全員追擊，沒有守點、待命或支援的分別。正常難度的開場敵人從第五章的 5 名跳到第七章的 34 名。法師只檢查站在原地放得到的技能，不會先走到射程內。正常難度的說明寫敵軍「会利用地形」，實際選站位時卻沒有計算自己腳下的地形。

**【好處】**

- 大地圖有前線、守軍和後援，玩家可以分批推進。
- 法師、牧師和重騎各有打法，先打誰變得重要。
- 等待變短。第七章 34 名敵人各走四、五格而且都不開打，按現有演出常數推算，一輪也要約 40 秒。

**【代價】** 投入中。

- 每張大地圖都要替敵人標分工，再重調難度。
- 正常難度會變難。前五章模擬的通關率目前是 70%，敵人變聰明後要用人數或等級補回來。
- `battle_ai_difficulty` 契約鎖定正常難度與舊公式相同，要跟著改。我方自動戰鬥共用同一組參數，也會一起變聰明。
- 移動後再施法會增加計算量，要先排除碰不到的目標。

**【實現思路】**

1. 單位加選填欄位 `ai`：`hunt` 追擊（預設）、`guard` 守住一定半徑、`hold` 原地不動、`support` 優先治療與強化。工作台在[單位面板](../game-archive/src/features/maps/UnitsPanel.tsx)加下拉選單。
2. [enemy_ai.gd](../game/scripts/systems/enemy_ai.gd) 的 `decide` 在沒有可攻擊的目標時一律追擊，改成先看 `ai`，未被驚動的守軍就留在原地。不移動的敵人本來就不會帶動鏡頭，等待時間會直接減少。
3. 「已驚動」記在單位資料上，被攻擊或有人走進半徑時成立。悔棋快照會複製整個單位，戰鬥存檔再補一條契約確認。
4. `_evaluate_skill_candidates` 改成也檢查走得到的格子，先用「移動力＋射程」篩掉太遠的目標。[turn_director.gd](../game/scripts/battle/turn_director.gd) 已經是先移動再施法，不用改。
5. 在 [ai_difficulty.gd](../game/scripts/systems/ai_difficulty.gd) 的難度參數加上命中率和自身地形的權重。正常難度啟用這兩項和移動後施法，困難再加上現有的集火與夾擊，簡易不變。
6. 先拿第七章試做，再擴到第九、十章和 12A。
7. 驗收：跑 `battle_ai_difficulty`、`battle_automation` 和 `simulation`，比較第七章改動前後的平均輪數與勝率。

### 7. 羈絆與高低差影響戰鬥

羈絆等級只會解鎖對話。高低差寫在[首發範圍](launch_scope.md)的對外賣點裡，但命中、傷害和移動都沒有用到它。九張主線戰場有 4% 到 21% 的相鄰格存在高差，地形其實已經鋪好了。

**【好處】**

- 搶高地、讓搭檔站在一起都有回報，佈陣多兩層選擇。
- 對外寫的賣點在遊戲裡真的成立。
- 第 5 項加入的同伴除了對話，在戰鬥裡也有搭配價值。

**【代價】** 投入中。

- 預測、AI、危險範圍和結算要用同一組數值，漏一處就會出現預測和結果不一致。
- 命中率改變後，所有難度要重新模擬。
- 第三、十章和 12A 的高差很少，玩家在這幾章感受不明顯。

**【實現思路】**

1. [combat_system.gd](../game/scripts/systems/combat_system.gd) 的 `preview` 和 `execute` 加一個選填參數，帶入命中、迴避和傷害的修正。沒有傳入時，結果和現在完全相同。
2. 仿照 [pincer_rules.gd](../game/scripts/systems/pincer_rules.gd) 新增一個純函式模組，集中計算兩種修正。起始值：每高一級命中 +10、迴避 +5，最多算兩級。相鄰搭檔按 C、B、A 級各給命中和迴避 +3、+6、+10。
3. 一次改完所有呼叫處：結算 [battle_action_resolver.gd](../game/scripts/battle/battle_action_resolver.gd)、預測條 [battle_ui_unit_menu.gd](../game/scripts/battle/battle_ui_unit_menu.gd)、危險範圍 [battle_threat_data.gd](../game/scripts/battle/battle_threat_data.gd)、選目標的 [enemy_ai.gd](../game/scripts/systems/enemy_ai.gd) 和 [player_ai.gd](../game/scripts/systems/player_ai.gd)，以及 [turn_manager.gd](../game/scripts/systems/turn_manager.gd)。
4. 高度用 [block_layout.gd](../game/scripts/core/block_layout.gd) 的 `z_at` 讀出，建立格子時寫進 [grid_system.gd](../game/scripts/systems/grid_system.gd)。真實戰鬥和[無頭模擬](../game/scripts/battle/automation/battle_runner.gd)兩處都要做。
5. 羈絆等級在 [campaign_session.gd](../game/scripts/campaign/campaign_session.gd) 的 `prepare_battle` 帶進戰鬥。
6. 預測條逐項列出來源，例如「高地 +10」「羈絆 B +6」。
7. 驗收：跑 `pincer`、`backstab`、`battle_threat_data` 和 `simulation`。加一條契約，確認同一情境的預測和結算一致。

### 8. 在戰場上演劇情

戰鬥中的劇情會切成全螢幕對話。主線戰場其實已經寫好 21 場帶走位和鏡頭的演出，也都填了對應的劇情幕，只是[戰場還沒有播放入口](map_cutscenes.md)。

**【好處】**

- 舊友揭面、打開鐵籠、聖裁騎士再臨直接發生在棋盤上，玩家看得到是誰、站在哪裡。
- 21 場已經完成的內容派上用場。
- 首領登場有明確的信號，第 1 項的首領曲也能在這時切入。

**【代價】** 投入中。

- 演出會移動角色，結束時必須回到原本的格子，也不能用到戰鬥的亂數。
- 帶選項的劇情仍要走原本的對話畫面。
- 21 場都要實際看過一次，確認沒有穿牆或擋住角色。

**【實現思路】**

1. 新增 `battle_cutscene_host.gd`，照 [town_cutscene_host.gd](../game/scripts/scenes/town_cutscene_host.gd) 實作 [cutscene_player.gd](../game/scripts/story/cutscene_player.gd) 需要的同一組函式，把演出角色對到戰場上的單位。
2. [battle_story_flow.gd](../game/scripts/battle/battle_story_flow.gd) 的 `_play_act` 先找地圖裡對應這一幕的演出。找得到而且沒有選項就在戰場播，否則沿用全螢幕對話。
3. 播放期間鎖定輸入、允許跳過。結束後先把角色圖像放回原格，再繼續戰鬥。
4. 首領首次交戰時加一張約一秒的名牌，顯示名字、稱號和血量。版面做成獨立場景，可以參考現有的 [turn_card.tscn](../game/ui/layouts/turn_card.tscn)。
5. 先做第一章「舊友揭面」，確認可行後逐章打開。
6. 驗收：跑 `cutscene_player`、`story_captions` 和 `battle_presentation_hooks`。加一條契約，確認播放前後的單位位置和亂數狀態相同。

### 9. 設定頁、改鍵與手把

約 130 處按鍵寫死在 15 個腳本裡，玩家不能改鍵。手把只認得方向和一個按鈕。文字速度固定為每秒 40 字，自動播放的開關不會保存。

**【好處】**

- 玩家可以照自己的習慣調整對話速度、震動和按鍵。
- 設計解析度 1280×800 和 Steam Deck 螢幕相同，手把支援做好後也適合在掌機上玩。

**【代價】** 投入中。

- 畫面上的按鍵提示要跟著改鍵更新。
- 每個畫面的焦點移動都要用手把走一遍。
- 首發範圍沒有承諾手把，要做就先更新[首發範圍](launch_scope.md)。

**【實現思路】**

1. 先做最便宜的一步。在 [srpg_campaign_adapter.gd](../game/scripts/campaign/srpg_campaign_adapter.gd) 的 `SETTINGS_KEYS` 加上文字速度、自動播放和畫面震動，設定頁會依這張表產生控制項。[settings.gd](../game/scripts/settings.gd) 加對應存取，[srpg_dialogue_view.gd](../game/ui/srpg/views/srpg_dialogue_view.gd) 和 [cutscene_player.gd](../game/scripts/story/cutscene_player.gd) 改讀設定值。
2. 把 [battle_input.gd](../game/scripts/battle/battle_input.gd) 的 `key_route` 從固定按鍵改成 InputMap 動作，預設按鍵不變。
3. 加改鍵頁，按鍵衝突時提示，結果存進設定檔。
4. 為同一批動作登記手把按鈕，[hint_bar.gd](../game/scripts/hint_bar.gd) 依最後使用的裝置顯示對應圖示。
5. 驗收：跑 `settings`、`battle_key_input` 和 `srpg_ui_integration`，再只用手把打完第一章。

## 第三批：把主線做完

### 10. 任務目標與戰場事件

勝利條件只有全滅、擊破首領、守住回合和佔領。地圖裡其實寫了更多規則，載入時都被忽略：第九章要保護灰母，第十章車隊逃脫就算失敗，12A 的首領血量降到一半就該敗退。

**【好處】**

- 護送、撤離、守點和限時都做得出來，每章打法不同。
- 走到指定地點或首領半血時，可以觸發劇情、增援或變天。
- 這是補齊後半段主線的前提，好幾場的勝利條件現在做不出來。

**【代價】** 投入大。

- 遊戲解析、工作台、戰鬥、無頭模擬、存檔、悔棋和 AI 都要支援。
- 事件會改變戰局，出錯時比較難查，一開始要限制它能做的事。

**【實現思路】**

1. 先加三種條件：指定角色存活、抵達或撤離區域、首領血量比例。第一種沿用第 5 項的關鍵角色判定，再擴充到灰母這類由地圖指定的角色。[battlefield_loader.gd](../game/scripts/core/battlefield_loader.gd) 的 `_parse_victory`、`_parse_defeat` 和 [battlefield.mjs](../game-archive/shared/battlefield.mjs) 的 `validateVictoryValue`、`mergeVictory` 要同步，工作台的[勝利條件面板](../game-archive/src/features/maps/VictoryPanel.tsx)加對應欄位。
2. 判定集中到 [turn_manager.gd](../game/scripts/systems/turn_manager.gd) 的 `check_victory`。佔領判定目前在 [battle_settlement_flow.gd](../game/scripts/battle/battle_settlement_flow.gd) 和 [battle_runner.gd](../game/scripts/battle/automation/battle_runner.gd) 各寫了一份，一併收進來。
3. 用第九、十章和 12A 已經寫好的資料驗證這三種條件。
4. 再加事件清單，每筆包含編號、觸發條件和動作。條件先支援回合、進入區域、首領血量和角色陣亡，動作先支援播劇情、來增援和換天氣。
5. 已觸發的編號寫進 `chapter`，戰鬥存檔會一起保存。悔棋快照不含 `chapter`，要在 [battle_action_history.gd](../game/scripts/battle/battle_action_history.gd) 的 `take_snapshot` 另外加。
6. 驗收：跑 `victory_conditions`、`battle_save`、`battle_action_history` 和 `battle_automation`，以及工作台的 `battlefield.test.mjs` 和 `levels.test.mjs`。

### 11. 補齊九場主線戰鬥

第六、十一章，以及 12B、13A、13B、14A、14B、15A、15B 沒有戰場，只播對話。九場的[地圖設計](../story/maps/README.md)和劇情對白都已經寫好。

**【好處】**

- 兩條路線都能一路打到結局，每個結局前都有決戰。
- 第六章攻城和第十一章血戰是設計上的兩個高峰，補上後中後段才撐得起來。

**【代價】** 投入大，是這份清單裡工作量最多的一項。

- 每場都要做地形、敵人、目標、增援、獎勵和平衡。
- 設計最大到 224×224，格數是現有最大地圖 84×84 的 7 倍，載入、尋路和敵方回合都要重新驗證。
- 依賴第 6、10 項，太早開工會重做。

**【實現思路】**

1. 先讓 A 線走到結局：第六章、第十一章、13A、14A、15A。再做 B 線的 12B、13B、14B、15B。
2. 第六章最先做。設計上它和第七章是同一座要塞，可以從現有的第七章地圖改。
3. 15A 和 15B 不照 224×224 做，先壓到一張 84×84 以內，用第 10 項的事件串起設計裡的幾段推進。若想拆成幾張圖連著打，要先改 [campaign_route.gd](../game/scripts/campaign/campaign_route.gd)，它目前一章只認一場戰鬥。
4. 每張圖用同一份完成清單：地形、出生點、敵人分工、目標與事件、增援、首勝獎勵、天氣時段、配樂、劇情綁定。
5. 把 [difficulty_balance.gd](../game/tools/difficulty_balance.gd) 的 `CHAPTERS` 從前五章往後延伸。每做完一張就跑批次模擬，再手動打一次。
6. 驗收：從第一章連續打到 15A 結局，中途存讀檔、不跳關。跑 `battlefields`、`campaign` 和 `campaign_battle_integration`。

## 建議順序

1. **第 1 到 4 項互不依賴，可以馬上開始。** 前兩章就看得到效果，也會改善正在準備的試玩樣章。第 5 項裡的首勝獎勵只是填資料，可以一起做。
2. **接著做第 5 項。** 先統一角色資料，再接入隊，最後加困難難度的關鍵角色規則。第 7 項的羈絆加成要等同伴到齊才有意義。
3. **第 6、10 項做完，再開始第 11 項。**
4. **第 8、9 項可以穿插。** 第 8 項裡靠走到某處觸發的幾幕，要等第 10 項。

[投入回報最高的十件事](top10_priorities_2026-12-22.md)談的是先把樣章交出去，這份談的是讓整個遊戲更完整。兩份有三處相接：第 3 項包含那份的增援預警，第 5 項延伸第三章的入隊驗證，第 8 項延伸「舊友揭面」。

**支線沒有列入。** 14 個委託目前只有「補一盞河燈」能完成，但[首發範圍](launch_scope.md)寫明不承諾支線。要做的話先改範圍，再從 03、07、26 號開始，這三個的戰場已經做好。

## 已經定下的規則

| 問題 | 決定 | 做法 |
| --- | --- | --- |
| 困難難度下，劇情必要的同伴永久陣亡會怎樣？ | 和主角一樣，直接 Game Over | 第 5 項第 5 步 |
| 正常難度的敵人要不要變聰明？ | 可以 | 第 6 項第 4、5 步 |

簡易和正常難度的陣亡規則不變，倒下的人會在戰後或章節結束後歸隊。

## 還沒定：手把要不要列入首發

首發是第一個正式對外發售的版本，目前規劃為 Windows 單機，[首發範圍](launch_scope.md)沒有提到手把。

- **列入**　發售當天就保證全程能用手把玩，商店頁也能標示支援手把。代價是第 9 項要全部做完，而且每個畫面都要只用手把測過一遍。
- **不列入**　首發只保證鍵盤和滑鼠，手把放到後續更新。

現在插上手把，選單只能移動選項，沒有確認鍵，戰場上也無法操作。建議先不列，除非首發就想照顧 Steam Deck 或習慣用手把的玩家。

## 評估邊界

依據 2026-12-25 的程式碼、地圖資料、劇情、素材和既有模擬記錄做靜態檢查。這台機器沒有安裝 Godot，所以沒有啟動遊戲，也沒有跑契約。上場人數和敵人數由資料與部署程式推得，敵方回合的秒數由演出常數推算。實際聽到的音樂、夜戰清晰度和演出走位都要實機確認。文中的數值都是起始值，要用模擬和試玩再調。
