class_name UITheme
extends RefCounted
## 统一 UI 风格与控件工厂。
## 作用：所有面板共享配色/字体/间距，避免每个界面重复写 StyleBox。

const COLOR_BG := Color("0b1110")
const COLOR_PANEL := Color("131b18")
const COLOR_PANEL_SOFT := Color("1a2620")
const COLOR_ACCENT := Color("57d39b")
const COLOR_ACCENT_DIM := Color("2f7a5c")
const COLOR_TEXT := Color("e6f2ec")
const COLOR_DIM := Color("8aa69a")
const COLOR_WARN := Color("e8b460")
const COLOR_DANGER := Color("d96b6b")
const COLOR_MOOD := Color("c78ae0")
const COLOR_REPUTATION := Color("6bb7d9")

static var _cached_theme: Theme = null


## 创建/复用主题。SystemFont 保证中文在 Windows 上可用。
static func make_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var theme := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Microsoft YaHei UI",
		"Microsoft YaHei",
		"SimHei",
		"Noto Sans CJK SC",
		"Arial Unicode MS"
	])
	font.allow_system_fallback = true
	theme.default_font = font
	theme.default_font_size = 16
	_cached_theme = theme
	return theme


static func base_font() -> Font:
	return make_theme().default_font


static func apply(root: Control) -> void:
	root.theme = make_theme()


## 通用面板样式：深色底 + 细描边 + 圆角。
static func panel_style(bg: Color = COLOR_PANEL, border: Color = COLOR_ACCENT_DIM, radius: int = 10, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(12.0)
	return style


static func apply_panel(panel: Control, bg: Color = COLOR_PANEL, border: Color = COLOR_ACCENT_DIM) -> void:
	panel.add_theme_stylebox_override("panel", panel_style(bg, border))


static func label(text: String, size: int = 16, color: Color = COLOR_TEXT) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func wrapped_label(text: String, size: int = 14, color: Color = COLOR_TEXT) -> Label:
	var node := label(text, size, color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func button(text: String, size: int = 16, accent: bool = false) -> Button:
	var node := Button.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", COLOR_TEXT)
	node.add_theme_color_override("font_hover_color", Color.WHITE)
	node.add_theme_color_override("font_pressed_color", COLOR_ACCENT)
	node.focus_mode = Control.FOCUS_ALL

	var base_color := COLOR_PANEL_SOFT
	if accent:
		base_color = COLOR_ACCENT_DIM
	node.add_theme_stylebox_override("normal", panel_style(base_color, COLOR_ACCENT_DIM, 8, 1))
	node.add_theme_stylebox_override("hover", panel_style(base_color.lightened(0.08), COLOR_ACCENT, 8, 1))
	node.add_theme_stylebox_override("pressed", panel_style(base_color.darkened(0.1), COLOR_ACCENT, 8, 1))
	node.add_theme_stylebox_override("focus", panel_style(Color(0, 0, 0, 0), COLOR_ACCENT, 8, 1))
	node.add_theme_stylebox_override("disabled", panel_style(Color(0.1, 0.12, 0.11, 0.6), Color(0.2, 0.3, 0.25, 0.5), 8, 1))
	return node


static func progress_bar(value: float, max_value: float, fill_color: Color, height: int = 10) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = maxf(1.0, max_value)
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.06, 0.05, 0.9)
	bg.set_corner_radius_all(height / 2)
	bg.set_content_margin_all(0)
	bar.add_theme_stylebox_override("background", bg)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(height / 2)
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


static func margin_container(margin_value: int = 12) -> MarginContainer:
	var node := MarginContainer.new()
	node.add_theme_constant_override("margin_left", margin_value)
	node.add_theme_constant_override("margin_right", margin_value)
	node.add_theme_constant_override("margin_top", margin_value)
	node.add_theme_constant_override("margin_bottom", margin_value)
	return node


static func full_rect(node: Control) -> void:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func spacer() -> Control:
	var node := Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node
