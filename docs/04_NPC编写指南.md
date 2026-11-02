# DramaWorld · NPC 编写指南

> NPC 世界的目标：每个 NPC 有自己的行为主线，也会被玩家与其他 NPC 影响，从而改变命运。

## 1. 数据文件

| 文件 | 作用 |
| --- | --- |
| `data/npcs/archetypes.json` | NPC 原型（角色、性格区间、寿命、颜色、初始好感） |
| `data/npcs/names.json` | 姓名池（姓 + 名） |
| `data/npcs/beats.json` | 命运节点（NPC 一生的关键事件） |

启动时 `NpcWorld._load_static_data()` 一次性加载；新增数据重启游戏即可生效。

## 2. NPC 原型（`archetypes.json`）

```json
{
	"archetypes": [
		{
			"id": "family",
			"role": "家人",
			"weight": 14,
			"color": "#e8b460",
			"initial_opinion": 30,
			"traits": {
				"kindness": [55, 85],
				"ambition": [20, 60],
				"risk": [15, 55],
				"charm": [35, 70]
			},
			"lifespan": [72, 100],
			"health": [70, 95],
			"mood": [45, 80],
			"wealth": [20, 70]
		}
	]
}
```

| 字段 | 说明 |
| --- | --- |
| `id` | 原型唯一标识 |
| `role` | 角色名（`家人` / `挚友` / `对手` 会被事件 `scope` 识别；其他角色只作展示） |
| `weight` | 生成权重 |
| `color` | 占位角色颜色 |
| `initial_opinion` | 对玩家初始好感（-100 ~ 100） |
| `traits` | 四项性格的 `[min, max]` 随机区间 |
| `lifespan` / `health` / `mood` / `wealth` | 生成时的随机区间 |

生成时每个 NPC 会从原型复制并随机化，再补齐缺失的 `kindness / ambition / risk / charm`。

## 3. 姓名池（`names.json`）

```json
{
	"surnames": ["李", "王", "张"],
	"given": ["安", "宁", "远"]
}
```

- 名字 = 姓 + 名；有 40% 概率再叠一个单字名。
- 生成器会避免重名；极端情况下退回带编号的名字。

## 4. 命运节点（`beats.json`）

```json
{
	"beats": [
		{
			"id": "beat_marry",
			"title": "成家",
			"text": "{name}结婚了，院子里挂起了红纸。",
			"age_min": 22,
			"age_max": 42,
			"weight": 9,
			"conditions": {"opinion_to_player_min": 10},
			"effects": {
				"mood": 10,
				"opinion_to_player": 5,
				"flags_add": ["成家"],
				"world_tag": "喜事",
				"world_tag_heat": 2
			},
			"player_event_kind": "wedding"
		}
	]
}
```

| 字段 | 说明 |
| --- | --- |
| `id` | 节点唯一标识 |
| `title` | 命运标题（世界日志 / 面板显示） |
| `text` | 描述文本，`{name}` 会替换成 NPC 名字 |
| `age_min` / `age_max` | NPC 年龄窗口 |
| `weight` | 抽取权重 |
| `conditions` | 前置条件，见第 5 节 |
| `effects` | 对 NPC 与世界的效果，见第 6 节 |
| `player_event_kind` | 可选，`wedding` / `visit` / `betrayal` / `funeral`；触发后由生成器组合成玩家事件 |
| `once` | 是否只触发一次，默认 true |
| `cooldown` | 两次触发的最小玩家年龄间隔 |

### 行为主线怎么组织

- 用年龄窗口把节点排成阶段：童年 → 青年 → 中年 → 晚年。
- 用 `flags_required` 串起因果链：例如"成家"之后才可能"为人父母"。
- 用 `traits_min` 区分性格路线：高野心更容易升迁，高风险更容易创业/破产。
- 用 `world_tags_any` 让世界风向参与命运：出现"流动"标签后才可能"归根"。
- 用 `player_event_kind` 把重要节点反馈给玩家，形成闭环。

## 5. 命运节点条件

| 键 | 说明 |
| --- | --- |
| `opinion_to_player_min` | 对玩家好感下限 |
| `opinion_to_player_max` | 对玩家好感上限 |
| `player_age_min` / `player_age_max` | 玩家年龄窗口 |
| `traits_min` | 性格下限，如 `{"ambition": 55}` |
| `flags_required` | 必须拥有的 NPC 标签 |
| `flags_forbidden` | 拥有任一标签则禁止 |
| `world_tags_any` | 世界至少存在其中一个标签（热度 > 0） |

