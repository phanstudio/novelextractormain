extends Page

@onready var title_label: Label = %Label
@onready var history_list: VBoxContainer = %HistoryList
@onready var empty_label: Label = %HistoryEmptyLabel
@onready var search_input: LineEdit = %HistorySearch
@onready var clear_search_btn: Button = %HistoryClearSearch
@onready var clear_all_btn: Button = %ClearHistoryButton
@onready var confirm_clear_dialog: ConfirmationDialog = %ConfirmClearDialog
@onready var status_label: Label = %HistoryStatusLabel

const REMOVE_ICON = preload("res://assets/svg/luxury/close_thin.svg")
const FALLBACK_COVER = preload("res://assets/svg/Leonardo_Phoenix_10_Create_an_eyecatching_splash_loading_scree_3.jpg")

var search_query: String = ""

func _ready() -> void:
	super._ready()
	_apply_theme()
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_on_theme_changed)
	_reload()

func _on_theme_changed() -> void:
	_apply_theme()
	_reload()

func _apply_theme() -> void:
	AppTheme.style_editorial_header(title_label, 25)
	AppTheme.style_ghost_icon_button(clear_all_btn, false)
	AppTheme.style_ghost_icon_button(clear_search_btn, false)
	if empty_label:
		empty_label.add_theme_color_override("font_color", AppTheme.color("muted"))
	if status_label:
		status_label.add_theme_color_override("font_color", AppTheme.color("accent"))

func _reload() -> void:
	for child in history_list.get_children():
		history_list.remove_child(child)
		child.queue_free()

	var entries: Array[Dictionary] = Globals.novel_data.history
	clear_all_btn.disabled = entries.is_empty()

	var q: String = search_query.strip_edges().to_lower()
	var shown_count: int = 0
	var last_group: String = ""

	for entry in entries:
		var novel_key: String = str(entry.get("novel_key", ""))
		var novel_name: String = str(entry.get("novel_name", novel_key))
		var chapter: int = int(entry.get("chapter", 0))
		var ts: int = int(entry.get("timestamp", 0))

		if not q.is_empty():
			if not novel_name.to_lower().contains(q) and not novel_key.to_lower().contains(q):
				continue

		var group_label: String = _date_group(ts)
		if group_label != last_group:
			last_group = group_label
			history_list.add_child(_build_group_header(group_label))

		history_list.add_child(_build_history_row(novel_key, novel_name, chapter, ts))
		shown_count += 1

	if shown_count == 0:
		empty_label.visible = true
		if entries.is_empty():
			empty_label.text = "No reading history yet.\nStart reading a chapter to see it here."
		else:
			empty_label.text = "No history entries match '%s'" % search_query.strip_edges()
	else:
		empty_label.visible = false

func _build_group_header(label_text: String) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 2)
	var lbl := Label.new()
	lbl.text = label_text.to_upper()
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", AppTheme.color("faint"))
	m.add_child(lbl)
	return m

