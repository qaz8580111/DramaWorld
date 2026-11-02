extends Node
## 游戏时钟：现实 1 分钟 = 游戏 1 年（默认），可调倍率。
## 只负责时间累计与"年跳"信号，不处理玩家/NPC 逻辑，避免职责混杂。

var _running: bool = false
var _elapsed_in_year: float = 0.0
var _speed: float = 1.0
var _user_paused: bool = false
var _event_paused: bool = false


func _process(delta: float) -> void:
	if not _running or is_paused():
		return

	var year_seconds := ConfigService.seconds_per_year()
	_elapsed_in_year += delta * _speed

	# while 循环兼容低帧率/高倍率：一次跨过多个年界也不会漏结算。
	var guard := 0
	while _elapsed_in_year >= year_seconds and guard < 8:
		_elapsed_in_year -= year_seconds
		guard += 1
		EventBus.year_tick.emit()
		# 年结算可能触发事件暂停或死亡，此时立即停止推进。
		if not _running or is_paused():
			break


## 新一局开始：清空进度并允许推进。
func start() -> void:
	_running = true
	_user_paused = false
	_event_paused = false
	_emit_state()


## 停止计时（死亡或回到开始页）。
func stop() -> void:
	_running = false
	_emit_state()


func reset() -> void:
	_running = false
	_elapsed_in_year = 0.0
	_speed = 1.0
	_user_paused = false
	_event_paused = false
	_emit_state()


func set_speed(new_speed: float) -> void:
	_speed = clampf(new_speed, 0.25, 8.0)
	_emit_state()


func toggle_user_pause() -> void:
	_user_paused = not _user_paused
	_emit_state()


## 直接跳到下一年（4× 速度时由 HUD 提供入口）。
## 暂停、死亡或未开局时不做任何事，避免误触推进。
func skip_to_next_year() -> void:
	if not _running or is_paused():
		return
	_elapsed_in_year = 0.0
	EventBus.year_tick.emit()


## 事件弹出时冻结时间；注意这不是 SceneTree 暂停。
func pause_for_event() -> void:
	_event_paused = true
	_emit_state()


## 事件结算后恢复（手动暂停仍然保留）。
func resume_event() -> void:
	_event_paused = false
	_emit_state()


func is_paused() -> bool:
	return _user_paused or _event_paused


func is_event_paused() -> bool:
	return _event_paused


func is_running() -> bool:
	return _running


func get_speed() -> float:
	return _speed


## 当前年份进度 0.0 ~ 1.0，供 HUD 进度条使用。
func progress() -> float:
	return clampf(_elapsed_in_year / ConfigService.seconds_per_year(), 0.0, 1.0)


func _emit_state() -> void:
	EventBus.clock_state_changed.emit(is_paused(), _speed)
