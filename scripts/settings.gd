extends Page

@onready var window_expand: OptionDropdown = %WindowExpand
@onready var immersive_mode_toggle: CheckButton = %ImmersiveModeToggle
@onready var default_voice_option: OptionButton = %DefaultVoiceOption
@onready var default_speed_slider: HSlider = %DefaultSpeedSlider
@onready var default_speed_value: Label = %DefaultSpeedValue
@onready var default_pitch_slider: HSlider = %DefaultPitchSlider
@onready var default_pitch_value: Label = %DefaultPitchValue
@onready var default_tts_vol_slider: HSlider = %DefaultTtsVolSlider
@onready var default_tts_vol_value: Label = %DefaultTtsVolValue
@onready var default_call_option: OptionButton = %DefaultCallOption
@onready var default_audio_option: OptionButton = %DefaultAudioOption
@onready var default_align_option: OptionButton = %DefaultAlignOption
@onready var default_skip_option: OptionButton = %DefaultSkipOption
@onready var auto_backup_option: OptionButton = %AutoBackupOption
@onready var include_chapters_toggle: CheckButton = %IncludeChaptersToggle
@onready var backups_list: VBoxContainer = %BackupsList
@onready var storage_summary_label: Label = %StorageSummaryLabel
@onready var clear_all_downloads_btn: Button = %ClearAllDownloadsButton
@onready var storage_list: VBoxContainer = %StorageList
@onready var smart_download_perm_toggle: CheckButton = %SmartDownloadPermToggle
@onready var temp_pool_size_option: OptionButton = %TempPoolSizeOption
@onready var download_queue_label: Label = %DownloadQueueLabel
@onready var resume_queue_btn: Button = %ResumeQueueButton
@onready var clear_queue_btn: Button = %ClearQueueButton
@onready var clear_temp_cache_btn: Button = %ClearTempCacheButton
@onready var status_label: Label = %SettingsStatusLabel
@onready var export_dialog: FileDialog = %ExportFileDialog
@onready var import_dialog: FileDialog = %ImportFileDialog
@onready var confirm_dialog: ConfirmationDialog = %ConfirmActionDialog

const AUTO_BACKUP_KEYS: Array[String] = ["off", "daily", "weekly"]
const INTERRUPT_MODES: Array[String] = ["pause", "duck", "keep"]
const TEMP_POOL_SIZES_MB: Array[int] = [25, 50, 100, 250]
const SETTINGS_TABS := [
	{"id": "appearance", "label": "Appearance"},
	{"id": "reader", "label": "Reader"},
	{"id": "downloads", "label": "Downloads"},
	{"id": "data", "label": "Data"},
]
const THEME_ORDER: Array[String] = ["dusk", "midnight", "parchment", "oled"]
const FONT_ORDER: Array[String] = ["lora", "garamond", "inter"]

var _voice_ids: PackedStringArray = PackedStringArray()
var _export_as_zip: bool = true
var _import_replace_mode: bool = false
var _pending_confirm_action: Callable
var _active_tab: String = "appearance"
var _tab_buttons: Dictionary = {}
var _theme_cards: Dictionary = {}
var _appearance_extras: Control = null
var _story_font_row: Control = null
var _read_aloud_row: Control = null
var _story_font_option: OptionButton = null
var _cover_pct_toggle: CheckButton = null
var _read_aloud_toggle: CheckButton = null

func _ready() -> void:
	_populate_window_expand_options()
	var saved_scale_idx: int = clampi(int(Globals.novel_data.settings.get("window_expand", 0)), 0, Globals.WINDOW_EXPAND_LABELS.size() - 1)
	window_expand.set_selected(saved_scale_idx, true)
	immersive_mode_toggle.set_pressed_no_signal(Globals.is_immersive_mode())

	var auto_key: String = str(Globals.novel_data.settings.get("auto_backup_interval", "off"))
	var auto_idx: int = max(0, AUTO_BACKUP_KEYS.find(auto_key))
	auto_backup_option.select(auto_idx)

	var include_chaps: bool = bool(Globals.novel_data.settings.get("backup_include_chapters", true))
	include_chapters_toggle.set_pressed_no_signal(include_chaps)

	_populate_default_voices()
	_sync_reading_defaults_ui()
	_sync_download_settings_ui()
	_refresh_backups_list()
	_refresh_storage_list()
	_setup_tabbed_settings_ui()
	_apply_theme()
	_select_settings_tab("appearance")
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_apply_theme)
	if Globals and Globals.download_manager:
		if not Globals.download_manager.queue_updated.is_connected(_on_download_queue_updated):
			Globals.download_manager.queue_updated.connect(_on_download_queue_updated)
		_on_download_queue_updated(Globals.download_manager.get_pending_count(), Globals.download_manager.get_status_text())

