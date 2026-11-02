extends Node
## 游戏总导演：编排"一年一次"的完整流程。
## 顺序：玩家老化 -> NPC 世界推进 -> 事件抽取 -> 死亡检查。
## UI 只监听信号，不直接调用这些流程。

var _started: bool = false
var _finished: bool = false


func _ready() -> void:
	EventBus.year_tick.connect(_on_year_tick)
	EventBus.player_died.connect(_on_player_died)


## 开始新的一生。种子在初始化最前面生成，保证寿命/NPC/事件全部可复现。
func start_new_life(player_name: String) -> void:
	var seed_value := RNGService.generate_seed()
	_initialize_run(player_name, seed_value)


func _initialize_run(player_name: String, seed_value: int) -> void:
	_finished = false

	# 种子必须先落地，GameState 计算寿命时会使用 "life" 随机流。
	RNGService.set_base_seed(seed_value)
	GameState.reset_run(player_name, seed_value)
	ActionLedger.clear()
	EventDirector.reset_run()
	GameClock.reset()

	# run_started 先广播，让 UI/世界清空旧状态；随后再生成新 NPC。
	EventBus.run_started.emit(GameState.player_name, seed_value)
	NpcWorld.generate_world()

	_started = true
	GameClock.start()
	EventBus.world_log_added.emit("新的一生开始了。")

	# 出生事件立即出现，避免玩家开局干等一分钟。
	EventDirector.advance_year()


## 每个游戏年由 GameClock 触发一次。
func _on_year_tick() -> void:
	if not _started or GameState.is_dead:
		return

	GameState.advance_year()
	if GameState.is_dead:
		return

	NpcWorld.advance_year()
	EventDirector.advance_year()


## 死亡后停止时间；排行榜/结算由 SaveService 与 UI 各自监听 player_died。
func _on_player_died(_summary: Dictionary) -> void:
	if _finished:
		return
	_finished = true
	_started = false
	GameClock.stop()


## 冒烟测试/调试用：不经过真实时间，直接推进一年。
func debug_step_year() -> void:
	if GameState.is_dead:
		return
	GameState.advance_year()
	if GameState.is_dead:
		return
	NpcWorld.advance_year()
	EventDirector.advance_year()


func is_run_active() -> bool:
	return _started and not GameState.is_dead
