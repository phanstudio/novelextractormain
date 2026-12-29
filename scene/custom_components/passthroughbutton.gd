extends Button
class_name PassthroughButton

signal long_pressed

## Drag distance in logical pixels before a press is treated as a scroll and cancelled.
## Matches Android ViewConfiguration.scaledTouchSlop (~8-12dp) and iOS HIG (~10pt).
@export var drag_threshold_px: float = 12.0
@export var long_press_threshold: float = 0.45

var _tracking: bool = false
var _cancelled: bool = false
var _long_fired: bool = false
var _press_global_pos: Vector2 = Vector2.ZERO
var _press_time_ms: int = 0
var _visual_dimmed: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	# Prevent Button's built-in click handler from double-firing or triggering after a scroll drag.
	button_mask = 0
	focus_mode = Control.FOCUS_NONE

func _gui_input(event: InputEvent) -> void:
	if disabled:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_press(event.global_position)
		else:
			_end_press(event.global_position)
	elif event is InputEventMouseMotion and _tracking and not _cancelled:
		if event.global_position.distance_to(_press_global_pos) > drag_threshold_px:
			_cancel_press()
	elif event is InputEventScreenDrag and _tracking and not _cancelled:
		if event.position.distance_to(_press_global_pos) > drag_threshold_px or event.relative.length() > 4.0:
			_cancel_press()

func _process(_delta: float) -> void:
	if not _tracking or _cancelled or _long_fired:
		set_process(false)
		return
	var elapsed_ms: int = Time.get_ticks_msec() - _press_time_ms
	# Slight 40ms delay before visual press feedback so fast scrolls never flash items.
	if not _visual_dimmed and elapsed_ms >= 40:
		_visual_dimmed = true
		self_modulate.a = 0.78
	if float(elapsed_ms) / 1000.0 >= long_press_threshold:
		_long_fired = true
		_tracking = false
		_restore_visual()
		set_process(false)
		if OS.has_feature("android") or OS.has_feature("ios"):
			Input.vibrate_handheld(25)
		long_pressed.emit()

func _begin_press(global_pos: Vector2) -> void:
	_tracking = true
	_cancelled = false
	_long_fired = false
	_visual_dimmed = false
	_press_global_pos = global_pos
	_press_time_ms = Time.get_ticks_msec()
	set_process(true)

func _cancel_press() -> void:
	_cancelled = true
	_tracking = false
	_restore_visual()
	set_process(false)

func _restore_visual() -> void:
	if _visual_dimmed:
		_visual_dimmed = false
		self_modulate.a = 1.0

func _end_press(global_pos: Vector2) -> void:
	if _long_fired:
		_long_fired = false
		return
	if not _tracking:
		return
	var was_cancelled: bool = _cancelled
	var elapsed_sec: float = float(Time.get_ticks_msec() - _press_time_ms) / 1000.0
	_tracking = false
	_cancelled = false
	_restore_visual()
	set_process(false)

	if was_cancelled or disabled:
		return
	if global_pos.distance_to(_press_global_pos) > drag_threshold_px:
		return
	if not get_global_rect().grow(12.0).has_point(global_pos):
		return

	if elapsed_sec >= long_press_threshold:
		long_pressed.emit()
	else:
		if toggle_mode:
			if button_group:
				button_pressed = true
			else:
				button_pressed = not button_pressed
		pressed.emit()
