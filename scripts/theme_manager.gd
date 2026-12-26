extends RefCounted
class_name AppTheme

const FONT_GARAMOND_PATH := "res://assets/fonts/EBGaramond-Variable.ttf"
const FONT_LORA_PATH := "res://assets/fonts/Lora-Variable.ttf"
const FONT_INTER_PATH := "res://assets/fonts/Inter-Variable.ttf"

const THEMES := {
	"dusk": {
		"label": "Fantasy Dusk",
		"subtitle": "Warm gold & deep ink",
		"bg": Color("#151318"),
		"surface": Color("#1F1C24"),
		"surface2": Color("#292530"),
		"glass": Color(0.122, 0.110, 0.141, 0.92),
		"fg": Color("#EFEAE0"),
		"muted": Color("#9A9286"),
		"faint": Color("#686158"),
		"accent": Color("#D4A55A"),
		"accent_soft": Color(0.831, 0.647, 0.353, 0.16),
		"accent_fg": Color("#181410"),
		"hairline": Color(0.937, 0.918, 0.878, 0.09),
		"danger": Color("#D96B6B"),
		"danger_soft": Color(0.851, 0.420, 0.420, 0.15),
		"success": Color("#6BBF7B"),
	},
	"midnight": {
		"label": "Midnight Library",
		"subtitle": "Classic refined navy",
		"bg": Color("#131522"),
		"surface": Color("#1C1F32"),
		"surface2": Color("#252940"),
		"glass": Color(0.110, 0.122, 0.196, 0.92),
		"fg": Color("#ECEEF5"),
		"muted": Color("#939AB3"),
		"faint": Color("#636A82"),
		"accent": Color("#9CB4E0"),
		"accent_soft": Color(0.612, 0.706, 0.878, 0.16),
		"accent_fg": Color("#111420"),
		"hairline": Color(0.925, 0.933, 0.961, 0.09),
		"danger": Color("#E07070"),
		"danger_soft": Color(0.878, 0.439, 0.439, 0.15),
		"success": Color("#6BC48A"),
	},
	"parchment": {
		"label": "Warm Parchment",
		"subtitle": "Aged paper & bronze",
		"bg": Color("#F5EFE6"),
		"surface": Color("#EBE2D3"),
		"surface2": Color("#E0D4C0"),
		"glass": Color(0.949, 0.922, 0.875, 0.94),
		"fg": Color("#261F18"),
		"muted": Color("#6E6254"),
		"faint": Color("#9B8F7E"),
		"accent": Color("#9A6B2F"),
		"accent_soft": Color(0.604, 0.420, 0.184, 0.14),
		"accent_fg": Color("#FAF6F0"),
		"hairline": Color(0.149, 0.122, 0.094, 0.10),
		"danger": Color("#B84242"),
		"danger_soft": Color(0.722, 0.259, 0.259, 0.12),
		"success": Color("#3B8C52"),
	},
	"oled": {
		"label": "OLED Obsidian",
		"subtitle": "Pure black & gold",
		"bg": Color("#000000"),
		"surface": Color("#121114"),
		"surface2": Color("#1C1A20"),
		"glass": Color(0.071, 0.067, 0.078, 0.94),
		"fg": Color("#EDE8DF"),
		"muted": Color("#8E877D"),
		"faint": Color("#5C564F"),
		"accent": Color("#CFA259"),
		"accent_soft": Color(0.812, 0.635, 0.349, 0.16),
		"accent_fg": Color("#120F0A"),
		"hairline": Color(0.929, 0.910, 0.875, 0.10),
		"danger": Color("#D96B6B"),
		"danger_soft": Color(0.851, 0.420, 0.420, 0.15),
		"success": Color("#6BBF7B"),
	},
}

const STORY_FONTS := {
	"lora": {"label": "Book Serif (Lora)", "path": FONT_LORA_PATH},
	"garamond": {"label": "Classic Serif (Garamond)", "path": FONT_GARAMOND_PATH},
	"inter": {"label": "Clean Sans (Inter)", "path": FONT_INTER_PATH},
}

static var _font_cache: Dictionary = {}
static var _theme_cache: Dictionary = {}

static func _get_globals() -> Node:
	if Engine.is_editor_hint():
		return null
	var ml := Engine.get_main_loop()
	if ml is SceneTree and ml.root:
		return ml.root.get_node_or_null("/root/Globals")
	return null

static func get_palette(theme_id: String = "") -> Dictionary:
	var tid: String = theme_id
	if tid.is_empty():
		var g := _get_globals()
		if g and g.has_method("get_app_theme_id"):
			tid = str(g.call("get_app_theme_id"))
		else:
			tid = "dusk"
	if not THEMES.has(tid):
		tid = "dusk"
	return THEMES[tid]

static func color(key: String, theme_id: String = "") -> Color:
	var p: Dictionary = get_palette(theme_id)
	return p.get(key, Color.WHITE)

