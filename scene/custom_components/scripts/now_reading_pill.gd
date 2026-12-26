extends CanvasLayer

@onready var pill: PanelContainer = %Pill
@onready var eq_box: HBoxContainer = %EqBox
@onready var title_button: Button = %TitleButton
@onready var play_pause_button: Button = %PlayPauseButton
@onready var close_button: Button = %CloseButton

const PLAY_ICON = preload("res://assets/svg/play.svg")
const PAUSE_ICON = preload("res://assets/svg/pause.svg")

var _anim_time: float = 0.0
var _tween: Tween
var _shown: bool = false

func _ready() -> void:
	pill.visible = false
	_position_for_cutout()
	if get_viewport():
		get_viewport().size_changed.connect(_position_for_cutout)
	if Globals and Globals.has_signal("display_settings_changed"):
		Globals.display_settings_changed.connect(_position_for_cutout)

func _position_for_cutout() -> void:
	if not is_inside_tree() or not pill:
		return
	var top_offset: float = 8.0
	var window_size: Vector2i = DisplayServer.window_get_size()
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if window_size.y > 0 and viewport_size.y > 0.0:
		var scale_y: float = float(window_size.y) / viewport_size.y
		var cutouts: Array[Rect2] = DisplayServer.get_display_cutouts()
		var best_cutout_top: float = -1.0
		for rect in cutouts:
			# Hug the top front-camera / notch cutout if present
			if rect.position.y < float(window_size.y) * 0.15 and rect.size.y > 0.0:
				var logical_top: float = rect.position.y / scale_y
				if best_cutout_top < 0.0 or logical_top < best_cutout_top:
					best_cutout_top = logical_top
		if best_cutout_top >= 0.0:
			top_offset = maxf(4.0, best_cutout_top)
		else:
			var safe_area: Rect2i = DisplayServer.get_display_safe_area()
			if safe_area.position.y > 0:
				top_offset = maxf(6.0, float(safe_area.position.y) / scale_y * 0.35)
	pill.offset_top = top_offset
	pill.offset_bottom = top_offset + 38.0

func _process(delta: float) -> void:
	_refresh_state()
	if not _shown:
		return
	var model: BaseTTSModel = Globals.tts_model if Globals else null
	if model and model.is_playing:
		_anim_time += delta * 6.5
		for i in range(eq_box.get_child_count()):
			var bar := eq_box.get_child(i) as ColorRect
			if bar:
				var wave: float = 0.5 + 0.5 * sin(_anim_time + float(i) * 1.45)
				bar.custom_minimum_size.y = 4.0 + wave * 11.0
				bar.color = Color(0.901961, 0.223529, 0.27451, 1.0)
	else:
		for i in range(eq_box.get_child_count()):
			var bar := eq_box.get_child(i) as ColorRect
			if bar:
				bar.custom_minimum_size.y = 4.0
				bar.color = Color(0.55, 0.58, 0.68, 0.9)

func _is_on_read_scene() -> bool:
	var cur := get_tree().current_scene
	if cur == null:
		return false
	return cur.scene_file_path.ends_with("/read.tscn") or cur.name == "Read"

func _refresh_state() -> void:
	var model: BaseTTSModel = Globals.tts_model if Globals else null
	var should_show: bool = (model != null) and model.has_active_session() and not _is_on_read_scene()

	if should_show:
		var novel_title: String = model.active_novel_key
		if Globals.novel_data and Globals.novel_data.novels.has(model.active_novel_key):
			var nd: NovelData = Globals.novel_data.novels[model.active_novel_key]
			if not nd.name.is_empty():
				novel_title = nd.name
		title_button.text = "%s · Ch. %d" % [novel_title, model.selected_chapter]
		play_pause_button.icon = PAUSE_ICON if model.is_playing else PLAY_ICON

	if should_show != _shown:
		_shown = should_show
		_animate_visibility(_shown)

func _animate_visibility(show_pill: bool) -> void:
	if _tween:
		_tween.kill()
	pill.pivot_offset = pill.size * 0.5
	_tween = create_tween().set_parallel(true)
	if show_pill:
		pill.visible = true
		pill.modulate.a = 0.0
		pill.scale = Vector2(0.86, 0.86)
		_tween.tween_property(pill, "modulate:a", 1.0, 0.22)
		_tween.tween_property(pill, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_tween.tween_property(pill, "modulate:a", 0.0, 0.16)
		_tween.tween_property(pill, "scale", Vector2(0.88, 0.88), 0.16)
		_tween.chain().tween_callback(func(): pill.visible = false)

func _on_title_button_pressed() -> void:
	if Globals:
		Globals.open_active_reading_session()

func _on_play_pause_pressed() -> void:
	var model: BaseTTSModel = Globals.tts_model if Globals else null
	if model:
		model._on_pause_pressed()

func _on_close_pressed() -> void:
	var model: BaseTTSModel = Globals.tts_model if Globals else null
	if model:
		model.stop()
