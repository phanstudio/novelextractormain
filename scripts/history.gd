extends Page

@onready var history_list: VBoxContainer = %HistoryList
@onready var empty_label: Label = %HistoryEmptyLabel
@onready var search_input: LineEdit = %HistorySearch
@onready var clear_search_btn: Button = %HistoryClearSearch
@onready var clear_all_btn: Button = %ClearHistoryButton
@onready var confirm_clear_dialog: ConfirmationDialog = %ConfirmClearDialog
@onready var status_label: Label = %HistoryStatusLabel

const PLAY_ICON = preload("res://assets/svg/play.svg")
const REMOVE_ICON = preload("res://assets/svg/x.svg")
const FALLBACK_COVER = preload("res://assets/svg/Leonardo_Phoenix_10_Create_an_eyecatching_splash_loading_scree_3.jpg")

var search_query: String = ""

func _ready() -> void:
	super._ready()
	_reload()

func _reload() -> void:
	for child in history_list.get_children():
		history_list.remove_child(child)
		child.queue_free()

	var entries: Array[Dictionary] = Globals.novel_data.history
	clear_all_btn.disabled = entries.is_empty()

	var q: String = search_query.strip_edges().to_lower()
	var shown_count: int = 0

	for entry in entries:
		var novel_key: String = str(entry.get("novel_key", ""))
		var novel_name: String = str(entry.get("novel_name", novel_key))
		var chapter: int = int(entry.get("chapter", 0))
		var ts: int = int(entry.get("timestamp", 0))

		if not q.is_empty():
			if not novel_name.to_lower().contains(q) and not novel_key.to_lower().contains(q):
				continue

		history_list.add_child(_build_history_card(novel_key, novel_name, chapter, ts))
		shown_count += 1

	if shown_count == 0:
		empty_label.visible = true
		if entries.is_empty():
			empty_label.text = "No reading history yet.\nStart reading a chapter to see it here."
		else:
			empty_label.text = "No history entries match '%s'" % search_query.strip_edges()
	else:
		empty_label.visible = false

func _build_history_card(novel_key: String, novel_name: String, chapter: int, ts: int) -> Control:
	var card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.101961, 0.105882, 0.184314, 1)
	card_style.content_margin_left = 10
	card_style.content_margin_top = 8
	card_style.content_margin_right = 10
	card_style.content_margin_bottom = 8
	card_style.corner_radius_top_left = 8
	card_style.corner_radius_top_right = 8
	card_style.corner_radius_bottom_right = 8
	card_style.corner_radius_bottom_left = 8
	card.add_theme_stylebox_override("panel", card_style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var cover := TextureRect.new()
	cover.custom_minimum_size = Vector2(52, 72)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var tex: Texture2D = null
	if Globals.novel_data.novels.has(novel_key):
		tex = Globals.novel_data.load_image(Globals.novel_data.novels[novel_key])
	cover.texture = tex if tex != null else FALLBACK_COVER
	hbox.add_child(cover)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	var title_lbl := Label.new()
	title_lbl.text = novel_name
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.max_lines_visible = 2
	info_vbox.add_child(title_lbl)

	var detail_lbl := Label.new()
	var in_library: bool = Globals.novel_data.novels.has(novel_key)
	var status_suffix: String = "" if in_library else " (Removed from library)"
	detail_lbl.text = "Chapter %d  •  %s%s" % [chapter, _format_timestamp(ts), status_suffix]
	detail_lbl.modulate = Color(0.75, 0.78, 0.88, 1.0)
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vbox.add_child(detail_lbl)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 4)
	hbox.add_child(actions)

	var resume_btn := Button.new()
	resume_btn.icon = PLAY_ICON
	resume_btn.tooltip_text = "Resume reading"
	resume_btn.disabled = not in_library
	resume_btn.pressed.connect(_on_resume_pressed.bind(novel_key, chapter))
	actions.add_child(resume_btn)

	var remove_btn := Button.new()
	remove_btn.icon = REMOVE_ICON
	remove_btn.flat = true
	remove_btn.tooltip_text = "Remove from history"
	remove_btn.pressed.connect(_on_remove_entry_pressed.bind(novel_key))
	actions.add_child(remove_btn)

	return card

func _format_timestamp(ts: int) -> String:
	if ts <= 0:
		return "Unknown time"
	var now_dict := Time.get_datetime_dict_from_system()
	var entry_dict := Time.get_datetime_dict_from_unix_time(ts)
	var time_str := "%02d:%02d" % [entry_dict["hour"], entry_dict["minute"]]
	var today_str := "%04d-%02d-%02d" % [now_dict["year"], now_dict["month"], now_dict["day"]]
	var entry_date_str := "%04d-%02d-%02d" % [entry_dict["year"], entry_dict["month"], entry_dict["day"]]
	if entry_date_str == today_str:
		return "Today, %s" % time_str
	var yesterday_unix: int = int(Time.get_unix_time_from_system()) - 86400
	var y_dict := Time.get_datetime_dict_from_unix_time(yesterday_unix)
	var yesterday_str := "%04d-%02d-%02d" % [y_dict["year"], y_dict["month"], y_dict["day"]]
	if entry_date_str == yesterday_str:
		return "Yesterday, %s" % time_str
	return "%s %s" % [entry_date_str, time_str]

func _on_resume_pressed(novel_key: String, chapter: int) -> void:
	if not Globals.novel_data.novels.has(novel_key):
		_show_status("Novel is no longer in your library.")
		return
	var novel: NovelData = Globals.novel_data.novels[novel_key]
	Globals.selected_novel = novel_key
	if chapter > 0 and novel.chapters.has(chapter):
		Globals.selected_chapter = chapter
		get_tree().change_scene_to_file("res://scene/read.tscn")
	else:
		get_tree().change_scene_to_file("res://scene/Novel.tscn")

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