func _setup_tabbed_settings_ui() -> void:
	var main_vbox := get_node_or_null("MarginContainer/Main") as VBoxContainer
	var list_vbox := get_node_or_null("MarginContainer/Main/ScrollContainer/MarginContainer/VBoxContainer") as VBoxContainer
	if main_vbox == null or list_vbox == null:
		return

	# Horizontal Pill Tab Bar right under the title
	var tab_scroll := ScrollContainer.new()
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.custom_minimum_size = Vector2(0, 42)
	var tab_hbox := HBoxContainer.new()
	tab_hbox.add_theme_constant_override("separation", 6)
	tab_scroll.add_child(tab_hbox)

	for tab_def in SETTINGS_TABS:
		var tid: String = str(tab_def["id"])
		var btn := Button.new()
		btn.text = str(tab_def["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(74, 34)
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(_select_settings_tab.bind(tid))
		tab_hbox.add_child(btn)
		_tab_buttons[tid] = btn

	main_vbox.add_child(tab_scroll)
	main_vbox.move_child(tab_scroll, 1)

	# Appearance extras: 2x2 Whole-App Theme Cards + Show % on Covers toggle
	var app_box := VBoxContainer.new()
	app_box.add_theme_constant_override("separation", 12)
	var theme_hdr := Label.new()
	theme_hdr.text = "APP THEME"
	theme_hdr.add_theme_font_size_override("font_size", 11)
	theme_hdr.name = "ThemeHeaderLabel"
	app_box.add_child(theme_hdr)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	app_box.add_child(grid)

	for tid in THEME_ORDER:
		var pal: Dictionary = AppTheme.THEMES[tid]
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 56)
		card.focus_mode = Control.FOCUS_NONE
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = "%s\n%s" % [str(pal["label"]), str(pal["subtitle"])]
		card.add_theme_font_size_override("font_size", 12)
		card.pressed.connect(func(): Globals.set_app_theme_id(tid))
		grid.add_child(card)
		_theme_cards[tid] = card

	var pct_row := HBoxContainer.new()
	var pct_lbl := Label.new()
	pct_lbl.text = "Show % on Covers"
	pct_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pct_row.add_child(pct_lbl)
	_cover_pct_toggle = CheckButton.new()
	_cover_pct_toggle.set_pressed_no_signal(Globals.get_show_cover_percentage())
	_cover_pct_toggle.toggled.connect(func(on: bool): Globals.set_show_cover_percentage(on))
	pct_row.add_child(_cover_pct_toggle)
	app_box.add_child(pct_row)

	_appearance_extras = app_box
	list_vbox.add_child(app_box)
	list_vbox.move_child(app_box, 0)

	# Reader extra: Read-Aloud (TTS) Mode toggle + Default Story Font row
	var ra_row := HBoxContainer.new()
	var ra_lbl := Label.new()
	ra_lbl.text = "Read-Aloud (TTS) Mode"
	ra_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ra_row.add_child(ra_lbl)
	_read_aloud_toggle = CheckButton.new()
	_read_aloud_toggle.set_pressed_no_signal(Globals.is_read_aloud_enabled())
	_read_aloud_toggle.toggled.connect(func(on: bool): Globals.set_read_aloud_enabled(on))
	ra_row.add_child(_read_aloud_toggle)
	_read_aloud_row = ra_row
	list_vbox.add_child(ra_row)

	var font_row := HBoxContainer.new()
	var font_lbl := Label.new()
	font_lbl.text = "Default Story Font"
	font_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_row.add_child(font_lbl)
	_story_font_option = OptionButton.new()
	_story_font_option.custom_minimum_size = Vector2(160, 38)
	for fid in FONT_ORDER:
		_story_font_option.add_item(str(AppTheme.STORY_FONTS[fid]["label"]))
	_story_font_option.select(max(0, FONT_ORDER.find(Globals.get_story_font_id())))
	_story_font_option.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < FONT_ORDER.size():
			Globals.set_story_font_id(FONT_ORDER[idx])
	)
	font_row.add_child(_story_font_option)
	_story_font_row = font_row
	list_vbox.add_child(font_row)
	var r_hdr := list_vbox.get_node_or_null("ReadingDefaultsHeader")
	if r_hdr:
		list_vbox.move_child(ra_row, r_hdr.get_index() + 1)
		list_vbox.move_child(font_row, r_hdr.get_index() + 2)

