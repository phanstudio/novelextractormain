extends Control
class_name NovelContainer

@onready var grid_layout: VBoxContainer = %GridLayout
@onready var list_layout: HBoxContainer = %ListLayout
@onready var texture_rect: TextureRect = %TextureRect
@onready var list_texture_rect: TextureRect = %ListTextureRect
@onready var label: Label = %Label
@onready var compact_scrim: ColorRect = %CompactScrim
@onready var compact_title: Label = %CompactTitle
@onready var list_title: Label = %ListTitle
@onready var list_subtitle: Label = %ListSubtitle
@onready var unread_badge: Label = %UnreadBadge
@onready var pct_badge: Label = %PctBadge
@onready var list_unread_badge: Label = %ListUnreadBadge
@onready var progress_label: Label = %ProgressLabel
@onready var http_request: HTTPRequest = %HTTPRequest
@onready var novel_container: Button = %NovelContainer

var image = Image.new()
var _view_mode: String = "compact"
var _unread_count: int = 0
var _read_pct: int = 0
var _author_text: String = ""

signal image_loaded
signal pressed

func _ready() -> void:
	http_request.request_completed.connect(_on_http_request_request_completed)
	novel_container.pressed.connect(func() -> void: pressed.emit())
	_apply_theme()
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_apply_theme)

func _apply_theme() -> void:
	var p := AppTheme.get_palette()
	var badge_sb := AppTheme.make_flat(p["accent"], 6, 6.0, 2.0)
	var pct_sb := AppTheme.make_flat(Color(0.06, 0.05, 0.08, 0.72), 6, 5.0, 2.0)

	if unread_badge:
		unread_badge.add_theme_stylebox_override("normal", badge_sb)
		unread_badge.add_theme_color_override("font_color", p["accent_fg"])
	if list_unread_badge:
		list_unread_badge.add_theme_stylebox_override("normal", badge_sb)
		list_unread_badge.add_theme_color_override("font_color", p["accent_fg"])
	if pct_badge:
		pct_badge.add_theme_stylebox_override("normal", pct_sb)
		pct_badge.add_theme_color_override("font_color", Color("#EFEAE0"))
	if compact_title:
		compact_title.add_theme_font_override("font", AppTheme.get_editorial_font())
		compact_title.add_theme_color_override("font_color", Color("#EFEAE0"))
	if label:
		label.add_theme_font_override("font", AppTheme.get_editorial_font())
		label.add_theme_color_override("font_color", p["fg"])
	if list_title:
		list_title.add_theme_font_override("font", AppTheme.get_editorial_font())
		list_title.add_theme_color_override("font_color", p["fg"])
	if list_subtitle:
		list_subtitle.add_theme_color_override("font_color", p["muted"])
	_refresh_badges()

func set_view_mode(mode: String) -> void:
	_view_mode = mode
	if mode == "list":
		grid_layout.visible = false
		list_layout.visible = true
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 74)
	elif mode == "grid":
		grid_layout.visible = true
		list_layout.visible = false
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		custom_minimum_size = Vector2(138, 224)
		texture_rect.custom_minimum_size = Vector2(132, 182)
		compact_scrim.visible = false
		label.visible = true
	else: # compact (default Tachiyomi compact grid)
		grid_layout.visible = true
		list_layout.visible = false
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		custom_minimum_size = Vector2(110, 156)
		texture_rect.custom_minimum_size = Vector2(104, 150)
		compact_scrim.visible = true
		label.visible = false
	_refresh_badges()

func set_info(label_text: String, author_text: String = "") -> void:
	_author_text = author_text
	label.text = label_text
	if compact_title:
		compact_title.text = label_text
	if list_title:
		list_title.text = label_text
	_refresh_badges()

func set_reading_metrics(unread_count: int, read_pct: int) -> void:
	_unread_count = maxi(0, unread_count)
	_read_pct = clampi(read_pct, 0, 100)
	_refresh_badges()

func _refresh_badges() -> void:
	# Completed books (unread == 0) show NOTHING on the cover.
	var show_unread: bool = _unread_count > 0
	if unread_badge:
		unread_badge.visible = show_unread
		unread_badge.text = str(_unread_count)
	if list_unread_badge:
		list_unread_badge.visible = show_unread
		list_unread_badge.text = str(_unread_count)

	var show_pct: bool = Globals.get_show_cover_percentage() if Globals else false
	if pct_badge:
		pct_badge.visible = show_pct and _read_pct > 0
		pct_badge.text = "%d%%" % _read_pct
	if list_subtitle:
		var parts: Array[String] = []
		if not _author_text.is_empty():
			parts.append(_author_text)
		if show_pct and _read_pct > 0:
			parts.append("%d%% read" % _read_pct)
		list_subtitle.text = " · ".join(parts)
		list_subtitle.visible = not parts.is_empty()

func set_progress(_progress_text: String) -> void:
	if progress_label:
		progress_label.visible = false

func get_image_from_url(url: String, image_object: ImageTexture = null) -> void:
	if not url.is_empty():
		http_request.request(url)
	if image_object:
		texture_rect.texture = image_object
		if list_texture_rect:
			list_texture_rect.texture = image_object
		image_loaded.emit()

func _on_http_request_request_completed(result, _response_code, _headers, body) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		print("Failed to fetch image:", result)
		return
	var err = image.load_jpg_from_buffer(body)
	if err != OK:
		err = image.load_png_from_buffer(body)
	if err != OK:
		err = image.load_webp_from_buffer(body)
	if err != OK:
		print("Error loading image from buffer:", err)
		return

	var texture = ImageTexture.create_from_image(image)
	texture_rect.texture = texture
	if list_texture_rect:
		list_texture_rect.texture = texture
	image_loaded.emit()
