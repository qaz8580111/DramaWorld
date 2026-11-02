extends Node
## 玩家状态：年龄、属性、寿命、死亡判定与人生总结。
## 设计原则：这里只保存"玩家数据"，时间推进与事件编排交给 GameDirector。

const STAT_KEYS := ["health", "constitution", "wealth", "mood", "reputation", "karma"]

## 意外死亡的死因描述，按"life"随机流抽取。
const ACCIDENT_CAUSES := ["一场急病", "意外事故", "旧伤发作", "高烧不退", "摔了一跤"]

var player_name: String = "无名者"
var age: int = 0
var stats: Dictionary = {}
var lifespan_cap: int = 80
var base_seed: int = 0
var is_dead: bool = false
var death_cause: String = ""
## 低健康警告只播报一次，避免世界日志每年重复。
var _low_health_warned: bool = false


## 开始新的一生。必须在 RNGService.set_base_seed() 之后调用，保证寿命随机可复现。
func reset_run(new_name: String, new_seed: int) -> void:
	player_name = new_name.strip_edges()
	if player_name.is_empty():
		player_name = "无名者"

	base_seed = new_seed
	age = 0
	is_dead = false
	death_cause = ""
	_low_health_warned = false

	var start_stats: Dictionary = ConfigService.get_value("start_stats", {})
	stats = {}
	for key in STAT_KEYS:
		stats[key] = float(start_stats.get(key, 50.0))

	lifespan_cap = _roll_lifespan()

	EventBus.stats_changed.emit(stats.duplicate())


## 寿命 = 基础 + 体质权重 + 因果权重 + 随机浮动，再夹在上下限内。
func _roll_lifespan() -> int:
	var cfg: Dictionary = ConfigService.get_value("lifespan", {})
	var rng := RNGService.stream("life")
	var value := float(cfg.get("base", 72))
	value += float(stats.get("constitution", 50.0)) * float(cfg.get("constitution_weight", 0.26))
	value += float(stats.get("karma", 50.0)) * float(cfg.get("karma_weight", 0.10))
	value += float(rng.randi_range(int(cfg.get("random_min", 2)), int(cfg.get("random_max", 12))))
	return int(clampf(value, float(cfg.get("min", 35)), float(cfg.get("max", 120))))


## 推进一年：年龄 +1、自然漂移、意外判定、死亡判定。
func advance_year() -> void:
	if is_dead:
		return

	age += 1
	_apply_natural_drift()

	EventBus.year_advanced.emit(age)
	EventBus.stats_changed.emit(stats.duplicate())

	# 自然衰减也可能把健康拖到 0，必须在这里判定，否则会漏死。
	if float(stats.get("health", 0.0)) <= 0.0:
		_die("身体崩溃")
		return
	if age >= lifespan_cap:
		_die("寿终正寝")
		return

	_roll_accident()


## 自然漂移：硬核模式下 18 岁起健康持续下降；低健康会额外恶化。
func _apply_natural_drift() -> void:
	var drift: Dictionary = ConfigService.get_value("drift", {})
	var decline_start := int(drift.get("health_decline_start_age", 18))
	if age >= decline_start:
		var constitution := float(stats.get("constitution", 50.0))
		var factor := 1.0 - constitution / 100.0 * float(drift.get("constitution_factor", 0.5))
		stats["health"] -= float(drift.get("health_decline_per_year", 1.1)) * factor

	# 低健康进入持续恶化：越虚弱掉得越快，形成"扛不住就真的扛不住"。
	var mortality: Dictionary = ConfigService.get_value("mortality", {})
	var threshold := float(mortality.get("low_health_threshold", 35.0))
	if float(stats.get("health", 0.0)) < threshold:
		stats["health"] -= float(mortality.get("low_health_drain_per_year", 2.5))
		if not _low_health_warned:
			_low_health_warned = true
			EventBus.world_log_added.emit("你的身体开始撑不住了，健康在持续恶化。")

	# 心情向 50 靠拢，避免长期极值导致数值僵死。
	var mood_revert := float(drift.get("mood_revert_speed", 1.2))
	var mood := float(stats.get("mood", 50.0))
	if mood > 50.0:
		stats["mood"] = maxf(50.0, mood - mood_revert)
	elif mood < 50.0:
		stats["mood"] = minf(50.0, mood + mood_revert)

	_clamp_stats()


