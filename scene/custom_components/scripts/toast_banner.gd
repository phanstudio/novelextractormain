extends PanelContainer
class_name ToastBanner

@onready var message_label: Label = %MessageLabel
@onready var progress_bar: ProgressBar = %ProgressBar

var _tween: Tween = null

func apply_theme() -> void:
	AppTheme.apply_glassmorphic(self, 16.0, 14.0, 10.0)

func show_message(msg: String, is_error: bool = false, duration_sec: float = 3.2) -> void:
	if msg.is_empty():
		return
	if not is_node_ready():
		await ready
	var p := AppTheme.get_palette()
	var bar_col: Color = p["danger"] if is_error else p["accent"]
	message_label.text = msg
	message_label.add_theme_color_override("font_color", p["danger"] if is_error else p["fg"])
	progress_bar.add_theme_stylebox_override("background", AppTheme.make_flat(p["surface2"], 2, 0.0, 0.0))
	progress_bar.add_theme_stylebox_override("fill", AppTheme.make_flat(bar_col, 2, 0.0, 0.0))
	progress_bar.value = 100.0

	if _tween:
		_tween.kill()
	visible = true
	modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_tween.tween_property(progress_bar, "value", 0.0, duration_sec)
	_tween.tween_property(self, "modulate:a", 0.0, 0.22)
	_tween.tween_callback(func(): visible = false)
