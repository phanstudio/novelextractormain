extends MarginContainer
class_name SafeAreaMarginContainer

@export var apply_top: bool = true
@export var apply_bottom: bool = true
@export var apply_sides: bool = true

@export var base_left: int = 0
@export var base_top: int = 0
@export var base_right: int = 0
@export var base_bottom: int = 0

@export var min_mobile_top: int = 12
@export var min_mobile_bottom: int = 16

func _has_safe_area_ancestor() -> bool:
	var p: Node = get_parent()
	while p != null:
		if p is SafeAreaMarginContainer:
			return true
		p = p.get_parent()
	return false

func _ready() -> void:
	_apply_safe_area()
	if get_viewport():
		get_viewport().size_changed.connect(_apply_safe_area)
	if Globals and Globals.has_signal("display_settings_changed"):
		Globals.display_settings_changed.connect(_on_display_settings_changed)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_SIZE_CHANGED:
		call_deferred("_apply_safe_area")

func _on_display_settings_changed() -> void:
	call_deferred("_apply_safe_area")

func _apply_safe_area() -> void:
	if not is_inside_tree():
		return

	if _has_safe_area_ancestor():
		add_theme_constant_override("margin_left", base_left)
		add_theme_constant_override("margin_right", base_right)
		add_theme_constant_override("margin_top", base_top)
		add_theme_constant_override("margin_bottom", base_bottom)
		return

	var top_inset: int = 0
	var bottom_inset: int = 0
	var left_inset: int = 0
	var right_inset: int = 0

	var is_mobile: bool = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	var window_size: Vector2i = DisplayServer.window_get_size()
	var viewport_size: Vector2 = get_viewport_rect().size

	if window_size.x > 0 and window_size.y > 0 and viewport_size.x > 0.0 and viewport_size.y > 0.0:
		var safe_area: Rect2i = DisplayServer.get_display_safe_area()
		if safe_area.size.x > 0 and safe_area.size.y > 0:
			var scale_x: float = float(window_size.x) / viewport_size.x
			var scale_y: float = float(window_size.y) / viewport_size.y
			left_inset = int(ceil(max(0.0, float(safe_area.position.x)) / scale_x))
			top_inset = int(ceil(max(0.0, float(safe_area.position.y)) / scale_y))
			right_inset = int(ceil(max(0.0, float(window_size.x - safe_area.end.x)) / scale_x))
			bottom_inset = int(ceil(max(0.0, float(window_size.y - safe_area.end.y)) / scale_y))

	if is_mobile:
		var immersive: bool = Globals != null and Globals.is_immersive_mode()
		if not immersive:
			top_inset = max(top_inset, min_mobile_top)
		bottom_inset = max(bottom_inset, min_mobile_bottom)

	add_theme_constant_override("margin_left", base_left + (left_inset if apply_sides else 0))
	add_theme_constant_override("margin_right", base_right + (right_inset if apply_sides else 0))
	add_theme_constant_override("margin_top", base_top + (top_inset if apply_top else 0))
	add_theme_constant_override("margin_bottom", base_bottom + (bottom_inset if apply_bottom else 0))
