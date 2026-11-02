extends Node2D
## 2D 世界：绘制占位村庄、生成/移除 NPC 场景角色、处理与世界交互。
## 所有 NPC 数据由 NpcWorld 维护，这里只做表现与输入。

const WORLD_RECT := Rect2(0, 0, 1600, 1200)
const NPC_ACTOR_SCRIPT := preload("res://scripts/world/npc_actor.gd")

@onready var player: CharacterBody2D = $Player

var _npc_actors: Dictionary = {}
var _trees: Array[Vector2] = []
var _houses: Array[Rect2] = []


func _ready() -> void:
	player.bounds = WORLD_RECT.grow(-48)
	player.position = Vector2(800, 600)
	_build_decor()
	EventBus.npc_spawned.connect(_on_npc_spawned)
	EventBus.npc_removed.connect(_on_npc_removed)
	EventBus.run_started.connect(_on_run_started)


func _draw() -> void:
	# 纵向渐变地面：用条带近似，避免额外贴图。
	var bands := 24
	var band_height := WORLD_RECT.size.y / bands
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var color := Color("12271e").lerp(Color("08120e"), t)
		draw_rect(Rect2(0, i * band_height, WORLD_RECT.size.x, band_height + 2.0), color)

	# 村庄主干道，帮助玩家建立空间感。
	draw_line(Vector2(220, 600), Vector2(1400, 600), Color(0.22, 0.28, 0.22, 0.55), 10.0)
	draw_line(Vector2(800, 200), Vector2(800, 1040), Color(0.22, 0.28, 0.22, 0.4), 6.0)

	for house in _houses:
		draw_rect(house, Color("1d2b23"))
		var roof := PackedVector2Array([
			Vector2(house.position.x - 6, house.position.y),
			Vector2(house.position.x + house.size.x / 2.0, house.position.y - 26),
			Vector2(house.end.x + 6, house.position.y)
		])
		draw_colored_polygon(roof, Color("3a4b3c"))
		draw_rect(Rect2(house.position + Vector2(house.size.x / 2.0 - 7, house.size.y - 18), Vector2(14, 18)), Color("0a1510"))

	for tree in _trees:
		draw_circle(tree + Vector2(0, 4), 14.0, Color(0.03, 0.08, 0.05, 0.5))
		draw_circle(tree, 11.0, Color("23402c"))
		draw_circle(tree + Vector2(-4, -4), 6.0, Color("2e5338"))

	# 世界边界提示。
	draw_rect(WORLD_RECT, Color(0.35, 0.75, 0.55, 0.35), false, 2.0)


func _build_decor() -> void:
	_trees.clear()
	_houses.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261031

	for i in range(40):
		_trees.append(Vector2(
			rng.randf_range(90, WORLD_RECT.size.x - 90),
			rng.randf_range(90, WORLD_RECT.size.y - 90)
		))
	for i in range(6):
		_houses.append(Rect2(
			rng.randf_range(160, 1300),
			rng.randf_range(320, 900),
			rng.randf_range(70, 110),
			rng.randf_range(50, 80)
		))


func _on_npc_spawned(npc_id: String) -> void:
	if _npc_actors.has(npc_id):
		return
	var data := NpcWorld.get_npc(npc_id)
	if data.is_empty():
		return

	var actor: Node2D = NPC_ACTOR_SCRIPT.new()
	actor.name = "Npc_%s" % npc_id
	actor.setup(data)
	actor.position = _position_for(npc_id)
	add_child(actor)
	_npc_actors[npc_id] = actor


func _on_npc_removed(npc_id: String) -> void:
	var actor: Variant = _npc_actors.get(npc_id)
	if actor is Node2D:
		actor.queue_free()
	_npc_actors.erase(npc_id)


func _on_run_started(_player_name: String, _seed: int) -> void:
	for actor in _npc_actors.values():
		if actor is Node2D:
			actor.queue_free()
	_npc_actors.clear()
	player.position = Vector2(800, 600)


## 用 NPC 编号做稳定布局，避免每次显示位置跳变。
func _position_for(npc_id: String) -> Vector2:
	var index := int(npc_id.get_slice("_", 1))
	var col := index % 7
	var row := int(index / 7) % 8
	return Vector2(
		190.0 + col * 185.0 + float((index * 13) % 40),
		230.0 + row * 105.0 + float((index * 7) % 30)
	)


func _unhandled_input(event: InputEvent) -> void:
	if not GameDirector.is_run_active():
		return
	if EventDirector.has_active_event() or _has_modal_open():
		return

	if event.is_action_pressed("interact"):
		var npc_id := _find_nearest_npc()
		if npc_id.is_empty():
			return
		NpcWorld.player_interacted(npc_id)
		EventBus.npc_inspected.emit(npc_id)
		get_viewport().set_input_as_handled()


func _find_nearest_npc() -> String:
	var nearest_id := ""
	var nearest_distance := 110.0
	for npc_id in _npc_actors.keys():
		var actor: Variant = _npc_actors[npc_id]
		if not (actor is Node2D):
			continue
		var distance: float = actor.global_position.distance_to(player.global_position)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest_id = str(npc_id)
	return nearest_id


func _has_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("ui_modal"):
		if node is Control and node.visible:
			return true
	return false
