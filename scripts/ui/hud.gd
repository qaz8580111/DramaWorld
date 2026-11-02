extends Control
## HUD：年龄/年份/属性/时间倍率/世界动态。
## 只读游戏状态并发出 UI 意图，不直接推进游戏逻辑。

signal leaderboard_requested

const STAT_ROWS := {
	"health": {"title": "健康", "color": Color("57d39b"), "max": 100.0},
	"constitution": {"title": "体质", "color": Color("6bb7d9"), "max": 100.0},
	"wealth": {"title": "财富", "color": Color("e8b460"), "max": 300.0},
	"mood": {"title": "心情", "color": Color("c78ae0"), "max": 100.0},
	"reputation": {"title": "声望", "color": Color("6bd9c4"), "max": 100.0},
	"karma": {"title": "因果", "color": Color("d98a8a"), "max": 100.0}
}

var _name_label: Label
var _age_label: Label
var _info_label: Label
var _year_bar: ProgressBar
var _pause_button: Button
var _skip_button: Button
var _log_box: VBoxContainer
var _stat_values: Dictionary = {}
var _stat_bars: Dictionary = {}
var _speed_buttons: Dictionary = {}


func _ready() -> void:
	UITheme.apply(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_connect_signals()
	visible = false


func _build() -> void:
	_build_top_panel()
	_build_stats_panel()
	_build_log_panel()

	var leaderboard_button := UITheme.button("排行榜  L", 14)
	leaderboard_button.focus_mode = Control.FOCUS_NONE
	leaderboard_button.pressed.connect(func() -> void: leaderboard_requested.emit())
	add_child(leaderboard_button)
	_place(leaderboard_button, 1.0, 0.0, 1.0, 0.0, -196.0, 16.0, -16.0, 62.0)


func _build_top_panel() -> void:
	var panel := PanelContainer.new()
	UITheme.apply_panel(panel)
	add_child(panel)
	_place(panel, 0.0, 0.0, 0.0, 0.0, 16.0, 16.0, 448.0, 140.0)

	var margin := UITheme.margin_container(12)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)

	_name_label = UITheme.label("无名者", 20, UITheme.COLOR_ACCENT)
	header.add_child(_name_label)
	header.add_child(UITheme.spacer())
	_age_label = UITheme.label("0 岁", 18)
	header.add_child(_age_label)

	_info_label = UITheme.label("第 1 年 · 寿命：未知", 12, UITheme.COLOR_DIM)
	box.add_child(_info_label)

	var clock_row := HBoxContainer.new()
	clock_row.add_theme_constant_override("separation", 6)
	box.add_child(clock_row)

	_year_bar = UITheme.progress_bar(0.0, 1.0, UITheme.COLOR_ACCENT, 8)
	_year_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clock_row.add_child(_year_bar)

	var speed_group := ButtonGroup.new()
	for speed in [1.0, 2.0, 4.0]:
		var speed_button := UITheme.button("%d×" % int(speed), 13)
		speed_button.toggle_mode = true
		speed_button.button_group = speed_group
		speed_button.custom_minimum_size = Vector2(40, 24)
		speed_button.focus_mode = Control.FOCUS_NONE
		speed_button.pressed.connect(_on_speed_pressed.bind(speed))
		clock_row.add_child(speed_button)
		_speed_buttons[speed] = speed_button
	_speed_buttons[1.0].button_pressed = true

	_pause_button = UITheme.button("暂停时间", 13)
	_pause_button.custom_minimum_size = Vector2(84, 24)
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.pressed.connect(func() -> void: GameClock.toggle_user_pause())
	clock_row.add_child(_pause_button)

	# 只在 4× 速度下出现，避免低频倍率被误用成"跳年"。
	_skip_button = UITheme.button("下一年", 13)
	_skip_button.custom_minimum_size = Vector2(72, 24)
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.visible = false
	_skip_button.pressed.connect(func() -> void: GameClock.skip_to_next_year())
	clock_row.add_child(_skip_button)


