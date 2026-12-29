extends HBoxContainer
class_name HistoryRow

signal resume_pressed(novel_key: String, chapter: int)
signal remove_pressed(novel_key: String)

const FALLBACK_COVER = preload("res://assets/svg/Leonardo_Phoenix_10_Create_an_eyecatching_splash_loading_scree_3.jpg")

@onready var cover_frame: PanelContainer = %CoverFrame
@onready var cover_rect: TextureRect = %CoverRect
@onready var title_label: Label = %TitleLabel
@onready var detail_label: Label = %DetailLabel
@onready var chap_btn: Button = %ChapBtn
@onready var remove_btn: Button = %RemoveBtn

var _novel_key: String = ""
var _chapter: int = 1

func setup(novel_key: String, novel_name: String, chapter: int, time_text: String, in_library: bool, cover_tex: Texture2D) -> void:
	_novel_key = novel_key
	_chapter = max(1, chapter)
	if not is_node_ready():
		await ready
	var p := AppTheme.get_palette()
	cover_frame.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface"], 7, 0.0, 0.0))
	cover_rect.texture = cover_tex if cover_tex != null else FALLBACK_COVER

	title_label.text = novel_name
	title_label.add_theme_font_override("font", AppTheme.get_editorial_font())
	title_label.add_theme_color_override("font_color", p["fg"])

	var suffix: String = "" if in_library else " · Not in library"
	detail_label.text = "Ch. %d · %s%s" % [chapter, time_text, suffix]
	detail_label.add_theme_color_override("font_color", p["muted"])

	chap_btn.text = "Ch. %d" % _chapter
	chap_btn.disabled = not in_library
	chap_btn.add_theme_stylebox_override("normal", AppTheme.make_flat(p["accent_soft"], 16, 10.0, 5.0))
	chap_btn.add_theme_stylebox_override("hover", AppTheme.make_flat(p["accent"], 16, 10.0, 5.0))
	chap_btn.add_theme_stylebox_override("pressed", AppTheme.make_flat(p["accent"], 16, 10.0, 5.0))
	chap_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chap_btn.add_theme_color_override("font_color", p["accent"])
	chap_btn.add_theme_color_override("font_hover_color", p["accent_fg"])
	chap_btn.add_theme_color_override("font_pressed_color", p["accent_fg"])

	AppTheme.style_ghost_icon_button(remove_btn, false)

func _on_chap_btn_pressed() -> void:
	resume_pressed.emit(_novel_key, _chapter)

func _on_remove_btn_pressed() -> void:
	remove_pressed.emit(_novel_key)