func _select_settings_tab(tab_id: String) -> void:
	_active_tab = tab_id
	var list_vbox := get_node_or_null("MarginContainer/Main/ScrollContainer/MarginContainer/VBoxContainer") as VBoxContainer
	if list_vbox == null:
		return

	var tab_groups := {
		"appearance": ["DisplayHeader", "WindowExpand", "ImmersiveModeRow"],
		"reader": [
			"ReadingDefaultsHeader", "DefaultVoiceRow", "DefaultSpeedRow", "DefaultPitchRow",
			"DefaultTtsVolRow", "DefaultSampleButton", "DefaultCallRow", "DefaultAudioRow",
			"DefaultAlignRow", "DefaultSkipRow"
		],
		"downloads": [
			"SmartDownloadPermRow", "TempPoolSizeRow", "DownloadQueueLabel",
			"DownloadQueueButtons", "ClearTempCacheButton"
		],
		"data": [
			"ExportImportHeader", "ExportButtons", "ImportButtons",
			"BackupHeader", "AutoBackupRow", "IncludeChaptersRow", "CreateBackupButton",
			"BackupsTitle", "BackupsList", "StorageHeader", "StorageSummaryLabel",
			"ClearAllDownloadsButton", "StorageList", "CloudSaveHeader", "CloudSaveDesc", "CloudSaveButton"
		],
	}

	var allowed: Array = tab_groups.get(tab_id, [])
	for child in list_vbox.get_children():
		if child == _appearance_extras:
			child.visible = (tab_id == "appearance")
		elif child == _story_font_row or child == _read_aloud_row:
			child.visible = (tab_id == "reader")
		elif child is HSeparator:
			child.visible = false
		else:
			child.visible = (child.name in allowed)
	_style_tab_buttons()

func _style_tab_buttons() -> void:
	var p := AppTheme.get_palette()
	for tid in _tab_buttons.keys():
		var btn := _tab_buttons[tid] as Button
		if btn == null:
			continue
		if tid == _active_tab:
			AppTheme.style_primary_button(btn, 18)
		else:
			btn.add_theme_stylebox_override("normal", AppTheme.make_flat(p["surface"], 18, 12.0, 6.0))
			btn.add_theme_stylebox_override("hover", AppTheme.make_flat(p["surface2"], 18, 12.0, 6.0))
			btn.add_theme_stylebox_override("pressed", AppTheme.make_flat(p["accent_soft"], 18, 12.0, 6.0))
			btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			btn.add_theme_color_override("font_color", p["muted"])
			btn.add_theme_color_override("font_hover_color", p["fg"])

