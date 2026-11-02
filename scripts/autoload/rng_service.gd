extends Node
## 随机服务：把一条"人生种子"拆成多个独立随机流。
## 设计意图：每局可复现；事件/生命/NPC/社交互不干扰，避免抽事件时改变 NPC 的随机序列。

var base_seed: int = 0
var _streams: Dictionary = {}


## 生成新一局的种子。
func generate_seed() -> int:
	return int(Time.get_ticks_usec() ^ randi())


## 设置本局种子；会清空旧的随机流，保证新一局从头开始。
func set_base_seed(new_seed: int) -> void:
	base_seed = new_seed
	_streams.clear()


## 获取命名随机流；同一名称在同一局内返回同一个 RandomNumberGenerator。
func stream(stream_name: String) -> RandomNumberGenerator:
	if not _streams.has(stream_name):
		var rng := RandomNumberGenerator.new()
		rng.seed = _derive_seed(stream_name)
		_streams[stream_name] = rng
	return _streams[stream_name]


## 用哈希把主种子分散到不同流，避免相同种子序列。
func _derive_seed(stream_name: String) -> int:
	return int(base_seed) ^ int(hash(stream_name))