func _build_stats_panel() -> void:
	var panel := PanelContainer.new()
	UITheme.apply_panel(panel)
	add_child(panel)
	_place(panel, 0.0, 0.0, 0.0, 0.0, 16.0, 152.0, 300.0, 430.0)

	var margin := UITheme.margin_container(12)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	margin.add_child(box)

	box.add_child(UITheme.label("状态", 15, UITheme.COLOR_DIM))

	for key in STAT_ROWS.keys():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		box.add_child(row)

		var config: Dictionary = STAT_ROWS[key]
		var name_label := UITheme.label(str(config["title"]), 12, UITheme.COLOR_DIM)
		name_label.custom_minimum_size = Vector2(38, 0)
		row.add_child(name_label)

		var bar := UITheme.progress_bar(0.0, float(config["max"]), config["color"], 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		_stat_bars[key] = bar

		var value_label := UITheme.label("0", 12)
		value_label.custom_minimum_size = Vector2(34, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)
		_stat_values[key] = value_label


func _build_log_panel() -> void:
	var panel := PanelContainer.new()
	UITheme.apply_panel(panel)
	add_child(panel)
	_place(panel, 0.0, 1.0, 0.0, 1.0, 16.0, -220.0, 448.0, -16.0)

	var margin := UITheme.margin_container(12)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	margin.add_child(box)

	box.add_child(UITheme.label("世界动态", 14, UITheme.COLOR_DIM))

	_log_box = VBoxContainer.new()
	_log_box.add_theme_constant_override("separation", 2)
	_log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log_box)


func _connect_signals() -> void:
	EventBus.stats_changed.connect(_on_stats_changed)
	EventBus.year_advanced.connect(_on_year_advanced)
	EventBus.clock_state_changed.connect(_on_clock_state_changed)
	EventBus.world_log_added.connect(_append_log)
	EventBus.run_started.connect(_on_run_started)
	EventBus.player_died.connect(_on_player_died)


func _on_speed_pressed(speed: float) -> void:
	GameClock.set_speed(speed)


func _on_run_started(_player_name: String, _seed: int) -> void:
	visible = true
	_name_label.text = GameState.player_name
	_age_label.text = "0 岁"
	_info_label.text = "第 1 年 · 寿命：未知"
	_pause_button.disabled = false
	_clear_log()
	_on_stats_changed(GameState.stats)
	_on_clock_state_changed(GameClock.is_paused(), GameClock.get_speed())


func _on_stats_changed(stats: Dictionary) -> void:
	for key in STAT_ROWS.keys():
		var value := float(stats.get(key, 0.0))
		var config: Dictionary = STAT_ROWS[key]
		_stat_bars[key].max_value = float(config["max"])
		_stat_bars[key].value = clampf(value, 0.0, float(config["max"]))
		_stat_values[key].text = str(int(round(value)))


func _on_year_advanced(age: int) -> void:
	_age_label.text = "%d 岁" % age
	_update_info()


func _on_clock_state_changed(paused: bool, speed: float) -> void:
	if _pause_button != null:
		_pause_button.text = "继续时间" if paused else "暂停时间"
	for speed_value in _speed_buttons.keys():
		_speed_buttons[speed_value].button_pressed = is_equal_approx(float(speed_value), speed)
	if _skip_button != null:
		_skip_button.visible = speed >= 4.0 and not paused and not GameState.is_dead
	_update_info()


func _update_info() -> void:
	if _info_label == null:
		return
	if GameState.is_dead:
		_info_label.text = "已故 · 享年 %d 岁" % GameState.age
		return
	_info_label.text = "第 %d 年 · 寿命：未知 · 时间 ×%.0f" % [GameState.age + 1, GameClock.get_speed()]


func _on_player_died(_summary: Dictionary) -> void:
	_pause_button.disabled = true
	if _skip_button != null:
		_skip_button.visible = false
	_age_label.text = "享年 %d 岁" % GameState.age
	_update_info()


func _process(_delta: float) -> void:
	if visible and _year_bar != null:
		_year_bar.value = GameClock.progress()


func _append_log(text: String) -> void:
	if _log_box == null:
		return
	var log_label := UITheme.wrapped_label(text, 11, UITheme.COLOR_DIM)
	_log_box.add_child(log_label)
	while _log_box.get_child_count() > 7:
		var oldest := _log_box.get_child(0)
		_log_box.remove_child(oldest)
		oldest.queue_free()


func _clear_log() -> void:
	if _log_box == null:
		return
	for child in _log_box.get_children():
		_log_box.remove_child(child)
		child.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or GameState.is_dead:
		return
	if _has_modal_open():
		return

	if event.is_action_pressed("open_leaderboard"):
		leaderboard_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause_time"):
		if not EventDirector.has_active_event():
			GameClock.toggle_user_pause()
			get_viewport().set_input_as_handled()


func _has_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("ui_modal"):
		if node is Control and node.visible:
			return true
	return false


## 用锚点 + 偏移摆放控件：anchors 范围 0~1，offsets 为像素。
func _place(control: Control, al: float, at: float, ar: float, ab: float, left: float, top: float, right: float, bottom: float) -> void:
	control.anchor_left = al
	control.anchor_top = at
	control.anchor_right = ar
	control.anchor_bottom = ab
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom
