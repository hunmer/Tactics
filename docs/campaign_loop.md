# 冒险存档与关卡闭环

[Campaign](../game/scenes/Campaign.tscn) 先恢复工作室项目。无可用战役时进入项目选择。打开项目后可新建或加载冒险档，进入营地、世界地图或剧情流程。详见[启动分支](../game/claude/entrypoints.md)。

## 出征与结算

- 每份存档是独立冒险，支持新建、加载、重命名、确认删除。列表显示金币、通关数、保存时间；选中最近冒险，但不自动加载。
- 新档金币为 0，以第一关现有我方角色和装备组成固定跨关队伍。角色等级、经验和成长属性保留。
- [战场招降](../story/battle_talk/README.md)读取剧情选择，胜利时将已招降的同伴及战中成长写入名册。帝国降将只触发生擒和审判。
- 关卡用 `recruits` 登记入队时机，例如 `[{"name":"佣兵弓手","when":"before_battle"},{"name":"老将盾卫","when":"first_clear"}]`。姓名须与地图候补名册 `initialRoster` 一致。首胜可用 `source_level` 指向下一关名册，未下载时保存待领资格。整备、出征和读档共用入队记录，重打不复活阵亡同伴。
- `absent` 按姓名排除本关缺席角色，`departures` 在首胜后执行剧情离队。永久阵亡规则下，出战的关键角色倒下立即战败，重试会回到战前快照。名单见 [campaign_difficulties.json](../game/data/campaign_difficulties.json)。
- 旧档按已完成关卡补发新加入的同伴，司祭仅补发原档明确保留的待领资格。第六章首胜发放黑市窃贼，第七章战前为曾跳过第六章的旧档补发。两处共用一条领取记录。
- 新档按难度调整初始补给，按携带方案一次性分配到各角色的 `items`，余量留在公共仓库 `inventory`。旧档保留原仓库。整备时选定角色，通过仓库取出、背包存回，按先入先出移动指定数量的实例，保留剩余次数。出征直接使用个人背包，胜利后剩余物品仍归本人，永久阵亡或剧情离队时转入仓库。
- 关卡和奖励来自当前战役配置。带剧情路线的战役按 `flow.id` 区分章节，同一地图可用于多个章节。`story_cursor` 记录流程位置，`completed_levels` 用于通关奖励与重打。
- 关卡奖励可另配掉落表 `loot_table`（`{id,count,weight}` 条目）与 `loot_rolls`（缺省 1，无表为 0）：胜利时用独立随机流掷骰（不触碰战斗全局随机流，战斗复放不受影响），掷出与固定奖励分开入账。无掉落表的关卡行为与旧版完全一致。
- 敌方单位可配击杀掉落表 `drop_table`（`{id,count,weight}` 条目，仅敌方、表非空、id 须为已知物品且不重复）。普攻、反击、技能、道具四类致死入口都在共享结算器内对**新死亡**敌人各掷一次（重复致死不重掷），结果合并进 `chapter.pending_loot`（同 id 合并计数）。掷骰使用调用方注入的独立 `RandomNumberGenerator`，种子由「战场 id + 出征令牌」派生（automation 入口由场景 seed 派生），不消耗战斗全局随机流；无表敌人零随机消费。无表战场与旧版行为完全一致。
- 胜利结算将 `chapter.pending_loot` 与关卡掉落表掷出合并入账（同 id 合并、每件满 uses、名称取物品表）；失败或放弃清空本次 `pending_loot`，库存恢复出征前精确值。
- 胜利提交本次战斗实际获得的经验、等级、物品消耗、奖励和进度；结算收据以 `loot` 字段单独回报掉落（与 `items` 固定奖励、`level_ups` 升级差分并列，同 id 掉落合并计数）。返回营地全员复活、恢复 HP/MP，清除战斗临时状态。
- 失败或主动放弃恢复出征前数据，不奖励、不扣除物品、不保留本次经验。
- 创建、出征前、战斗行动边界及胜利后自动保存，营地提供立即保存。战斗中退出程序后，存档选择提示提供「继续战斗」「重新战斗」「返回选图」三个选项。继续恢复最近一次完整行动边界的战场/回合状态，重新战斗回滚至出征前状态并重进该关，返回选图按放弃战斗恢复出征前数据并解除挂起状态。旧有仅含 attempt 标记的存档没有战斗快照，会提示无法继续，提供重新战斗和返回选图。
- 每次出征有独立令牌，结算只提交一次。保存失败保留当前状态并允许重试，避免重复发奖；掉落掷骰结果在重试间缓存复用，同一令牌重试不重掷。
- 商店货架由 `data/shop.json` 管理（`{id,price,limit_per_clear}`，`limit_per_clear` 0 为不限购）。`CampaignSession.list_shop()` 返回货架与限购余量，`buy_item(id,count)` 原子购买：金币不足、售罄超限、未知物品、出征挂起或落盘失败时明确报错且内存与磁盘完整无副作用，落盘成功才扣费入账。购买的物品以满使用次数进入公共仓库。需要在整备中取到角色背包后才能带入战斗。
- 限购以通关数（`completed_levels.size()`）为唯一周期：新关首次通关推进周期、额度重置；重复通关或重新加载不刷新。每档限购记录 `shop_purchases`（`{clear_index, counts}`）随存档持久化。

