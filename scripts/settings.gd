extends Page

@onready var window_expand: OptionDropdown = %WindowExpand
@onready var immersive_mode_toggle: CheckButton = %ImmersiveModeToggle

func _ready() -> void:
	window_expand.set_selected(Globals.novel_data.settings.get_or_add("window_expand", 2), true)
	immersive_mode_toggle.set_pressed_no_signal(Globals.is_immersive_mode())

func _on_window_expand_item_selected(index: int) -> void: # change later
	get_window().content_scale_factor = window_expand.get_text_from_index(index).to_float()
	Globals.novel_data.settings.set("window_expand", index)
	Globals.display_settings_changed.emit()

func _on_immersive_mode_toggled(toggled_on: bool) -> void:
	Globals.set_immersive_mode(toggled_on, true)
	Globals.save_info()

func _on_button_pressed() -> void:
	Globals.save_info()