func _build_history_row(novel_key: String, novel_name: String, chapter: int, ts: int) -> Control:
	var p := AppTheme.get_palette()
	var hbox := HBoxContainer.new()
	hbox.custom_minimum_size = Vector2(0, 68)
	hbox.add_theme_constant_override("separation", 12)

	var cover_frame := PanelContainer.new()
	cover_frame.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	cover_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cover_frame.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface"], 7, 0.0, 0.0))
	hbox.add_child(cover_frame)

	var cover := TextureRect.new()
	cover.custom_minimum_size = Vector2(44, 62)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var tex: Texture2D = null
	if Globals.novel_data.novels.has(novel_key):
		tex = Globals.novel_data.load_image(Globals.novel_data.novels[novel_key])
	cover.texture = tex if tex != null else FALLBACK_COVER
	cover_frame.add_child(cover)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vbox.add_theme_constant_override("separation", 3)
	hbox.add_child(info_vbox)

	var title_lbl := Label.new()
	title_lbl.text = novel_name
	title_lbl.add_theme_font_override("font", AppTheme.get_editorial_font())
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", p["fg"])
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.clip_text = true
	info_vbox.add_child(title_lbl)

	var detail_lbl := Label.new()
	var in_library: bool = Globals.novel_data.novels.has(novel_key)
	var suffix: String = "" if in_library else " · Not in library"
	detail_lbl.text = "Ch. %d · %s%s" % [chapter, _format_time_only(ts), suffix]
	detail_lbl.add_theme_font_size_override("font_size", 12)
	detail_lbl.add_theme_color_override("font_color", p["muted"])
	detail_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail_lbl.clip_text = true
	info_vbox.add_child(detail_lbl)

	var chap_btn := Button.new()
	chap_btn.text = "Ch. %d" % max(1, chapter)
	chap_btn.focus_mode = Control.FOCUS_NONE
	chap_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chap_btn.custom_minimum_size = Vector2(58, 34)
	chap_btn.add_theme_font_size_override("font_size", 12)
	chap_btn.add_theme_stylebox_override("normal", AppTheme.make_flat(p["accent_soft"], 16, 10.0, 5.0))
	chap_btn.add_theme_stylebox_override("hover", AppTheme.make_flat(p["accent"], 16, 10.0, 5.0))
	chap_btn.add_theme_stylebox_override("pressed", AppTheme.make_flat(p["accent"], 16, 10.0, 5.0))
	chap_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chap_btn.add_theme_color_override("font_color", p["accent"])
	chap_btn.add_theme_color_override("font_hover_color", p["accent_fg"])
	chap_btn.add_theme_color_override("font_pressed_color", p["accent_fg"])
	chap_btn.disabled = not in_library
	chap_btn.pressed.connect(_on_resume_pressed.bind(novel_key, chapter))
	hbox.add_child(chap_btn)

	var remove_btn := Button.new()
	remove_btn.icon = REMOVE_ICON
	remove_btn.focus_mode = Control.FOCUS_NONE
	remove_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remove_btn.custom_minimum_size = Vector2(34, 34)
	remove_btn.tooltip_text = "Remove from history"
	AppTheme.style_ghost_icon_button(remove_btn, false)
	remove_btn.pressed.connect(_on_remove_entry_pressed.bind(novel_key))
	hbox.add_child(remove_btn)

	return hbox

func _date_group(ts: int) -> String:
	if ts <= 0:
		return "Earlier"
	var now_dict := Time.get_datetime_dict_from_system()
	var entry_dict := Time.get_datetime_dict_from_unix_time(ts)
	var today_str := "%04d-%02d-%02d" % [now_dict["year"], now_dict["month"], now_dict["day"]]
	var entry_str := "%04d-%02d-%02d" % [entry_dict["year"], entry_dict["month"], entry_dict["day"]]
	if entry_str == today_str:
		return "Today"
	var y_dict := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) - 86400)
	var y_str := "%04d-%02d-%02d" % [y_dict["year"], y_dict["month"], y_dict["day"]]
	if entry_str == y_str:
		return "Yesterday"
	return "Earlier"

func _format_time_only(ts: int) -> String:
	if ts <= 0:
		return ""
	var d := Time.get_datetime_dict_from_unix_time(ts)
	return "%02d:%02d" % [d["hour"], d["minute"]]

func _on_resume_pressed(novel_key: String, chapter: int) -> void:
	if not Globals.novel_data.novels.has(novel_key):
		_show_status("Novel is no longer in your library.")
		return
	Globals.selected_novel = novel_key
	Globals.selected_chapter = max(1, chapter)
	get_tree().change_scene_to_file("res://scene/read.tscn")

func _on_remove_entry_pressed(novel_key: String) -> void:
	Globals.novel_data.remove_history_entry(novel_key)
	Globals.save_info()
	_reload()

func _on_clear_history_button_pressed() -> void:
	if confirm_clear_dialog:
		confirm_clear_dialog.popup_centered()

func _on_confirm_clear_dialog_confirmed() -> void:
	Globals.novel_data.clear_history()
	Globals.save_info()
	_reload()
	_show_status("Reading history cleared.")

func _on_history_search_text_changed(new_text: String) -> void:
	search_query = new_text
	clear_search_btn.visible = not new_text.is_empty()
	_reload()

func _on_history_clear_search_pressed() -> void:
	search_input.text = ""
	search_query = ""
	clear_search_btn.visible = false
	_reload()

func _on_tab_container_tab_changed(tab: int) -> void:
	if tab == get_index():
		_reload()

func _show_status(msg: String) -> void:
	if status_label:
		status_label.text = msg
		status_label.visible = not msg.is_empty()
