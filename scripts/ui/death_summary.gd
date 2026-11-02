extends Control
## 死亡结算：展示享年、死因、墓志铭、最终属性与关键选择。

signal leaderboard_requested

var _title_label: Label
var _summary_label: Label
var _epitaph_label: Label
var _stats_label: Label
var _choices_box: VBoxContainer


func _ready() -> void:
	UITheme.apply(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("ui_modal")
	_build()
	EventBus.player_died.connect(_on_player_died)
	EventBus.run_started.connect(_on_run_started)
	visible = false


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.01, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	UITheme.full_rect(dim)

	var center := CenterContainer.new()
	add_child(center)
	UITheme.full_rect(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(840, 600)
	panel.add_theme_stylebox_override("panel", UITheme.panel_style(UITheme.COLOR_PANEL, UITheme.COLOR_DANGER, 14, 2))
	center.add_child(panel)

	var margin := UITheme.margin_container(28)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	_title_label = UITheme.label("你的一生结束了", 30, UITheme.COLOR_DANGER)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title_label)

	_summary_label = UITheme.label("", 16, UITheme.COLOR_WARN)
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_summary_label)

	_epitaph_label = UITheme.wrapped_label("", 15, UITheme.COLOR_TEXT)
	_epitaph_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_epitaph_label.custom_minimum_size = Vector2(760, 50)
	box.add_child(_epitaph_label)

	box.add_child(HSeparator.new())

	var stats_title := UITheme.label("最终状态", 14, UITheme.COLOR_DIM)
	box.add_child(stats_title)

	_stats_label = UITheme.wrapped_label("", 13, UITheme.COLOR_TEXT)
	box.add_child(_stats_label)

	var choices_title := UITheme.label("关键选择", 14, UITheme.COLOR_DIM)
	box.add_child(choices_title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 150)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 5)
	_choices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_choices_box)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)

	var restart_button := UITheme.button("再来一生", 17, true)
	restart_button.custom_minimum_size = Vector2(180, 46)
	restart_button.pressed.connect(_on_restart_pressed)
	buttons.add_child(restart_button)

	var leaderboard_button := UITheme.button("查看排行榜", 17)
	leaderboard_button.custom_minimum_size = Vector2(180, 46)
	leaderboard_button.pressed.connect(func() -> void: leaderboard_requested.emit())
	buttons.add_child(leaderboard_button)


func _on_player_died(summary: Dictionary) -> void:
	var age := int(summary.get("age", 0))
	var cause := str(summary.get("cause", ""))
	_summary_label.text = "享年 %d 岁 · %s" % [age, cause]
	_epitaph_label.text = str(summary.get("epitaph", ""))

	var stats: Dictionary = summary.get("stats", {})
	_stats_label.text = "健康 %d ｜ 体质 %d ｜ 财富 %d ｜ 心情 %d ｜ 声望 %d ｜ 因果 %d" % [
		int(round(float(stats.get("health", 0.0)))),
		int(round(float(stats.get("constitution", 0.0)))),
		int(round(float(stats.get("wealth", 0.0)))),
		int(round(float(stats.get("mood", 0.0)))),
		int(round(float(stats.get("reputation", 0.0)))),
		int(round(float(stats.get("karma", 0.0))))
	]

	for child in _choices_box.get_children():
		_choices_box.remove_child(child)
		child.queue_free()

	var choices: Array = summary.get("key_choices", [])
	if choices.is_empty():
		_choices_box.add_child(UITheme.wrapped_label("这一生没有留下特别重大的选择。", 13, UITheme.COLOR_DIM))
	else:
		for choice in choices:
			var text := "第 %d 年 · %s → %s" % [
				int(choice.get("year", 0)),
				str(choice.get("event_title", "")),
				str(choice.get("choice_text", ""))
			]
			_choices_box.add_child(UITheme.wrapped_label(text, 13, UITheme.COLOR_TEXT))

	show()


func _on_restart_pressed() -> void:
	hide()
	GameDirector.start_new_life(GameState.player_name)


func _on_run_started(_player_name: String, _seed: int) -> void:
	hide()
