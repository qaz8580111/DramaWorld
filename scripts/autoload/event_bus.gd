extends Node
## 全局信号总线：只放信号，不放业务逻辑。
## 设计意图：让 UI、世界、存档等模块彼此解耦，通过信号驱动。

## 时间相关
signal year_tick
signal year_advanced(age: int)
signal clock_state_changed(paused: bool, speed: float)

## 玩家状态
signal stats_changed(stats: Dictionary)
signal player_died(summary: Dictionary)
signal run_started(player_name: String, seed: int)

## 事件与账本
signal event_presented(event: Resource)
signal event_resolved(record: Dictionary)
signal ledger_entry_added(entry: Dictionary)
signal world_log_added(text: String)

## NPC 世界
signal npc_spawned(npc_id: String)
signal npc_removed(npc_id: String)
signal npc_fate_changed(npc_id: String, npc_name: String, fate_title: String)
signal npc_inspected(npc_id: String)
signal world_tag_changed(tag: String, heat: float)

## 排行榜
signal leaderboard_updated(entries: Array)
