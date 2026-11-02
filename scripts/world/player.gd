extends CharacterBody2D
## 玩家角色：仅负责 2D 移动与边界约束；人生数值由 GameState 管理。

@export var speed: float = 240.0
## 由 LifeWorld 在 _ready() 时按世界大小设置。
var bounds: Rect2 = Rect2(40, 40, 1520, 1120)


func _ready() -> void:
	z_index = 2


func _physics_process(_delta: float) -> void:
	if not GameDirector.is_run_active() or EventDirector.has_active_event() or _has_modal_open():
		velocity = Vector2.ZERO
		return

	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = direction * speed
	move_and_slide()

	# 简单边界约束：不依赖碰撞墙体，先保证角色不会走出世界。
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.y = clampf(position.y, bounds.position.y, bounds.end.y)


func _has_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("ui_modal"):
		if node is Control and node.visible:
			return true
	return false
