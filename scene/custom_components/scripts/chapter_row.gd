extends PassthroughButton
class_name ChapterRow

const ICON_DOWNLOAD = preload("res://assets/svg/luxury/download_thin.svg")
const ICON_CHECK_SINGLE = preload("res://assets/svg/luxury/check_single.svg")
const ICON_CHECK_DOUBLE = preload("res://assets/svg/luxury/check_double.svg")

# Shared per-theme StyleBoxes so 1,000+ rows allocate 4 StyleBoxes total instead of 4,000+
static var _cached_theme_id: String = ""
static var _sb_normal: StyleBoxFlat
static var _sb_selected: StyleBoxFlat
static var _sb_hover: StyleBoxFlat
static var _sb_pressed: StyleBoxFlat
static var _sb_focus: StyleBoxEmpty

static func _ensure_style_cache() -> void:
	var tid: String = Globals.get_app_theme_id() if Globals else "dusk"
	if _cached_theme_id == tid and _sb_normal != null:
		return
	var p := AppTheme.get_palette(tid)
	_sb_normal = AppTheme.make_flat(Color(0, 0, 0, 0), 10, 12.0, 10.0)
	_sb_selected = AppTheme.make_flat(p["accent_soft"], 10, 12.0, 10.0)
	_sb_hover = AppTheme.make_flat(p["surface"], 10, 12.0, 10.0)
	_sb_pressed = AppTheme.make_flat(p["accent_soft"], 10, 12.0, 10.0)
	_sb_focus = StyleBoxEmpty.new()
	_cached_theme_id = tid

@onready var title_label: Label = %TitleLabel
@onready var progress_label: Label = %ProgressLabel
@onready var read_icon: TextureRect = %ReadIcon
@onready var download_icon: TextureRect = %DownloadIcon

var chapter_num: int = 1
var is_read: bool = false
var is_downloaded: bool = false
var is_selected: bool = false
var progress_pct: int = 0

func setup(p_chapter_num: int, p_is_read: bool, p_is_downloaded: bool, p_is_selected: bool, p_progress_pct: int = 0) -> void:
	chapter_num = p_chapter_num
	is_read = p_is_read
	is_downloaded = p_is_downloaded
	is_selected = p_is_selected
	progress_pct = clampi(p_progress_pct, 0, 94) if not p_is_read else 0
	if is_node_ready():
		_refresh()

func _ready() -> void:
	super._ready()
	_refresh()

func _refresh() -> void:
	_ensure_style_cache()
	var p := AppTheme.get_palette()
	if title_label:
		title_label.text = "Chapter %d" % chapter_num
		title_label.add_theme_color_override("font_color", p["faint"] if is_read else p["fg"])
	if progress_label:
		var show_prog: bool = (not is_read) and progress_pct > 0
		progress_label.visible = show_prog
		if show_prog:
			progress_label.text = "%d%%" % progress_pct
			progress_label.add_theme_color_override("font_color", p["accent"])

	# 4-state icon matrix:
	# 1. Unread + Not Downloaded:  [hidden]               [download_thin (muted)]
	# 2. Unread + Downloaded:      [hidden]               [check_single (accent)]
	# 3. Read   + Not Downloaded:  [check_double (faint)] [download_thin (faint)]
	# 4. Read   + Downloaded:      [check_double (faint)] [check_single (accent 0.55a)]
	if read_icon:
		read_icon.visible = is_read
		if is_read:
			read_icon.texture = ICON_CHECK_DOUBLE
			read_icon.modulate = p["faint"]
	if download_icon:
		download_icon.visible = true
		if is_downloaded:
			download_icon.texture = ICON_CHECK_SINGLE
			var dl_col: Color = p["accent"]
			download_icon.modulate = Color(dl_col.r, dl_col.g, dl_col.b, 0.55) if is_read else dl_col
		else:
			download_icon.texture = ICON_DOWNLOAD
			download_icon.modulate = p["faint"] if is_read else p["muted"]

	add_theme_stylebox_override("normal", _sb_selected if is_selected else _sb_normal)
	add_theme_stylebox_override("hover", _sb_hover)
	add_theme_stylebox_override("pressed", _sb_pressed)
	add_theme_stylebox_override("focus", _sb_focus)
