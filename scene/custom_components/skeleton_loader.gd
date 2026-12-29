extends Control
class_name SkeletonLoader

var _pulse_tween: Tween
var _blocks: Array[Panel] = []

static func create_cards_skeleton(count: int = 9, compact: bool = true) -> SkeletonLoader:
	var loader := SkeletonLoader.new()
	loader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var grid := GridContainer.new()
	grid.columns = 3 if compact else 2
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 12)
	loader.add_child(grid)
	for i in range(count):
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		var cover := loader._make_block(Vector2(0, 148 if compact else 184), 9, true)
		col.add_child(cover)
		if not compact:
			col.add_child(loader._make_block(Vector2(0, 12), 5, true))
		grid.add_child(col)
	return loader

static func create_detail_skeleton() -> SkeletonLoader:
	var loader := SkeletonLoader.new()
	loader.set_anchors_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 56)
	loader.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 14)
	hero.add_child(loader._make_block(Vector2(92, 134), 8))
	var meta := VBoxContainer.new()
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.add_theme_constant_override("separation", 10)
	meta.add_child(loader._make_block(Vector2(180, 20), 6))
	meta.add_child(loader._make_block(Vector2(120, 14), 5))
	meta.add_child(loader._make_block(Vector2(90, 12), 5))
	hero.add_child(meta)
	vbox.add_child(hero)

	vbox.add_child(loader._make_block(Vector2(0, 48), 8, true))
	for i in range(6):
		vbox.add_child(loader._make_block(Vector2(0, 40), 8, true))
	return loader

static func create_reader_skeleton() -> SkeletonLoader:
	var loader := SkeletonLoader.new()
	loader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	loader.custom_minimum_size = Vector2(0, 420)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 12)
	loader.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var lines := [0.52, 0.0, 0.96, 0.92, 0.88, 0.64, 0.0, 0.94, 0.90, 0.82, 0.58, 0.0, 0.95, 0.78]
	for w in lines:
		if w <= 0.0:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 8)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(gap)
			continue
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var blk := loader._make_block(Vector2(0, 15), 6, true)
		blk.size_flags_stretch_ratio = w
		row.add_child(blk)
		if w < 0.98:
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sp.size_flags_stretch_ratio = maxf(0.02, 1.0 - w)
			sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(sp)
		vbox.add_child(row)
	return loader

func _make_block(min_size: Vector2, radius: int, expand_x: bool = false) -> Panel:
	var pnl := Panel.new()
	pnl.custom_minimum_size = min_size
	if expand_x:
		pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.add_theme_stylebox_override("panel", AppTheme.make_flat(AppTheme.color("surface2"), radius, 0.0, 0.0))
	_blocks.append(pnl)
	return pnl

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_start_pulse()
	var g := AppTheme._get_globals()
	if g and g.has_signal("theme_changed"):
		g.connect("theme_changed", _refresh_colors)

func _refresh_colors() -> void:
	var col := AppTheme.color("surface2")
	for blk in _blocks:
		if is_instance_valid(blk):
			var sb := blk.get_theme_stylebox("panel") as StyleBoxFlat
			if sb:
				sb.bg_color = col

func _start_pulse() -> void:
	if _pulse_tween:
		_pulse_tween.kill()
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(self, "modulate:a", 0.42, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse_tween.tween_property(self, "modulate:a", 0.92, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