## 意外死亡：基础概率 + 年龄加成 + 低健康加成，硬核模式下不再是"必然老死"。
func _roll_accident() -> void:
	var mortality: Dictionary = ConfigService.get_value("mortality", {})
	var rng := RNGService.stream("life")

	var chance := float(mortality.get("accident_base_chance", 0.0015))
	var age_start := float(mortality.get("accident_age_start", 45.0))
	chance += maxf(0.0, float(age) - age_start) * float(mortality.get("accident_age_chance", 0.0002))
	var health_start := float(mortality.get("accident_health_start", 50.0))
	chance += maxf(0.0, health_start - float(stats.get("health", health_start))) * float(mortality.get("accident_health_chance", 0.0018))
	chance = clampf(chance, 0.0, 0.6)

	if rng.randf() < chance:
		var cause: String = ACCIDENT_CAUSES[rng.randi_range(0, ACCIDENT_CAUSES.size() - 1)]
		_die(cause)


## 应用事件/选项带来的数值变化。
## 支持 lifespan_bonus（寿命修正），其余键视为属性增减。
func apply_effects(effects: Dictionary) -> void:
	for key in effects.keys():
		var value: Variant = effects[key]
		if key == "lifespan_bonus":
			lifespan_cap += int(value)
		elif STAT_KEYS.has(str(key)):
			stats[str(key)] = float(stats.get(str(key), 0.0)) + float(value)
		else:
			push_warning("未知效果键：%s" % str(key))

	_clamp_stats()
	EventBus.stats_changed.emit(stats.duplicate())

	if float(stats.get("health", 0.0)) <= 0.0:
		_die("身体崩溃")
	elif age >= lifespan_cap:
		_die("寿终正寝")


func _clamp_stats() -> void:
	for key in STAT_KEYS:
		stats[key] = clampf(float(stats.get(key, 0.0)), 0.0, 100.0)
	# 财富允许更宽的范围，但仍然限制在合理区间。
	stats["wealth"] = clampf(float(stats.get("wealth", 0.0)), -100.0, 300.0)


## 死亡：只执行一次，随后广播总结，存档服务与 UI 各自响应。
func _die(cause: String) -> void:
	if is_dead:
		return
	is_dead = true
	death_cause = cause
	EventBus.player_died.emit(build_summary())


## 事件致死的公共入口：死因由危机判定组合好（含隐患回溯的完整因果链）。
func die_by_event(cause: String) -> void:
	_die(cause)


## 生成死亡总结，供结算页与排行榜使用。
func build_summary() -> Dictionary:
	return {
		"player_name": player_name,
		"age": age,
		"cause": death_cause,
		"lifespan_cap": lifespan_cap,
		"epitaph": _make_epitaph(),
		"stats": stats.duplicate(),
		"key_choices": ActionLedger.build_review(6),
		"seed": base_seed,
		"timestamp": Time.get_unix_time_from_system()
	}


## 根据因果/声望/心情生成一句墓志铭。
func _make_epitaph() -> String:
	var karma := float(stats.get("karma", 50.0))
	var reputation := float(stats.get("reputation", 0.0))
	var mood := float(stats.get("mood", 50.0))

	if karma >= 75.0 and reputation >= 60.0:
		return "你一生温厚，离去时有许多人低声念你的名字。"
	if karma <= 25.0:
		return "你走过许多路，也留下不少难以抹平的伤痕。"
	if reputation >= 75.0:
		return "世人记住了你的名字，也记住了你做过的那些事。"
	if mood >= 75.0:
		return "你未必显赫，但大多数日子都笑得真心。"
	if age >= lifespan_cap:
		return "你活到了尽头，像一盏慢慢燃尽的灯。"
	return "你的一生短暂，却也在别人的故事里留下了痕迹。"