func _apply_theme() -> void:
	var p := AppTheme.get_palette()
	var outer := get_node_or_null("MarginContainer") as PanelContainer
	if outer:
		outer.add_theme_stylebox_override("panel", AppTheme.make_flat(p["bg"], 0, 16.0, 12.0))
	var inner := get_node_or_null("MarginContainer/Main/ScrollContainer/MarginContainer") as PanelContainer
	if inner:
		inner.add_theme_stylebox_override("panel", AppTheme.make_flat(p["bg"], 0, 2.0, 6.0))
	var title_lbl := get_node_or_null("MarginContainer/Main/title/Label") as Label
	if title_lbl:
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		AppTheme.style_editorial_header(title_lbl, 25)
	var list_vbox := get_node_or_null("MarginContainer/Main/ScrollContainer/MarginContainer/VBoxContainer") as VBoxContainer
	if list_vbox:
		for child in list_vbox.get_children():
			if child is Label and child.label_settings != null:
				child.label_settings = null
				child.add_theme_font_override("font", AppTheme.get_editorial_font())
				child.add_theme_font_size_override("font_size", 16)
				child.add_theme_color_override("font_color", p["fg"])
	if clear_temp_cache_btn:
		AppTheme.style_danger_button(clear_temp_cache_btn, 12)
	if clear_all_downloads_btn:
		AppTheme.style_danger_button(clear_all_downloads_btn, 12)
	var save_btn := get_node_or_null("MarginContainer/Main/footer/Button") as Button
	if save_btn:
		save_btn.custom_minimum_size = Vector2(120, 40)
		AppTheme.style_primary_button(save_btn, 18)
	if window_expand:
		var opt := window_expand.get_node_or_null("OptionButton") as OptionButton
		if opt:
			opt.custom_minimum_size = Vector2(92, 38)
	var cur_tid: String = Globals.get_app_theme_id()
	for tid in _theme_cards.keys():
		var card := _theme_cards[tid] as Button
		if card == null:
			continue
		var tpal: Dictionary = AppTheme.THEMES[tid]
		var is_cur: bool = (tid == cur_tid)
		# Borderless tonal surface on inactive cards; clean 2px accent ring only on active card
		card.add_theme_stylebox_override("normal", AppTheme.make_flat(tpal["surface"], 12, 12.0, 8.0, tpal["accent"], 2 if is_cur else 0))
		card.add_theme_stylebox_override("hover", AppTheme.make_flat(tpal["surface2"], 12, 12.0, 8.0, tpal["accent"], 2))
		card.add_theme_stylebox_override("pressed", AppTheme.make_flat(tpal["surface2"], 12, 12.0, 8.0, tpal["accent"], 2))
		card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		card.add_theme_color_override("font_color", tpal["fg"])
		card.add_theme_color_override("font_hover_color", tpal["fg"])
		card.add_theme_color_override("font_pressed_color", tpal["accent"])
	_style_tab_buttons()

func _populate_window_expand_options() -> void:
	if window_expand == null:
		return
	var opt := window_expand.get_node_or_null("OptionButton") as OptionButton
	if opt == null:
		return
	opt.clear()
	for i in range(Globals.WINDOW_EXPAND_LABELS.size()):
		opt.add_item(Globals.WINDOW_EXPAND_LABELS[i], i)

func _on_window_expand_item_selected(index: int) -> void:
	Globals.novel_data.settings["window_expand"] = index
	Globals.apply_display_settings()
	Globals.save_info()

func _on_immersive_mode_toggled(toggled_on: bool) -> void:
	Globals.set_immersive_mode(toggled_on, true)
	Globals.save_info()

func _on_auto_backup_option_item_selected(index: int) -> void:
	if index >= 0 and index < AUTO_BACKUP_KEYS.size():
		Globals.novel_data.settings["auto_backup_interval"] = AUTO_BACKUP_KEYS[index]
		Globals.save_info()
		_show_status("Auto-backup set to %s." % auto_backup_option.get_item_text(index))

func _on_include_chapters_toggled(toggled_on: bool) -> void:
	Globals.novel_data.settings["backup_include_chapters"] = toggled_on
	Globals.save_info()

func _on_export_zip_button_pressed() -> void:
	_export_as_zip = true
	var default_name := "novelextractor_library_%s.zip" % LibraryBackupManager.build_timestamp_slug()
	export_dialog.filters = PackedStringArray(["*.zip ; Library Full Archive"])
	export_dialog.current_dir = LibraryBackupManager.get_default_export_dir()
	export_dialog.current_file = default_name
	export_dialog.popup_centered()

func _on_export_json_button_pressed() -> void:
	_export_as_zip = false
	var default_name := "novelextractor_library_%s.json" % LibraryBackupManager.build_timestamp_slug()
	export_dialog.filters = PackedStringArray(["*.json ; Library JSON"])
	export_dialog.current_dir = LibraryBackupManager.get_default_export_dir()
	export_dialog.current_file = default_name
	export_dialog.popup_centered()

