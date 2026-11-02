extends Node
## 冒烟测试：不经过真实时间，用 debug_step_year() 快速模拟完整一生。
## 目标：
## 1. 验证事件池、NPC 世界、账本、死亡总结、排行榜能串起来；
## 2. 每一年若弹出事件，自动随机选择，直到玩家死亡或达到上限；
## 3. 关闭持久化，避免污染真实排行榜。
## 运行方式：
##   godot --headless --path . res://tests/smoke_test.tscn

const MAX_YEARS := 160


func _ready() -> void:
	SaveService.persistence_enabled = false

	print("==== DramaWorld 冒烟测试开始 ====")
	print("事件核：%d 种（含危机核 %d 种），因果类型：%d 种，涟漪类型：%d 种" % [
		EventGenerator.get_kernel_count() + EventGenerator.get_peril_kernel_count(),
		EventGenerator.get_peril_kernel_count(),
		EventGenerator.get_followup_kind_count(),
		EventGenerator.get_ripple_kind_count()
	])

	GameDirector.start_new_life("测试者")

	# 先解决出生事件，再验证 4× 下的"跳到下一年"。
	if EventDirector.has_active_event():
		var birth := EventDirector.get_active_event()
		print("出生事件：%s（选项 %d 个）" % [birth.title, birth.choices.size()])
		EventDirector.resolve_default()
	else:
		push_error("出生年没有弹出事件")
	GameClock.set_speed(4.0)
	var age_before_skip := GameState.age
	GameClock.skip_to_next_year()
	print("跳年验证：%d -> %d（4×）" % [age_before_skip, GameState.age])

	GameClock.stop()

	var iterations := 0
	var seen_events := 0
	var generated_events := 0
	var chain_events := 0
	var ripple_events := 0
	var peril_events := 0
	var bad_choice_events := 0
	var legacy_events := 0

	# iteration 上限只是防死循环；真正的结束条件是玩家死亡。
	while not GameState.is_dead and iterations < MAX_YEARS * 4:
		iterations += 1

		if EventDirector.has_active_event():
			var event := EventDirector.get_active_event()
			seen_events += 1
			if event.id.begins_with("proc_"):
				generated_events += 1
			elif event.id.begins_with("chain_"):
				chain_events += 1
			elif event.id.begins_with("ripple_"):
				ripple_events += 1
			elif event.id.begins_with("peril_"):
				peril_events += 1
			else:
				legacy_events += 1
			if event.choices.size() != 4:
				bad_choice_events += 1
			var choice_index := randi_range(0, event.choices.size() - 1)
			EventDirector.resolve_choice(choice_index)
			continue

		GameDirector.debug_step_year()

	# 允许最后一年的事件仍未结算时补一次，避免测试因事件暂停而提前结束。
	if EventDirector.has_active_event():
		EventDirector.resolve_default()

	var summary := GameState.build_summary()
	print("---- 模拟结束 ----")
	print("死亡标记：%s，死亡原因字段：%s" % [GameState.is_dead, GameState.death_cause])
	print("名字：%s" % str(summary.get("player_name", "")))
	print("享年：%d 岁" % int(summary.get("age", 0)))
	print("死因：%s" % str(summary.get("cause", "")))
	print("墓志铭：%s" % str(summary.get("epitaph", "")))
	print("寿命上限：%d" % int(summary.get("lifespan_cap", 0)))
	var final_stats: Dictionary = summary.get("stats", {})
	print("最终健康：%d" % int(final_stats.get("health", 0)))
	print("账本条目：%d" % ActionLedger.get_entries().size())
	print("本局事件数：%d（常规生成：%d，危机：%d，因果链：%d，NPC 涟漪：%d，旧池事件：%d）" % [
		seen_events, generated_events, peril_events, chain_events, ripple_events, legacy_events
	])
	print("生成器累计：%d，后果触发：%d，挂起后果：%d" % [
		EventGenerator.generated_count,
		ConsequenceLedger.triggered_count,
		ConsequenceLedger.pending_count()
	])
	print("隐患登记：%d，存活隐患：%d" % [
		HazardLedger.registered_count,
		HazardLedger.hazard_count()
	])
	print("选项数不为 4 的事件：%d" % bad_choice_events)
	print("NPC 人口：%d" % NpcWorld.get_population())
	print("世界标签：%s" % str(NpcWorld.world_tags))

	print("排行榜（本局未写入磁盘，仅检查内存条目）：%d" % SaveService.get_leaderboard().size())

	# 验证一次手动写入内存排行榜的排序行为（不落盘）。
	SaveService.add_entry(summary)
	var entries := SaveService.get_leaderboard()
	print("写入后排行榜条目：%d，首位享年：%d" % [
		entries.size(),
		int(entries[0].get("age", 0)) if entries.size() > 0 else 0
	])

	print("==== 冒烟测试完成 ====")
	if bad_choice_events > 0:
		push_error("存在选项数不为 4 的事件")
	if legacy_events > 0:
		push_error("存在非生成器来源的事件")
	if chain_events == 0:
		push_warning("本局没有触发因果链事件，检查后果概率")
	get_tree().quit(0)
