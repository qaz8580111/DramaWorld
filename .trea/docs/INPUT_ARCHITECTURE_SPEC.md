# DramaWorld 输入架构规范

> 本文件是 DramaWorld 所有输入相关实现的强制约束。任何涉及键盘、鼠标、手柄或 UI 输入的改动，必须先核对本规范；若规范需要变更，先改本文件再改代码。

## 1. 单一事实来源

- 输入动作（Action）统一由 [input_service.gd](file:///d:/AllProject/DramaWorld/scripts/autoload/input_service.gd) 在运行时注册到 `InputMap`。
- 不在 `project.godot` 的 `[input]` 段、`.tscn` 或任何业务脚本中重复声明按键。
- 业务脚本只能通过动作名读取输入，禁止直接判断键码（`Input.is_key_pressed(KEY_W)`、`event.keycode == ...`）。

原因：动作集中在代码中，便于版本控制、跨键盘布局（使用 `physical_keycode`）、手柄扩展与自动化测试。

## 2. 动作清单

| 动作 | 键盘 | 手柄 | 用途 |
|---|---|---|---|
| `move_left` / `move_right` / `move_up` / `move_down` | A/D/W/S、方向键 | 左摇杆、十字键 | 2D 场景移动 |
| `interact` | 空格 | A | 与最近的 NPC 交谈 |
| `pause_time` | P | Start | 暂停/继续游戏时间 |
| `choice_1` ~ `choice_4` | 1 ~ 4、小键盘 1 ~ 4 | — | 事件选项快捷键 |
| `open_leaderboard` | L | — | 打开排行榜 |
| `ui_cancel`（内置） | Esc | B | 关闭 NPC 面板/排行榜 |

移动类动作使用 `Input.get_vector()` 组合读取，避免八方向手写分支。

## 3. 输入优先级与消费规则

1. **事件卡**（最高）：可见时拦截 `choice_1` ~ `choice_4`，并阻止世界交互；在 `_unhandled_input` 中处理并调用 `set_input_as_handled()`。
2. **模态面板**（排行榜 / 结算 / 开始页）：显示时阻止世界移动与交互；`ui_cancel` 只关闭允许关闭的面板；事件卡与死亡结算不可用 Esc 关闭。
3. **NPC 面板**：不阻塞移动；Esc 关闭。
4. **世界层**（最低）：只处理 `interact`、`open_leaderboard`。

GUI 焦点优先：当 `LineEdit` 或按钮获得焦点时，由 GUI 先消费输入，世界层不得抢占。禁止在 `_input()` 中处理玩法输入，统一使用 `_unhandled_input()`。

> 空格同时是 Godot 内置 `ui_accept` 的默认键位。世界层只在没有模态面板、没有活动事件时处理 `interact`，因此不会与事件选项/按钮确认冲突；若按钮获得焦点，GUI 会先消费空格。

## 4. 暂停语义

- 暂停分为两类：
  - `GameClock` 内部暂停（事件暂停 / 玩家手动暂停），只冻结时间累计，不暂停 `SceneTree`。
  - UI 计时器（事件超时）始终按真实时间运行。
- 禁止使用 `get_tree().paused = true`，否则事件超时、UI 动画与输入都会失效。

## 5. 模态判定

- 世界层在处理 `interact` / `open_leaderboard` 前必须检查：
  - 玩家未死亡；
  - `EventDirector.has_active_event() == false`；
  - 没有更高优先级模态面板可见。
- 模态面板必须在 `_ready()` 中初始隐藏，并在 `run_started` 时强制关闭。

## 6. 新增输入动作流程

1. 在 `InputService.ACTION_BINDINGS` 中登记动作与键位/手柄映射。
2. 更新本文件第 2 节的动作表。
3. 业务脚本只使用 `Input.get_vector()`、`event.is_action_pressed()` 或 `Input.is_action_just_pressed()`。
4. 补充测试：键位冲突、模态期间动作是否被正确屏蔽。

## 7. 禁止事项

- 禁止把按键判断散落在多个脚本。
- 禁止使用 `ui_accept` 代替事件选项，避免空格误触。
- 禁止在 `_process()` 中轮询按键（事件类输入只允许在 `_unhandled_input` 中处理）。
- 禁止为单个场景临时修改 `InputMap` 而不更新本规范。

## 8. 验证清单

- [ ] 事件卡可见时，1~4 只选择选项，不触发移动/交互。
- [ ] 事件卡超时后自动选择默认项且不会重复结算。
- [ ] 排行榜打开时，WASD/空格不生效；Esc 可关闭。
- [ ] 输入法/中文状态不影响 `physical_keycode` 动作。
- [ ] 手柄左摇杆可移动，A 键可交互，Start 可暂停。