func _on_export_file_selected(path: String) -> void:
	var res: Dictionary
	if _export_as_zip:
		if not path.to_lower().ends_with(".zip"):
			path += ".zip"
		res = LibraryBackupManager.export_library_zip(Globals.novel_data, path, true)
	else:
		if not path.to_lower().ends_with(".json"):
			path += ".json"
		res = LibraryBackupManager.export_library_json(Globals.novel_data, path)

	if res.get("ok", false):
		_show_status("Exported %d novel(s) (%d chapters) to:\n%s" % [
			int(res.get("novel_count", 0)),
			int(res.get("chapter_count", 0)),
			path
		])
	else:
		_show_status("Export failed: %s" % str(res.get("error", "Unknown error")), true)

func _on_import_merge_button_pressed() -> void:
	_import_replace_mode = false
	import_dialog.current_dir = LibraryBackupManager.get_default_export_dir()
	import_dialog.popup_centered()

func _on_import_replace_button_pressed() -> void:
	_ask_confirm(
		"Replace Library",
		"Importing in Replace mode will overwrite your current library and history. Continue?",
		func():
			_import_replace_mode = true
			import_dialog.current_dir = LibraryBackupManager.get_default_export_dir()
			import_dialog.popup_centered()
	)

func _on_import_file_selected(path: String) -> void:
	var res: Dictionary = LibraryBackupManager.import_library(
		Globals.novel_data,
		path,
		_import_replace_mode
	)
	if res.get("ok", false):
		Globals.save_info()
		Globals.apply_display_settings()
		_show_status("Imported %d novel(s), %d chapter(s), %d history item(s)." % [
			int(res.get("novels_imported", 0)),
			int(res.get("chapters_imported", 0)),
			int(res.get("history_imported", 0)),
		])
	else:
		_show_status("Import failed: %s" % str(res.get("error", "Unknown error")), true)

func _on_create_backup_button_pressed() -> void:
	var include_chaps: bool = include_chapters_toggle.button_pressed
	var res: Dictionary = LibraryBackupManager.create_backup(Globals.novel_data, include_chaps, false)
	if res.get("ok", false):
		_show_status("Backup created (%d novel(s), %d chapter(s))." % [
			int(res.get("novel_count", 0)),
			int(res.get("chapter_count", 0)),
		])
		_refresh_backups_list()
	else:
		_show_status("Backup failed: %s" % str(res.get("error", "Unknown error")), true)

func _refresh_backups_list() -> void:
	for child in backups_list.get_children():
		backups_list.remove_child(child)
		child.queue_free()

	var backups: Array[Dictionary] = LibraryBackupManager.list_backups()
	if backups.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No backups saved yet."
		empty_lbl.modulate = Color(0.75, 0.78, 0.88, 1.0)
		backups_list.add_child(empty_lbl)
		return

	for item in backups:
		backups_list.add_child(_build_backup_row(item))

func _build_backup_row(item: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.101961, 0.105882, 0.184314, 1)
	style.content_margin_left = 10
	style.content_margin_top = 6
	style.content_margin_right = 10
	style.content_margin_bottom = 6
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	panel.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(info)

	var name_lbl := Label.new()
	name_lbl.text = str(item["filename"])
	name_lbl.clip_text = true
	info.add_child(name_lbl)

	var meta_lbl := Label.new()
	var kind_tag: String = "Auto" if bool(item["is_auto"]) else "Manual"
	meta_lbl.text = "%s  •  %s" % [kind_tag, LibraryBackupManager.format_size(int(item["size_bytes"]))]
	meta_lbl.modulate = Color(0.75, 0.78, 0.88, 1.0)
	info.add_child(meta_lbl)

	var backup_path: String = str(item["path"])
	var restore_btn := Button.new()
	restore_btn.text = "Restore"
	restore_btn.pressed.connect(_on_restore_backup_pressed.bind(backup_path, str(item["filename"])))
	hbox.add_child(restore_btn)

	var delete_btn := Button.new()
	delete_btn.text = "Delete"
	delete_btn.pressed.connect(_on_delete_backup_pressed.bind(backup_path, str(item["filename"])))
	hbox.add_child(delete_btn)

	return panel