static func _load_font(path: String) -> Font:
	if _font_cache.has(path):
		return _font_cache[path]
	if ResourceLoader.exists(path):
		var f: Font = load(path)
		if f != null:
			_font_cache[path] = f
			return f
	return ThemeDB.fallback_font

static func get_editorial_font() -> Font:
	return _load_font(FONT_GARAMOND_PATH)

static func get_ui_font() -> Font:
	return _load_font(FONT_INTER_PATH)

static func get_story_font(font_id: String = "") -> Font:
	var fid: String = font_id
	if fid.is_empty():
		var g := _get_globals()
		if g and g.has_method("get_story_font_id"):
			fid = str(g.call("get_story_font_id"))
		else:
			fid = "lora"
	var entry: Dictionary = STORY_FONTS.get(fid, STORY_FONTS["lora"])
	return _load_font(str(entry["path"]))

static func make_flat(bg: Color, radius: int = 12, pad_h: float = 12.0, pad_v: float = 8.0, border_color: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.0
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if border_w > 0:
		sb.border_width_left = border_w
		sb.border_width_top = border_w
		sb.border_width_right = border_w
		sb.border_width_bottom = border_w
		sb.border_color = border_color
	return sb

static func _make_switch_icon(is_on: bool, track_col: Color, thumb_col: Color) -> ImageTexture:
	var track_hex: String = "#" + track_col.to_html(false)
	var thumb_hex: String = "#" + thumb_col.to_html(false)
	var cx: String = "31" if is_on else "13"
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="44" height="26" viewBox="0 0 44 26">' \
		+ '<rect x="1" y="1" width="42" height="24" rx="12" fill="%s"/>' % track_hex \
		+ '<circle cx="%s" cy="13" r="9.5" fill="%s"/>' % [cx, thumb_hex] \
		+ '</svg>'
	var img := Image.new()
	if img.load_svg_from_string(svg, 2.0) == OK:
		var tex := ImageTexture.create_from_image(img)
		tex.set_size_override(Vector2i(44, 26))
		return tex
	return null

static func make_glass(radius: int = 28, pad_h: float = 10.0, pad_v: float = 6.0, theme_id: String = "") -> StyleBoxFlat:
	var p := get_palette(theme_id)
	# No border_w so rounded pills never show jagged/unclipped outlines on mobile
	var sb := make_flat(p["glass"], radius, pad_h, pad_v)
	sb.shadow_color = Color(0, 0, 0, 0.34)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 4)
	return sb

