extends Node
## 输入服务：在运行时把键位/手柄映射注册进 InputMap。
## 详见 .trea/docs/INPUT_ARCHITECTURE_SPEC.md —— 本文件是输入动作的单一事实来源。

## 动作 -> 键位与手柄绑定。
## keys 使用 physical_keycode，避免中文输入法/键盘布局影响。
const ACTION_BINDINGS := {
	"move_left": {
		"keys": [KEY_A, KEY_LEFT],
		"pad_buttons": [JOY_BUTTON_DPAD_LEFT],
		"pad_axes": [[JOY_AXIS_LEFT_X, -1.0]]
	},
	"move_right": {
		"keys": [KEY_D, KEY_RIGHT],
		"pad_buttons": [JOY_BUTTON_DPAD_RIGHT],
		"pad_axes": [[JOY_AXIS_LEFT_X, 1.0]]
	},
	"move_up": {
		"keys": [KEY_W, KEY_UP],
		"pad_buttons": [JOY_BUTTON_DPAD_UP],
		"pad_axes": [[JOY_AXIS_LEFT_Y, -1.0]]
	},
	"move_down": {
		"keys": [KEY_S, KEY_DOWN],
		"pad_buttons": [JOY_BUTTON_DPAD_DOWN],
		"pad_axes": [[JOY_AXIS_LEFT_Y, 1.0]]
	},
	"interact": {
		"keys": [KEY_SPACE],
		"pad_buttons": [JOY_BUTTON_A],
		"pad_axes": []
	},
	"pause_time": {
		"keys": [KEY_P],
		"pad_buttons": [JOY_BUTTON_START],
		"pad_axes": []
	},
	"choice_1": {
		"keys": [KEY_1, KEY_KP_1],
		"pad_buttons": [],
		"pad_axes": []
	},
	"choice_2": {
		"keys": [KEY_2, KEY_KP_2],
		"pad_buttons": [],
		"pad_axes": []
	},
	"choice_3": {
		"keys": [KEY_3, KEY_KP_3],
		"pad_buttons": [],
		"pad_axes": []
	},
	"choice_4": {
		"keys": [KEY_4, KEY_KP_4],
		"pad_buttons": [],
		"pad_axes": []
	},
	"open_leaderboard": {
		"keys": [KEY_L],
		"pad_buttons": [],
		"pad_axes": []
	}
}


func _ready() -> void:
	_register_actions()


## 幂等注册：如果动作已存在（例如未来迁移到 project.godot），不重复绑定。
func _register_actions() -> void:
	for action_name in ACTION_BINDINGS.keys():
		var action := StringName(action_name)
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.35)
		var binding: Dictionary = ACTION_BINDINGS[action_name]

		for keycode in binding.get("keys", []):
			var key_event := InputEventKey.new()
			key_event.physical_keycode = int(keycode)
			InputMap.action_add_event(action, key_event)

		for button in binding.get("pad_buttons", []):
			var pad_event := InputEventJoypadButton.new()
			pad_event.button_index = int(button)
			InputMap.action_add_event(action, pad_event)

		for axis_pair in binding.get("pad_axes", []):
			var motion := InputEventJoypadMotion.new()
			motion.axis = int(axis_pair[0])
			motion.axis_value = float(axis_pair[1])
			InputMap.action_add_event(action, motion)
