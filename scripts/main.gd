extends Node2D
## 主场景控制器：只负责把各 UI 的意图连到全局服务，并协调模态面板开关。

@onready var _start_screen: Control = $UILayer/StartScreen
@onready var _hud: Control = $UILayer/HUD
@onready var _event_card: Control = $UILayer/EventCard
@onready var _leaderboard_panel: Control = $UILayer/LeaderboardPanel
@onready var _death_summary: Control = $UILayer/DeathSummary
@onready var _npc_panel: Control = $UILayer/NpcPanel


func _ready() -> void:
	_start_screen.start_requested.connect(_on_start_requested)
	_hud.leaderboard_requested.connect(_on_leaderboard_requested)
	_death_summary.leaderboard_requested.connect(_on_leaderboard_requested)
	EventBus.run_started.connect(_on_run_started)
	EventBus.player_died.connect(_on_player_died)


func _on_start_requested(player_name: String) -> void:
	GameDirector.start_new_life(player_name)


func _on_leaderboard_requested() -> void:
	_npc_panel.hide()
	_leaderboard_panel.open()


func _on_run_started(_player_name: String, _seed: int) -> void:
	_start_screen.hide()
	_death_summary.hide()
	_leaderboard_panel.hide()
	_npc_panel.hide()
	_event_card.hide()
	_hud.show()


func _on_player_died(_summary: Dictionary) -> void:
	_npc_panel.hide()