## 6. 命运节点效果

| 键 | 说明 |
| --- | --- |
| `health` / `mood` / `wealth` | NPC 数值增减 |
| `opinion_to_player` | 对玩家好感增减 |
| `lifespan_bonus` | 修正 NPC 寿命 |
| `flags_add` | 添加 NPC 标签 |
| `world_tag` | 添加/增强世界标签 |
| `world_tag_heat` | 世界标签热度，默认 2 |

> NPC 的 `health <= 0` 或年龄达到 `lifespan` 会死亡；亲近的 NPC 死亡可能触发 `funeral` 涟漪事件。

## 7. 相互影响机制

### 7.1 玩家 → NPC

事件选项的 `npc_effects` 会按 `scope` 修改好感/标签：

- `all`：全体 NPC
- `家人` / `挚友` / `对手`：对应角色
- 具体 `npc_id`：单个 NPC

### 7.2 NPC ↔ NPC

每年 `NpcWorld._social_tick()` 对关系邻接表抽样：

- 关系值由双方善良/冒险性格与随机扰动共同决定。
- 关系 ≤ -50 会产生"纷争"世界标签；关系 ≥ 70 会产生"和睦"。
- 一方对玩家极度反感时，会缓慢传染给关系亲近的另一方。

### 7.3 玩家 → NPC 关系网传导

当玩家的一个事件选项使某个 NPC 的 `opinion` 变化 ≥ 6 时，`NpcWorld._spread_opinion_to_relations()` 会把变化按关系强度传导给该 NPC 的关系网：

- **亲友**（关系值 ≥ 40）：同方向传导约 30%，例如你让 A 好感 +10，A 的挚友 B 也会 +3。
- **仇敌**（关系值 ≤ -40）：反方向微弱传导约 15%，即"敌人的敌人是朋友"。

这使得"得罪一个人 → 他的朋友圈也疏远你"真正生效，而不只是单个 NPC 的态度变化。

### 7.4 NPC → 玩家

带 `player_event_kind` 的命运节点会把事件排入 `EventDirector` 的强制队列，下一年优先弹出。为避免刷屏：

- 只有与玩家相关的 NPC 才会入队（家人/挚友/对手、好感 ≥30、带"恩人/仇人"标签）；
- 入队概率由 `npc_ripple_chance`（默认 0.15）控制；
- 强制事件至少间隔 3 年才会被取出，队列上限 4 条；
- 玩家侧涟漪事件的内容（标题/描述/数值）由 `RIPPLE_TEMPLATES` 组合，不再有固定事件 id。

## 8. 人口与关系

- 初始生成 `npc_count`（默认 50）个 NPC，年龄 0 ~ 48。
- 每年死亡后自动补充到目标人口（最多尝试 20 次）。
- 每个 NPC 生成 2 ~ 4 条关系，关系双向写入。
- 关系不会随 NPC 死亡残留：死亡时从所有人的关系表中移除。

## 9. 世界标签

世界标签是 NPC 与玩家共享的"风向"：

- 来源：NPC 命运节点效果、玩家事件选项、关系极端化。
- 作用：事件条件 `world_tags_any`、NPC 命运条件 `world_tags_any`。
- 每年衰减为上一年的 90%，低于 0.5 时移除。
- 标签不需要注册，写什么字符串就是什么标签。

## 10. 扩展建议

1. **先加原型，再加节点**：新角色需要对应的命运路线才有"主线感"。
2. **控制单年触发概率**：`npc_beat_chance` 默认 0.38；节点太多会让 NPC 一年内经历过多事件。
3. **避免条件死锁**：`flags_required` 必须有其他节点负责添加该 flag。
4. **涟漪事件不要过量**：强制队列上限 4，且至少间隔 3 年才取一条。
5. **保持文本短**：NPC 命运会进入 8 条上限的日志与面板。
6. **大规模扩展**：如果要加几百个 NPC，建议给 `_social_tick` 改为按关系抽样而非两两遍历（当前 50 人规模足够）。

## 11. 检查清单

- [ ] 原型 `id` 唯一，`role` 拼写与事件 `scope` 一致
- [ ] `traits` 使用 `[min, max]` 且 min ≤ max
- [ ] 命运节点 `id` 唯一
- [ ] `conditions` 使用的 flag 有节点负责添加
- [ ] `player_event_kind` 只使用 `wedding` / `visit` / `betrayal` / `funeral`
- [ ] 数值幅度合理，不会让 NPC 一年内健康归零
- [ ] JSON 可解析
