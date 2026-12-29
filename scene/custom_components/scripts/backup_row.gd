extends PanelContainer
class_name BackupRow

signal restore_requested(backup_path: String, filename: String)
signal delete_requested(backup_path: String, filename: String)

@onready var name_label: Label = %NameLabel
@onready var meta_label: Label = %MetaLabel
@onready var restore_btn: Button = %RestoreBtn
@onready var delete_btn: Button = %DeleteBtn

var _backup_path: String = ""
var _filename: String = ""

func setup(item: Dictionary) -> void:
	_backup_path = str(item.get("path", ""))
	_filename = str(item.get("filename", ""))
	if not is_node_ready():
		await ready
	var p := AppTheme.get_palette()
	add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface2"], 10, 10.0, 8.0))
	name_label.text = _filename.replace("novelextractor_", "").replace(".zip", "").replace(".json", "")
	name_label.add_theme_color_override("font_color", p["fg"])
	var kind_tag: String = "Auto" if bool(item.get("is_auto", false)) else "Manual"
	meta_label.text = "%s · %s" % [kind_tag, LibraryBackupManager.format_size(int(item.get("size_bytes", 0)))]
	meta_label.add_theme_color_override("font_color", p["muted"])
	AppTheme.style_ghost_icon_button(restore_btn, true)
	AppTheme.style_ghost_icon_button(delete_btn, false)
	delete_btn.add_theme_color_override("icon_normal_color", p["danger"])
	delete_btn.add_theme_color_override("icon_hover_color", p["danger"])
	delete_btn.add_theme_color_override("icon_pressed_color", p["danger"])

func _on_restore_btn_pressed() -> void:
	restore_requested.emit(_backup_path, _filename)

func _on_delete_btn_pressed() -> void:
	delete_requested.emit(_backup_path, _filename)
