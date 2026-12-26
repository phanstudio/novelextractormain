extends RefCounted
class_name AppTheme

const FONT_GARAMOND_PATH := "res://assets/fonts/EBGaramond-Variable.ttf"
const FONT_LORA_PATH := "res://assets/fonts/Lora-Variable.ttf"
const FONT_INTER_PATH := "res://assets/fonts/Inter-Variable.ttf"
const GLASS_SHADER_PATH := "res://assets/shaders/glassmorphic.gdshader"

const THEME_PATHS := {
	"dusk": "res://assets/themes/theme_dusk.tres",
	"midnight": "res://assets/themes/theme_midnight.tres",
	"parchment": "res://assets/themes/theme_parchment.tres",
	"oled": "res://assets/themes/theme_oled.tres",
}

const THEMES := {
	"dusk": {
		"label": "Fantasy Dusk",
		"subtitle": "Warm gold & deep ink",
		"bg": Color("#151318"),
		"surface": Color("#1F1C24"),
		"surface2": Color("#292530"),
		"glass": Color(0.122, 0.110, 0.141, 0.74),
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
		"glass": Color(0.110, 0.122, 0.196, 0.76),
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
		"glass": Color(0.949, 0.922, 0.875, 0.78),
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
		"glass": Color(0.071, 0.067, 0.078, 0.78),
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
static var _glass_shader: Shader = null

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

## Loads the real .tres Theme resource for the given theme_id.
static func build_godot_theme(theme_id: String = "") -> Theme:
	var tid: String = theme_id if not theme_id.is_empty() else "dusk"
	if not THEME_PATHS.has(tid):
		tid = "dusk"
	if _theme_cache.has(tid):
		return _theme_cache[tid]
	var path: String = THEME_PATHS[tid]
	if ResourceLoader.exists(path):
		var loaded := load(path) as Theme
		if loaded != null:
			_theme_cache[tid] = loaded
			return loaded
	return ThemeDB.get_default_theme()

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

static func make_glass(radius: int = 28, pad_h: float = 10.0, pad_v: float = 6.0, theme_id: String = "") -> StyleBoxFlat:
	var p := get_palette(theme_id)
	var sb := make_flat(p["glass"], radius, pad_h, pad_v)
	sb.shadow_color = Color(0, 0, 0, 0.30)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 4)
	return sb

## Applies real frosted-glass screen blur shader to a PanelContainer (safe on GL Compatibility / Mobile).
## Keeps _GlassBackdrop full-bleed edge-to-edge while insetting content cleanly via _GlassPadding.
static func apply_glassmorphic(panel: PanelContainer, radius: float = 28.0, pad_h: float = 10.0, pad_v: float = 6.0, theme_id: String = "") -> void:
	if panel == null:
		return
	var p := get_palette(theme_id)
	# Zero margin on PanelContainer so _GlassBackdrop fills 100% edge-to-edge
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	if _glass_shader == null and ResourceLoader.exists(GLASS_SHADER_PATH):
		_glass_shader = load(GLASS_SHADER_PATH) as Shader

	var bg_node := panel.get_node_or_null("_GlassBackdrop") as ColorRect
	var pad_node := panel.get_node_or_null("_GlassPadding") as MarginContainer

	if pad_node == null:
		pad_node = MarginContainer.new()
		pad_node.name = "_GlassPadding"
		pad_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad_node.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pad_node.mouse_filter = Control.MOUSE_FILTER_PASS
		var existing_children: Array[Node] = []
		for c in panel.get_children():
			if c != bg_node:
				existing_children.append(c)
		panel.add_child(pad_node)
		for c in existing_children:
			c.reparent(pad_node, false)

	pad_node.add_theme_constant_override("margin_left", int(pad_h))
	pad_node.add_theme_constant_override("margin_right", int(pad_h))
	pad_node.add_theme_constant_override("margin_top", int(pad_v))
	pad_node.add_theme_constant_override("margin_bottom", int(pad_v))

	if bg_node == null:
		bg_node = ColorRect.new()
		bg_node.name = "_GlassBackdrop"
		bg_node.show_behind_parent = true
		bg_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bg_node.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_child(bg_node)
		panel.move_child(bg_node, 0)
		panel.resized.connect(func():
			if is_instance_valid(bg_node) and bg_node.material is ShaderMaterial:
				(bg_node.material as ShaderMaterial).set_shader_parameter("panel_size", panel.size)
		)

	if _glass_shader != null:
		var mat := bg_node.material as ShaderMaterial
		if mat == null:
			mat = ShaderMaterial.new()
			mat.shader = _glass_shader
			bg_node.material = mat
		mat.set_shader_parameter("tint_color", p["glass"])
		mat.set_shader_parameter("blur_radius", 5.5)
		mat.set_shader_parameter("corner_radius", radius)
		mat.set_shader_parameter("panel_size", panel.size if panel.size.x > 1.0 else Vector2(320.0, 56.0))
		mat.set_shader_parameter("specular_alpha", 0.14 if theme_id != "parchment" else 0.22)
	else:
		panel.add_theme_stylebox_override("panel", make_glass(int(radius), 0.0, 0.0, theme_id))

static func style_primary_button(btn: Button, radius: int = 14, theme_id: String = "") -> void:
	if btn == null:
		return
	var p := get_palette(theme_id)
	# Icon-only circular buttons need tight padding so the icon is never crushed to 2px
	var pad_h: float = 6.0 if btn.text.is_empty() else 16.0
	var pad_v: float = 6.0 if btn.text.is_empty() else 10.0
	btn.add_theme_stylebox_override("normal", make_flat(p["accent"], radius, pad_h, pad_v))
	btn.add_theme_stylebox_override("hover", make_flat(p["accent"].lightened(0.08), radius, pad_h, pad_v))
	btn.add_theme_stylebox_override("pressed", make_flat(p["accent"].darkened(0.08), radius, pad_h, pad_v))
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
	# Match exact content_margin across normal/hover/pressed so icons NEVER shift or clip on hover
	var empty_pad := StyleBoxEmpty.new()
	empty_pad.content_margin_left = 6.0
	empty_pad.content_margin_right = 6.0
	empty_pad.content_margin_top = 6.0
	empty_pad.content_margin_bottom = 6.0
	btn.add_theme_stylebox_override("normal", empty_pad)
	btn.add_theme_stylebox_override("hover", make_flat(p["surface2"], 20, 6.0, 6.0))
	btn.add_theme_stylebox_override("pressed", make_flat(p["accent_soft"], 20, 6.0, 6.0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", p["fg"])
	btn.add_theme_color_override("font_pressed_color", p["accent"])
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
