extends Control
## 开始页：输入名字，点击开始新的一生。首次进入时显示，之后由事件驱动隐藏。

signal start_requested(player_name: String)

var _name_edit: LineEdit
var _start_button: Button


func _ready() -> void:
	UITheme.apply(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("ui_modal")
	_build()
	EventBus.run_started.connect(_on_run_started)


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.035, 0.03, 0.97)
	add_child(dim)
	UITheme.full_rect(dim)

	var center := CenterContainer.new()
	add_child(center)
	UITheme.full_rect(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 430)
	panel.add_theme_stylebox_override("panel", UITheme.panel_style(UITheme.COLOR_PANEL, UITheme.COLOR_ACCENT, 14, 2))
	center.add_child(panel)

	var margin := UITheme.margin_container(30)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := UITheme.label("DramaWorld · 一生", 40, UITheme.COLOR_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var subtitle := UITheme.label("生存 · 选择 · 命运", 16, UITheme.COLOR_DIM)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	box.add_child(HSeparator.new())

	var intro := UITheme.wrapped_label(
		"现实 1 分钟 = 游戏 1 年。\n你会经历随机事件、做出选择，并影响身边 NPC 的命运。\n能活到多大，由身体、因果与运气共同决定。\n死亡后，享年会进入排行榜。",
		15,
		UITheme.COLOR_TEXT
	)
	box.add_child(intro)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	box.add_child(name_row)

	var name_label := UITheme.label("名字", 15, UITheme.COLOR_DIM)
	name_label.custom_minimum_size = Vector2(48, 0)
	name_row.add_child(name_label)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "无名者"
	_name_edit.custom_minimum_size = Vector2(0, 40)
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.add_theme_font_size_override("font_size", 16)
	_name_edit.text_submitted.connect(func(_text: String) -> void: _on_start_pressed())
	name_row.add_child(_name_edit)

	_start_button = UITheme.button("开始这一生", 18, true)
	_start_button.custom_minimum_size = Vector2(0, 48)
	_start_button.pressed.connect(_on_start_pressed)
	box.add_child(_start_button)

	var hint := UITheme.wrapped_label(
		"操作：WASD / 方向键移动，空格与 NPC 交谈，P 暂停，L 排行榜，事件按 1-4 选择。",
		12,
		UITheme.COLOR_DIM
	)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _on_start_pressed() -> void:
	if _start_button.disabled:
		return
	_start_button.disabled = true
	var player_name := _name_edit.text.strip_edges()
	if player_name.is_empty():
		player_name = "无名者"
	start_requested.emit(player_name)


func _on_run_started(_player_name: String, _seed: int) -> void:
	hide()
	_start_button.disabled = false
