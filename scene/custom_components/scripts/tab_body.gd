@tool
extends HBoxContainer
class_name TabBody

@export var tab_container: TabContainer
var current_tab: int = 0

const TAB_ICONS := {
	"Home": "res://assets/svg/luxury/nav_library.svg",
	"Library": "res://assets/svg/luxury/nav_library.svg",
	"History": "res://assets/svg/luxury/nav_history.svg",
	"Browse": "res://assets/svg/luxury/nav_browse.svg",
	"Settings": "res://assets/svg/luxury/nav_settings.svg",
}

const TAB_LABELS := {
	"Home": "Library",
	"History": "History",
	"Browse": "Browse",
	"Settings": "Settings",
}

func _ready() -> void:
	add_theme_constant_override("separation", 4)
	if tab_container == null:
		return
	for child in get_children():
		child.queue_free()

	var count := 0
	var b_group := ButtonGroup.new()
	for i in tab_container.get_children():
		var tab := Button.new()
		tab.name = i.name
		tab.text = TAB_LABELS.get(i.name, i.name)
		tab.toggle_mode = true
		tab.button_group = b_group
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size = Vector2(0, 50)
		tab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		tab.expand_icon = false
		tab.add_theme_font_size_override("font_size", 10)
		tab.add_theme_constant_override("h_separation", 0)
		var icon_path: String = TAB_ICONS.get(i.name, "")
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			tab.icon = load(icon_path)
		tab.pressed.connect(set_current_tab.bind(count))
		add_child(tab)
		if count == current_tab:
			tab.set_pressed_no_signal(true)
		count += 1

	_apply_theme()
	if not Engine.is_editor_hint() and Globals and Globals.has_signal("theme_changed"):
		if not Globals.theme_changed.is_connected(_apply_theme):
			Globals.theme_changed.connect(_apply_theme)

func _apply_theme() -> void:
	var p := AppTheme.get_palette()
	# Identical content_margins on inactive, hover, and active so icons & labels are dead-center and never jump
	var active_sb := AppTheme.make_flat(p["accent_soft"], 22, 6.0, 7.0)
	var inactive_sb := StyleBoxEmpty.new()
	inactive_sb.content_margin_left = 6.0
	inactive_sb.content_margin_right = 6.0
	inactive_sb.content_margin_top = 7.0
	inactive_sb.content_margin_bottom = 7.0
	var hover_sb := AppTheme.make_flat(p["surface2"], 22, 6.0, 7.0)

	for child in get_children():
		var btn := child as Button
		if btn == null:
			continue
		btn.add_theme_stylebox_override("normal", inactive_sb)
		btn.add_theme_stylebox_override("hover", hover_sb)
		btn.add_theme_stylebox_override("pressed", active_sb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", p["muted"])
		btn.add_theme_color_override("font_hover_color", p["fg"])
		btn.add_theme_color_override("font_pressed_color", p["accent"])
		btn.add_theme_color_override("icon_normal_color", p["muted"])
		btn.add_theme_color_override("icon_hover_color", p["fg"])
		btn.add_theme_color_override("icon_pressed_color", p["accent"])

func set_current_tab(index: int) -> void:
	if tab_container == null:
		return
	tab_container.current_tab = index
	current_tab = index
	if index >= 0 and index < get_child_count():
		var btn := get_child(index) as Button
		if btn and not btn.button_pressed:
			btn.set_pressed_no_signal(true)
