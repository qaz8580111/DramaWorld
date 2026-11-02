extends Node2D
## NPC 场景占位角色：只负责显示，数据来自 NpcWorld.get_npc()。
## 用纯绘制实现，不依赖美术资源，方便框架阶段验证。

var npc_id: String = ""
var _data: Dictionary = {}
var _name_label: Label


func setup(data: Dictionary) -> void:
	_data = data
	npc_id = str(data.get("id", ""))
	if is_inside_tree():
		_refresh_visuals()


func _ready() -> void:
	_name_label = Label.new()
	_name_label.position = Vector2(-44, -40)
	_name_label.size = Vector2(88, 18)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.add_theme_font_override("font", UITheme.base_font())
	_name_label.add_theme_font_size_override("font_size", 10)
	_name_label.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	add_child(_name_label)
	_refresh_visuals()


func _refresh_visuals() -> void:
	if _name_label != null:
		_name_label.text = str(_data.get("name", ""))
	queue_redraw()


func _draw() -> void:
	var color := Color.from_string(str(_data.get("color", "#8aa69a")), Color(0.54, 0.65, 0.6))
	var role := str(_data.get("role", "过客"))

	# 地面阴影 + 身体 + 头部，形成最简可辨认的角色轮廓。
	draw_circle(Vector2(0, 9), 8.0, Color(0, 0, 0, 0.25))
	draw_circle(Vector2(0, 2), 7.5, color)
	draw_circle(Vector2(0, -8), 5.0, color.lightened(0.25))

	# 家人/挚友用金色描边提示关系，对手用红色。
	if role == "家人" or role == "挚友":
		draw_arc(Vector2(0, 2), 10.0, 0.0, TAU, 18, Color(0.9, 0.75, 0.4, 0.8), 1.2)
	elif role == "对手":
		draw_arc(Vector2(0, 2), 10.0, 0.0, TAU, 18, Color(0.85, 0.35, 0.35, 0.8), 1.2)
