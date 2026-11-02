extends Control
## 事件卡：全屏模态，暂停游戏时间，展示事件与选项，支持 1-4 快捷键与超时兜底。

var _event: EventDefinition = null
var _active: bool = false
var _title_label: Label
var _age_label: Label
var _desc_label: Label
var _choices_box: VBoxContainer
var _timer_bar: ProgressBar
var _timer_label: Label
var _hint_label: Label
var _time_left: float = 0.0
var _timeout_total: float = 0.0


func _ready() -> void:
	UITheme.apply(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("ui_modal")
	_build()
	EventBus.event_presented.connect(_on_event_presented)
	EventBus.event_resolved.connect(_on_event_resolved)
	EventBus.run_started.connect(_on_run_started)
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
	panel.custom_minimum_size = Vector2(880, 0)
	panel.add_theme_stylebox_override("panel", UITheme.panel_style(UITheme.COLOR_PANEL, UITheme.COLOR_ACCENT, 14, 2))
	center.add_child(panel)

	var margin := UITheme.margin_container(26)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)

	_title_label = UITheme.label("事件", 28, UITheme.COLOR_ACCENT)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)

	_age_label = UITheme.label("", 13, UITheme.COLOR_DIM)
	header.add_child(_age_label)

	_desc_label = UITheme.wrapped_label("", 17, UITheme.COLOR_TEXT)
	_desc_label.custom_minimum_size = Vector2(820, 70)
	box.add_child(_desc_label)

	box.add_child(HSeparator.new())

	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 9)
	box.add_child(_choices_box)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	box.add_child(footer)

	_timer_bar = UITheme.progress_bar(0.0, 1.0, UITheme.COLOR_WARN, 8)
	_timer_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timer_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(_timer_bar)

	_timer_label = UITheme.label("", 12, UITheme.COLOR_WARN)
	footer.add_child(_timer_label)

	_hint_label = UITheme.label("按 1-4 选择 · 超时将采用默认项", 12, UITheme.COLOR_DIM)
	box.add_child(_hint_label)


func _on_event_presented(event: Resource) -> void:
	var definition := event as EventDefinition
	if definition == null:
		return

	_event = definition
	_active = true
	_title_label.text = definition.title
	_age_label.text = "第 %d 年" % (GameState.age + 1)
	_desc_label.text = definition.description

	_clear_choices()
	for i in range(definition.choices.size()):
		var choice := definition.choices[i]
		var button := UITheme.button("%d. %s" % [i + 1, choice.text], 16)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 44)
		button.pressed.connect(_choose.bind(i))
		_choices_box.add_child(button)

	_timeout_total = ConfigService.event_timeout_seconds()
	_time_left = _timeout_total
	if _timeout_total > 0.0:
		_timer_bar.visible = true
		_timer_label.visible = true
		_timer_bar.max_value = _timeout_total
		_timer_bar.value = _time_left
		_timer_label.text = "剩余 %d 秒" % int(ceil(_time_left))
		_hint_label.text = "按 1-4 选择 · 超时将采用默认项"
	else:
		_timer_bar.visible = false
		_timer_label.visible = false
		_hint_label.text = "按 1-4 选择"

	show()


func _process(delta: float) -> void:
	if not visible or not _active or _event == null:
		return
	if _timeout_total <= 0.0:
		return

	_time_left = maxf(0.0, _time_left - delta)
	_timer_bar.value = _time_left
	_timer_label.text = "剩余 %d 秒" % int(ceil(_time_left))

	if _time_left <= 0.0:
		_active = false
		EventDirector.resolve_default()


func _choose(index: int) -> void:
	if not _active or _event == null:
		return
	if index < 0 or index >= _event.choices.size():
		return
	_active = false
	EventDirector.resolve_choice(index)


func _on_event_resolved(_record: Dictionary) -> void:
	_event = null
	_active = false
	_clear_choices()
	hide()


func _on_run_started(_player_name: String, _seed: int) -> void:
	_event = null
	_active = false
	_clear_choices()
	hide()


func _clear_choices() -> void:
	if _choices_box == null:
		return
	for child in _choices_box.get_children():
		_choices_box.remove_child(child)
		child.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _active or _event == null:
		return

	for i in range(4):
		if event.is_action_pressed("choice_%d" % (i + 1)):
			if i < _event.choices.size():
				_choose(i)
				get_viewport().set_input_as_handled()
			return
