@tool
extends HBoxContainer
class_name TabBody

@export var tab_container: TabContainer
var current_tab:int = 0
# add custom scene here

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var count = 0
	var b_group = ButtonGroup.new()
	for i in tab_container.get_children():
		var tab: Button = Button.new()
		tab.name = i.name
		tab.text = i.name
		tab.toggle_mode = true
		tab.button_group = b_group
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size = Vector2(0, 44)
		tab.add_theme_font_size_override("font_size", 15)
		tab.pressed.connect(set_current_tab.bind(count))
		add_child(tab)
		if count == current_tab:
			tab.button_pressed = true
		count += 1

func set_current_tab(index:int):
	tab_container.current_tab = index
	current_tab = index
	if index >= 0 and index < get_child_count():
		var btn := get_child(index) as Button
		if btn and not btn.button_pressed:
			btn.set_pressed_no_signal(true)