func _on_restore_backup_pressed(backup_path: String, filename: String) -> void:
	_ask_confirm(
		"Restore Backup",
		"Restore '%s'? This will replace your current library and history." % filename,
		func():
			var res: Dictionary = LibraryBackupManager.restore_backup(Globals.novel_data, backup_path)
			if res.get("ok", false):
				Globals.save_info()
				Globals.apply_display_settings()
				_show_status("Restored %d novel(s) and %d chapter(s) from %s." % [
					int(res.get("novels_imported", 0)),
					int(res.get("chapters_imported", 0)),
					filename,
				])
			else:
				_show_status("Restore failed: %s" % str(res.get("error", "Unknown error")), true)
	)

func _on_delete_backup_pressed(backup_path: String, filename: String) -> void:
	_ask_confirm(
		"Delete Backup",
		"Permanently delete backup '%s'?" % filename,
		func():
			var err: Error = LibraryBackupManager.delete_backup(backup_path)
			if err == OK:
				_show_status("Deleted backup %s." % filename)
				_refresh_backups_list()
			else:
				_show_status("Failed to delete backup (error %d)." % err, true)
	)

func _ask_confirm(title_text: String, body_text: String, on_confirm: Callable) -> void:
	_pending_confirm_action = on_confirm
	confirm_dialog.title = title_text
	confirm_dialog.dialog_text = body_text
	confirm_dialog.popup_centered()

func _on_confirm_action_dialog_confirmed() -> void:
	if _pending_confirm_action.is_valid():
		var cb: Callable = _pending_confirm_action
		_pending_confirm_action = Callable()
		cb.call()

func _show_status(msg: String, is_error: bool = false) -> void:
	if status_label:
		status_label.text = msg
		status_label.modulate = Color(0.95, 0.35, 0.38, 1.0) if is_error else Color(0.55, 0.92, 0.65, 1.0)
		status_label.visible = not msg.is_empty()

func _on_tab_container_tab_changed(tab: int) -> void:
	if tab == get_index():
		_sync_reading_defaults_ui()
		_refresh_backups_list()
		_refresh_storage_list()

func _format_voice_label(raw_id: String, index: int) -> String:
	var cleaned: String = raw_id
	if ":" in cleaned:
		cleaned = cleaned.split(":")[-1]
	cleaned = cleaned.replace("com.samsung.SMT.", "").replace("com.google.android.tts.", "")
	cleaned = cleaned.replace("#", " ").replace("_", " ").replace("-", " ").strip_edges()
	while "  " in cleaned:
		cleaned = cleaned.replace("  ", " ")
	if cleaned.is_empty():
		cleaned = "Voice %d" % (index + 1)
	if cleaned.length() > 24:
		cleaned = cleaned.substr(0, 21) + "..."
	return cleaned

func _populate_default_voices() -> void:
	if not default_voice_option:
		return
	default_voice_option.clear()
	_voice_ids = DisplayServer.tts_get_voices_for_language("en")
	var popup := default_voice_option.get_popup()
	if popup:
		popup.max_size = Vector2i(360, 320)
	if _voice_ids.is_empty():
		default_voice_option.add_item("Default Voice", 0)
		default_voice_option.disabled = true
		return
	default_voice_option.disabled = false
	for i in range(_voice_ids.size()):
		default_voice_option.add_item(_format_voice_label(_voice_ids[i], i), i)

func _sync_reading_defaults_ui() -> void:
	if not Globals or not Globals.novel_data:
		return
	var s: Dictionary = Globals.novel_data.settings
	if default_voice_option and not _voice_ids.is_empty():
		var saved_v: String = str(s.get("tts_voice", Globals.voice_id if Globals.voice_id else ""))
		var idx: int = _voice_ids.find(saved_v)
		default_voice_option.select(idx if idx >= 0 else 0)
	var rate: float = clampf(float(s.get("tts_rate", 1.0)), 0.5, 2.5)
	if default_speed_slider:
		default_speed_slider.set_value_no_signal(rate)
		default_speed_value.text = "%.1fx" % rate
	var pitch: float = clampf(float(s.get("tts_pitch", 1.0)), 0.5, 2.0)
	if default_pitch_slider:
		default_pitch_slider.set_value_no_signal(pitch)
		default_pitch_value.text = "%.1f" % pitch
	var vol: int = clampi(int(s.get("tts_volume", 100)), 0, 100)
	if default_tts_vol_slider:
		default_tts_vol_slider.set_value_no_signal(vol)
		default_tts_vol_value.text = "%d%%" % vol
	if default_call_option:
		default_call_option.select(max(0, INTERRUPT_MODES.find(str(s.get("interrupt_calls", "pause")))))
	if default_audio_option:
		default_audio_option.select(max(0, INTERRUPT_MODES.find(str(s.get("interrupt_audio", "pause")))))
	if default_align_option:
		default_align_option.select(clampi(int(s.get("text_align", 0)), 0, default_align_option.item_count - 1))
	if default_skip_option:
		default_skip_option.select(clampi(int(s.get("skip_last_few", 0)), 0, default_skip_option.item_count - 1))