## 模块边界

`CampaignSession` 持有当前冒险。建档和读档成功后才切换会话。读取失败时保留当前档案和出征令牌。

[档案模块](../game/scripts/campaign/campaign_profiles.gd) 为列表、读取、复制和其他档案改名共用主备校验。主档损坏时尝试有效备份，遇到未来版本的主档直接拒绝。复制时沿用出征前进度并清除挂起标记。当前档案在战斗中改名时保留出征快照与战斗记录，写入成功后再更新内存。

[胜利结算模块](../game/scripts/campaign/campaign_settlement.gd) 比对出征快照，合并升级、掉落、招募、关系和剧情进度，返回待保存的档案与收据。掉落使用出征时保存的种子，独立计算并缓存结果。`CampaignSession` 校验令牌，保存成功后再发布收据。战败与撤退由会话恢复快照。

[交易模块](../game/scripts/campaign/campaign_trade.gd) 根据当前档案与出征状态核算限购、回收价和武器报价。武器购买、维修和锻造在提交时重新核对报价。交易返回存档副本及收据，[会话](../game/scripts/campaign/campaign_session.gd) 的 `_commit_trade` 保存成功后才切换内存状态、发出 `changed` 并返回收据。

`campaign_battle_bridge.gd` 负责准备出征、注入 `SceneArgs.battle_args` 和打开战场，也负责从 campaign 存档的战斗快照恢复。`battle.gd` 复用现有战斗内核与 `BattleSaveCodec`；campaign 战斗在完整行动边界写回当前冒险档，不设置旧 `save_identity`，不会污染逐战场续玩记录。

`Game.tscn` 接收项目 ID 并装配菜单，也支持独立战场开发入口。整备、配装、晋升、商店与营地界面见[固定布局](../game/ui/layouts/README.md)。

## 整备提交

出征挂起期间，会话拒绝装卸、补领、转职、换装及队伍配置。其余时间，[装备模块](../game/scripts/campaign/campaign_equipment.gd) 修改档案副本。补领仅恢复符合条件的背包武器耐久。更换坐骑会卸下不再适用的武器或法杖，背包仍保留这些物品。

`_commit_preparation` 在校验通过后保存副本。成功时替换内存档案，按操作发出一次 `equipped`、`unequipped` 或 `appearance` 通知。失败时保留原档案且不发通知，重试见[装备集成契约](../game/tests/equipment_integration_contract.gd)。

## 战役热重载

1. [热重载控制器](../game/scripts/battle/battle_hot_reload.gd) 复核本机 live 清单。会话调用[热重载事务](../game/scripts/campaign/campaign_live_reload.gd)校验出征令牌、战役身份与关卡，重新读取规则快照。
2. `prepare_live_reload` 按出征前快照中的个人背包部署，单独复制公共仓库。准备或取消不会修改原档。
3. 预建战场就绪后，`commit_live_reload` 再次检查令牌、关卡和候选的服务器、项目及版本。身份不符时直接拒绝，保留原战场和令牌。校验通过后激活[候选项目](../game/scripts/campaign/campaign_project.gd)，保存新出征态。写入成功才替换项目、库存和令牌。写入失败则重新激活原项目，恢复成功后可重试。
4. 交接成功后，旧令牌失效。若随后撤退，仍按本次出征前的快照恢复库存。

## 使用与存档位置

工作室项目的进度位于 `user://campaign_saves/studio/<scope>/`。同服务器同项目的不同内容版本共用进度，迁移规则见[读档路径](archive_flow.md)。支线、追踪目标和关系进度随主档保存，剧情已看标记单独存放。`.bak` 用于损坏恢复。列表会提示不可加载的档案或备份恢复情况。最近使用索引独立记录，加载旧档也会更新最近选择。

## 验证入口

从仓库根执行 `python3 tools/run_contracts.py --test campaign campaign_save_recovery battle_drop shop_catalog campaign_ui`。跨场景探针 [campaign_battle_integration_contract.tscn](../game/tests/campaign_battle_integration_contract.tscn) 另行验证真实切换、重复回调和存档隔离，按[调试规则](../AGENTS.md)选择验证方式。
