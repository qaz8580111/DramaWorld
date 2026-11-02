extends Control
## NPC 详情面板：显示最近被交谈 NPC 的身份、好感、状态与命运轨迹。

var _current_id: String = ""
var _name_label: Label
var _basic_label: Label
var _opinion_label: Label
var _state_label: Label
var _traits_label: Label
var _flags_label: Label
var _fate_box: VBoxContainer


func _ready() -> void:
	UITheme.apply(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	EventBus.npc_inspected.connect(_on_npc_inspected)
	EventBus.npc_fate_changed.connect(_on_npc_fate_changed)
	EventBus.npc_removed.connect(_on_npc_removed)
	EventBus.run_started.connect(_on_run_started)
	visible = false


func _build() -> void:
	var panel := PanelContainer.new()
	UITheme.apply_panel(panel, UITheme.COLOR_PANEL, UITheme.COLOR_ACCENT_DIM)
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -380.0
	panel.offset_top = 120.0
	panel.offset_right = -16.0
	panel.offset_bottom = -120.0

	var margin := UITheme.margin_container(16)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)

	_name_label = UITheme.label("NPC", 22, UITheme.COLOR_ACCENT)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_name_label)

	var close_button := UITheme.button("关闭", 12)
	close_button.custom_minimum_size = Vector2(62, 28)
	close_button.pressed.connect(hide)
	header.add_child(close_button)

	_basic_label = UITheme.label("", 13, UITheme.COLOR_DIM)
	box.add_child(_basic_label)

	_opinion_label = UITheme.label("", 13, UITheme.COLOR_TEXT)
	box.add_child(_opinion_label)

	_state_label = UITheme.label("", 12, UITheme.COLOR_DIM)
	box.add_child(_state_label)

	_traits_label = UITheme.label("", 12, UITheme.COLOR_DIM)
	box.add_child(_traits_label)

	_flags_label = UITheme.wrapped_label("", 12, UITheme.COLOR_WARN)
	box.add_child(_flags_label)

	box.add_child(HSeparator.new())
	box.add_child(UITheme.label("命运轨迹", 14, UITheme.COLOR_DIM))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_fate_box = VBoxContainer.new()
	_fate_box.add_theme_constant_override("separation", 6)
	_fate_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_fate_box)

	var hint := UITheme.label("按 Esc 关闭 · 每年与同一人交谈只生效一次", 10, UITheme.COLOR_DIM)
	box.add_child(hint)


func _on_npc_inspected(npc_id: String) -> void:
	_current_id = npc_id
	if not _refresh():
		hide()


func _on_npc_fate_changed(npc_id: String, _npc_name: String, _fate_title: String) -> void:
	if visible and npc_id == _current_id:
		_refresh()


func _on_npc_removed(npc_id: String) -> void:
	if npc_id == _current_id:
		hide()


func _on_run_started(_player_name: String, _seed: int) -> void:
	_current_id = ""
	hide()


func _refresh() -> bool:
	var npc := NpcWorld.get_npc(_current_id)
	if npc.is_empty():
		return false

	_name_label.text = str(npc.get("name", "NPC"))
	_basic_label.text = "%s · %d 岁" % [str(npc.get("role", "")), int(npc.get("age", 0))]
	_opinion_label.text = "对你的好感：%d" % int(npc.get("opinion", 0))

	var health := int(round(float(npc.get("health", 0.0))))
	var mood := int(round(float(npc.get("mood", 0.0))))
	var wealth := int(round(float(npc.get("wealth", 0.0))))
	_state_label.text = "健康 %d ｜ 心情 %d ｜ 财富 %d" % [health, mood, wealth]

	var traits: Dictionary = npc.get("traits", {})
	_traits_label.text = "善良 %d ｜ 野心 %d ｜ 冒险 %d ｜ 魅力 %d" % [
		int(traits.get("kindness", 0)),
		int(traits.get("ambition", 0)),
		int(traits.get("risk", 0)),
		int(traits.get("charm", 0))
	]

	var flags: Array = npc.get("flags", [])
	if flags.is_empty():
		_flags_label.text = "标签：无"
	else:
		_flags_label.text = "标签：" + _join_flags(flags)

	for child in _fate_box.get_children():
		_fate_box.remove_child(child)
		child.queue_free()

	var fate_log: Array = npc.get("fate_log", [])
	if fate_log.is_empty():
		_fate_box.add_child(UITheme.wrapped_label("还没有值得记录的经历。", 12, UITheme.COLOR_DIM))
	else:
		for i in range(fate_log.size() - 1, -1, -1):
			var fate: Dictionary = fate_log[i]
			var text := "第 %d 年 · %s：%s" % [
				int(fate.get("year", 0)),
				str(fate.get("title", "")),
				str(fate.get("text", ""))
			]
			_fate_box.add_child(UITheme.wrapped_label(text, 12, UITheme.COLOR_TEXT))

	show()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()


func _join_flags(flags: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for flag in flags:
		parts.append(str(flag))
	return "、".join(parts)