func _apply_reading_defaults_live() -> void:
	if Globals and Globals.tts_model:
		Globals.tts_model.apply_tts_settings()

func _on_default_voice_selected(index: int) -> void:
	if index >= 0 and index < _voice_ids.size():
		Globals.voice_id = _voice_ids[index]
		Globals.novel_data.settings["tts_voice"] = Globals.voice_id
		_apply_reading_defaults_live()

func _on_default_speed_changed(val: float) -> void:
	default_speed_value.text = "%.1fx" % val
	Globals.novel_data.settings["tts_rate"] = val
	_apply_reading_defaults_live()

func _on_default_pitch_changed(val: float) -> void:
	default_pitch_value.text = "%.1f" % val
	Globals.novel_data.settings["tts_pitch"] = val
	_apply_reading_defaults_live()

func _on_default_tts_vol_changed(val: float) -> void:
	default_tts_vol_value.text = "%d%%" % int(val)
	Globals.novel_data.settings["tts_volume"] = int(val)
	_apply_reading_defaults_live()

func _on_default_sample_pressed() -> void:
	var vid: String = str(Globals.voice_id) if Globals.voice_id else ""
	if vid.is_empty() and not _voice_ids.is_empty():
		vid = _voice_ids[0]
	if vid.is_empty():
		return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(
		"This is a sample of your default reading voice.",
		vid,
		int(default_tts_vol_slider.value),
		float(default_pitch_slider.value),
		float(default_speed_slider.value)
	)

func _on_default_call_selected(index: int) -> void:
	if index >= 0 and index < INTERRUPT_MODES.size():
		Globals.novel_data.settings["interrupt_calls"] = INTERRUPT_MODES[index]
		_apply_reading_defaults_live()

func _on_default_audio_selected(index: int) -> void:
	if index >= 0 and index < INTERRUPT_MODES.size():
		Globals.novel_data.settings["interrupt_audio"] = INTERRUPT_MODES[index]
		_apply_reading_defaults_live()

func _on_default_align_selected(index: int) -> void:
	Globals.novel_data.settings["text_align"] = index

func _on_default_skip_selected(index: int) -> void:
	Globals.novel_data.settings["skip_last_few"] = index

func _refresh_storage_list() -> void:
	if not storage_list or not storage_summary_label:
		return
	for child in storage_list.get_children():
		storage_list.remove_child(child)
		child.queue_free()

	var summary: Dictionary = LibraryBackupManager.get_storage_summary(Globals.novel_data)
	var dl_bytes: int = int(summary.get("downloads_bytes", 0))
	var bk_bytes: int = int(summary.get("backups_bytes", 0))
	var temp_bytes: int = Globals.novel_data.get_temp_pool_bytes() if Globals and Globals.novel_data else 0
	storage_summary_label.text = "Downloads: %s  •  Temp: %s  •  Backups: %s" % [
		LibraryBackupManager.format_size(dl_bytes),
		LibraryBackupManager.format_size(temp_bytes),
		LibraryBackupManager.format_size(bk_bytes),
	]
	if clear_temp_cache_btn:
		clear_temp_cache_btn.disabled = (temp_bytes == 0)

	var novels: Array = summary.get("novels", [])
	if clear_all_downloads_btn:
		clear_all_downloads_btn.disabled = novels.is_empty()

	if novels.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No downloaded chapters stored."
		empty_lbl.modulate = Color(0.75, 0.78, 0.88, 1.0)
		storage_list.add_child(empty_lbl)
		return

	for item in novels:
		storage_list.add_child(_build_storage_row(item))