static func build_godot_theme(theme_id: String = "") -> Theme:
	var tid: String = theme_id if not theme_id.is_empty() else "dusk"
	if not THEMES.has(tid):
		tid = "dusk"
	if _theme_cache.has(tid):
		return _theme_cache[tid]

	var p: Dictionary = THEMES[tid]
	var t := Theme.new()
	var ui_font: Font = get_ui_font()
	t.default_font = ui_font
	t.default_font_size = 15

	# Labels
	t.set_color("font_color", "Label", p["fg"])
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))

	# Buttons (borderless tonal surfaces — zero jagged corner outlines)
	var btn_normal := make_flat(p["surface2"], 12, 14.0, 10.0)
	var btn_hover := make_flat(p["surface2"].lightened(0.06), 12, 14.0, 10.0)
	var btn_pressed := make_flat(p["accent_soft"], 12, 14.0, 10.0)
	var btn_disabled := make_flat(p["surface"], 12, 14.0, 10.0)
	var btn_focus := StyleBoxEmpty.new()

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", btn_focus)
	t.set_color("font_color", "Button", p["fg"])
	t.set_color("font_hover_color", "Button", p["fg"])
	t.set_color("font_pressed_color", "Button", p["accent"])
	t.set_color("font_disabled_color", "Button", p["faint"])
	t.set_color("icon_normal_color", "Button", p["fg"])
	t.set_color("icon_hover_color", "Button", p["fg"])
	t.set_color("icon_pressed_color", "Button", p["accent"])
	t.set_color("icon_disabled_color", "Button", p["faint"])

	# OptionButton
	t.set_stylebox("normal", "OptionButton", btn_normal)
	t.set_stylebox("hover", "OptionButton", btn_hover)
	t.set_stylebox("pressed", "OptionButton", btn_pressed)
	t.set_stylebox("focus", "OptionButton", btn_focus)
	t.set_color("font_color", "OptionButton", p["fg"])
	t.set_color("font_hover_color", "OptionButton", p["fg"])
	t.set_color("font_pressed_color", "OptionButton", p["accent"])

	# CheckButton (crisp custom iOS-style toggle switches matched to each theme)
	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover_pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckButton", p["fg"])
	var sw_on := _make_switch_icon(true, p["accent"], Color("#FFFFFF"))
	var sw_off := _make_switch_icon(false, p["surface2"], Color("#FFFFFF"))
	var sw_off_dis := _make_switch_icon(false, p["surface"], p["muted"])
	if sw_on:
		t.set_icon("checked", "CheckButton", sw_on)
		t.set_icon("checked_mirrored", "CheckButton", sw_on)
		t.set_icon("checked_disabled", "CheckButton", sw_on)
	if sw_off:
		t.set_icon("unchecked", "CheckButton", sw_off)
		t.set_icon("unchecked_mirrored", "CheckButton", sw_off)
	if sw_off_dis:
		t.set_icon("unchecked_disabled", "CheckButton", sw_off_dis)

	# LineEdit (borderless tonal pill search / clean input)
	var le_normal := make_flat(p["surface"], 20, 16.0, 8.0)
	var le_focus := make_flat(p["surface2"], 20, 16.0, 8.0)
	t.set_stylebox("normal", "LineEdit", le_normal)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", p["fg"])
	t.set_color("font_placeholder_color", "LineEdit", p["faint"])
	t.set_color("caret_color", "LineEdit", p["accent"])

	# PanelContainer & PopupMenu
	t.set_stylebox("panel", "PanelContainer", make_flat(p["bg"], 0, 0.0, 0.0))
	t.set_stylebox("panel", "PopupMenu", make_flat(p["surface2"], 14, 6.0, 6.0))
	t.set_stylebox("hover", "PopupMenu", make_flat(p["accent_soft"], 8, 8.0, 6.0))
	t.set_color("font_color", "PopupMenu", p["fg"])
	t.set_color("font_hover_color", "PopupMenu", p["accent"])

	# HSlider
	var slider_bg := make_flat(p["surface2"], 4, 0.0, 3.0)
	var slider_fill := make_flat(p["accent"], 4, 0.0, 3.0)
	t.set_stylebox("slider", "HSlider", slider_bg)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	# HSeparator (ultra subtle hairline)
	var sep := StyleBoxLine.new()
	sep.color = p["hairline"]
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)

	# ScrollBar (thin & unobtrusive)
	var sb_grabber := make_flat(p["faint"], 4, 2.0, 2.0)
	var sb_track := StyleBoxEmpty.new()
	t.set_stylebox("scroll", "VScrollBar", sb_track)
	t.set_stylebox("grabber", "VScrollBar", sb_grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", make_flat(p["muted"], 4, 2.0, 2.0))
	t.set_stylebox("grabber_pressed", "VScrollBar", make_flat(p["accent"], 4, 2.0, 2.0))

	_theme_cache[tid] = t
	return t

static func style_primary_button(btn: Button, radius: int = 12, theme_id: String = "") -> void:
	if btn == null:
		return
	var p := get_palette(theme_id)
	btn.add_theme_stylebox_override("normal", make_flat(p["accent"], radius, 16.0, 10.0))
	btn.add_theme_stylebox_override("hover", make_flat(p["accent"].lightened(0.08), radius, 16.0, 10.0))
	btn.add_theme_stylebox_override("pressed", make_flat(p["accent"].darkened(0.08), radius, 16.0, 10.0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", p["accent_fg"])
	btn.add_theme_color_override("font_hover_color", p["accent_fg"])
	btn.add_theme_color_override("font_pressed_color", p["accent_fg"])
	btn.add_theme_color_override("icon_normal_color", p["accent_fg"])
	btn.add_theme_color_override("icon_hover_color", p["accent_fg"])
	btn.add_theme_color_override("icon_pressed_color", p["accent_fg"])

static func style_danger_button(btn: Button, radius: int = 12, theme_id: String = "") -> void:
	if btn == null:
		return
	var p := get_palette(theme_id)
	btn.add_theme_stylebox_override("normal", make_flat(p["danger_soft"], radius, 14.0, 10.0))
	btn.add_theme_stylebox_override("hover", make_flat(p["danger_soft"].lightened(0.08), radius, 14.0, 10.0))
	btn.add_theme_stylebox_override("pressed", make_flat(p["danger"], radius, 14.0, 10.0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", p["danger"])
	btn.add_theme_color_override("font_hover_color", p["danger"])
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)

static func style_ghost_icon_button(btn: Button, accent: bool = false, theme_id: String = "") -> void:
	if btn == null:
		return
	var p := get_palette(theme_id)
	var col: Color = p["accent"] if accent else p["fg"]
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", make_flat(p["surface2"], 20, 6.0, 6.0))
	btn.add_theme_stylebox_override("pressed", make_flat(p["accent_soft"], 20, 6.0, 6.0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("icon_normal_color", col)
	btn.add_theme_color_override("icon_hover_color", p["fg"])
	btn.add_theme_color_override("icon_pressed_color", p["accent"])

static func style_editorial_header(lbl: Label, size: int = 24, theme_id: String = "") -> void:
	if lbl == null:
		return
	var p := get_palette(theme_id)
	lbl.add_theme_font_override("font", get_editorial_font())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", p["fg"])
