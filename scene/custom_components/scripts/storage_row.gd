extends PanelContainer
class_name StorageRow

signal clear_requested(novel_key: String, novel_name: String)

@onready var name_label: Label = %NameLabel
@onready var meta_label: Label = %MetaLabel
@onready var clear_btn: Button = %ClearBtn

var _novel_key: String = ""
var _novel_name: String = ""

func setup(item: Dictionary) -> void:
	_novel_key = str(item.get("key", ""))
	_novel_name = str(item.get("name", ""))
	if not is_node_ready():
		await ready
	var p := AppTheme.get_palette()
	add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface2"], 10, 10.0, 8.0))
	name_label.text = _novel_name
	name_label.add_theme_color_override("font_color", p["fg"])
	meta_label.text = "%d ch · %s" % [
		int(item.get("chapter_count", 0)),
		LibraryBackupManager.format_size(int(item.get("size_bytes", 0))),
	]
	meta_label.add_theme_color_override("font_color", p["muted"])
	AppTheme.style_ghost_icon_button(clear_btn, false)
	clear_btn.add_theme_color_override("icon_normal_color", p["danger"])
	clear_btn.add_theme_color_override("icon_hover_color", p["danger"])
	clear_btn.add_theme_color_override("icon_pressed_color", p["danger"])

func _on_clear_btn_pressed() -> void:
	clear_requested.emit(_novel_key, _novel_name)