func _build_storage_row(item: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.101961, 0.105882, 0.184314, 1)
	style.content_margin_left = 10
	style.content_margin_top = 6
	style.content_margin_right = 10
	style.content_margin_bottom = 6
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	panel.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(info)

	var name_lbl := Label.new()
	name_lbl.text = str(item["name"])
	name_lbl.clip_text = true
	info.add_child(name_lbl)

	var meta_lbl := Label.new()
	meta_lbl.text = "%d chapter(s)  •  %s" % [
		int(item["chapter_count"]),
		LibraryBackupManager.format_size(int(item["size_bytes"])),
	]
	meta_lbl.modulate = Color(0.75, 0.78, 0.88, 1.0)
	info.add_child(meta_lbl)

	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.pressed.connect(_on_clear_novel_downloads_pressed.bind(str(item["key"]), str(item["name"])))
	hbox.add_child(clear_btn)

	return panel

func _on_clear_novel_downloads_pressed(novel_key: String, novel_name: String) -> void:
	_ask_confirm(
		"Clear Downloads",
		"Delete downloaded chapters for '%s'? Your library entry and reading progress will be kept." % novel_name,
		func():
			var count: int = LibraryBackupManager.clear_novel_downloads(Globals.novel_data, novel_key)
			Globals.save_info()
			_show_status("Cleared %d downloaded chapter(s) for %s." % [count, novel_name])
			_refresh_storage_list()
	)

func _on_clear_all_downloads_button_pressed() -> void:
	_ask_confirm(
		"Clear All Downloads",
		"Delete all downloaded chapters across your entire library? Your library entries and reading progress will be kept.",
		func():
			var count: int = LibraryBackupManager.clear_all_downloads(Globals.novel_data)
			Globals.save_info()
			_show_status("Cleared %d downloaded chapter(s)." % count)
			_refresh_storage_list()
	)

func _on_button_pressed() -> void:
	Globals.save_info()
	_show_status("Settings saved.")

func _sync_download_settings_ui() -> void:
	if not Globals or not Globals.novel_data:
		return
	var s: Dictionary = Globals.novel_data.settings
	if smart_download_perm_toggle:
		smart_download_perm_toggle.set_pressed_no_signal(bool(s.get("smart_download_permanent", false)))
	if temp_pool_size_option:
		var mb: int = int(s.get("temp_pool_max_mb", 50))
		var idx: int = TEMP_POOL_SIZES_MB.find(mb)
		temp_pool_size_option.select(idx if idx >= 0 else 1)

func _on_smart_download_perm_toggled(toggled_on: bool) -> void:
	Globals.novel_data.settings["smart_download_permanent"] = toggled_on
	Globals.save_info()
	_show_status("Smart downloads will save %s." % ("permanently" if toggled_on else "to Temp Pool"))

func _on_temp_pool_size_selected(index: int) -> void:
	if index >= 0 and index < TEMP_POOL_SIZES_MB.size():
		var mb: int = TEMP_POOL_SIZES_MB[index]
		Globals.novel_data.settings["temp_pool_max_mb"] = mb
		Globals.novel_data.enforce_temp_pool_limit(mb)
		Globals.save_info()
		_refresh_storage_list()
		_show_status("Max temp pool set to %d MB." % mb)

func _on_download_queue_updated(pending_count: int, state_text: String) -> void:
	if download_queue_label:
		download_queue_label.text = "Download Queue: %s" % state_text
	if resume_queue_btn:
		resume_queue_btn.disabled = (pending_count == 0)
	if clear_queue_btn:
		clear_queue_btn.disabled = (pending_count == 0)

func _on_resume_queue_pressed() -> void:
	if Globals and Globals.download_manager:
		Globals.download_manager.resume_now()

func _on_clear_queue_pressed() -> void:
	if Globals and Globals.download_manager:
		Globals.download_manager.clear_queue()
		_show_status("Download queue cleared.")

func _on_clear_temp_cache_pressed() -> void:
	var cleared: int = Globals.novel_data.clear_temp_pool()
	Globals.save_info()
	_refresh_storage_list()
	_show_status("Cleared %d temporary chapter(s)." % cleared)
