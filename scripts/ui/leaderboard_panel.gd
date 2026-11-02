extends Control
## 排行榜：按享年从大到小展示本地记录（Top N 由配置决定）。

var _list_box: VBoxContainer


func _ready() -> void:
	UITheme.apply(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("ui_modal")
	_build()
	EventBus.leaderboard_updated.connect(_on_leaderboard_updated)
	visible = false


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	UITheme.full_rect(dim)

	var center := CenterContainer.new()
	add_child(center)
	UITheme.full_rect(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 560)
	panel.add_theme_stylebox_override("panel", UITheme.panel_style(UITheme.COLOR_PANEL, UITheme.COLOR_ACCENT, 14, 2))
	center.add_child(panel)

	var margin := UITheme.margin_container(24)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)

	var title := UITheme.label("排行榜 · 享年", 26, UITheme.COLOR_ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_button := UITheme.button("关闭  Esc", 14)
	close_button.custom_minimum_size = Vector2(110, 34)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	box.add_child(columns)
	columns.add_child(_column_label("名次", 52))
	columns.add_child(_column_label("名字", 120))
	columns.add_child(_column_label("享年", 66))
	columns.add_child(_column_label("死因", 100))
	columns.add_child(_column_label("墓志铭", 0, true))

	box.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 8)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_box)

	var footer := UITheme.label("记录保存在 user://leaderboard.json，按年龄从大到小排序。", 11, UITheme.COLOR_DIM)
	box.add_child(footer)


func _column_label(text: String, width: float, expand: bool = false) -> Label:
	var label := UITheme.label(text, 12, UITheme.COLOR_DIM)
	label.custom_minimum_size = Vector2(width, 0)
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func open() -> void:
	_rebuild()
	show()


func _rebuild() -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()

	var entries := SaveService.get_leaderboard()
	if entries.is_empty():
		var empty := UITheme.wrapped_label("还没有任何记录。去活一生，留下你的享年。", 15, UITheme.COLOR_DIM)
		_list_box.add_child(empty)
		return

	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_list_box.add_child(row)

		var rank := UITheme.label("%02d" % (i + 1), 14, UITheme.COLOR_ACCENT if i < 3 else UITheme.COLOR_DIM)
		rank.custom_minimum_size = Vector2(52, 0)
		row.add_child(rank)

		var name_label := UITheme.label(str(entry.get("player_name", "无名者")), 14)
		name_label.custom_minimum_size = Vector2(120, 0)
		row.add_child(name_label)

		var age_label := UITheme.label("%d 岁" % int(entry.get("age", 0)), 15, UITheme.COLOR_WARN)
		age_label.custom_minimum_size = Vector2(66, 0)
		row.add_child(age_label)

		var cause_label := UITheme.label(str(entry.get("cause", "")), 13, UITheme.COLOR_DIM)
		cause_label.custom_minimum_size = Vector2(100, 0)
		row.add_child(cause_label)

		var epitaph := UITheme.wrapped_label(str(entry.get("epitaph", "")), 12, UITheme.COLOR_TEXT)
		epitaph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(epitaph)


func _on_leaderboard_updated(_entries: Array) -> void:
	if visible:
		_rebuild()


func close() -> void:
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
