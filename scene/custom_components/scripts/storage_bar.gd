extends VBoxContainer
class_name StorageBar

@onready var total_label: Label = %TotalLabel
@onready var used_label: Label = %UsedLabel
@onready var bar_clip: PanelContainer = %BarClip
@onready var seg_dl: ColorRect = %SegDl
@onready var seg_temp: ColorRect = %SegTemp
@onready var seg_bk: ColorRect = %SegBk
@onready var dot_dl: Panel = %DotDl
@onready var dot_temp: Panel = %DotTemp
@onready var dot_bk: Panel = %DotBk
@onready var lbl_dl_name: Label = %LblDlName
@onready var lbl_temp_name: Label = %LblTempName
@onready var lbl_bk_name: Label = %LblBkName
@onready var lbl_dl_size: Label = %LblDlSize
@onready var lbl_temp_size: Label = %LblTempSize
@onready var lbl_bk_size: Label = %LblBkSize

const COL_TEMP := Color("#7B9ACC")

func update_usage(dl_bytes: int, temp_bytes: int, bk_bytes: int) -> void:
	if not is_node_ready():
		await ready
	var p := AppTheme.get_palette()
	var total_bytes: int = dl_bytes + temp_bytes + bk_bytes
	var col_dl: Color = p["accent"]
	var col_bk: Color = p["success"]

	total_label.text = LibraryBackupManager.format_size(total_bytes)
	AppTheme.style_editorial_header(total_label, 22)
	used_label.add_theme_color_override("font_color", p["muted"])

	bar_clip.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface2"], 6, 0.0, 0.0))

	seg_dl.color = col_dl
	seg_temp.color = COL_TEMP
	seg_bk.color = col_bk

	seg_dl.visible = dl_bytes > 0
	seg_temp.visible = temp_bytes > 0
	seg_bk.visible = bk_bytes > 0

	if total_bytes > 0:
		seg_dl.size_flags_stretch_ratio = maxf(0.04, float(dl_bytes) / float(total_bytes))
		seg_temp.size_flags_stretch_ratio = maxf(0.04, float(temp_bytes) / float(total_bytes))
		seg_bk.size_flags_stretch_ratio = maxf(0.04, float(bk_bytes) / float(total_bytes))

	dot_dl.add_theme_stylebox_override("panel", AppTheme.make_flat(col_dl, 4, 0.0, 0.0))
	dot_temp.add_theme_stylebox_override("panel", AppTheme.make_flat(COL_TEMP, 4, 0.0, 0.0))
	dot_bk.add_theme_stylebox_override("panel", AppTheme.make_flat(col_bk, 4, 0.0, 0.0))

	for nl in [lbl_dl_name, lbl_temp_name, lbl_bk_name]:
		nl.add_theme_color_override("font_color", p["muted"])
	for sz in [lbl_dl_size, lbl_temp_size, lbl_bk_size]:
		sz.add_theme_color_override("font_color", p["fg"])

	lbl_dl_size.text = LibraryBackupManager.format_size(dl_bytes)
	lbl_temp_size.text = LibraryBackupManager.format_size(temp_bytes)
	lbl_bk_size.text = LibraryBackupManager.format_size(bk_bytes)
