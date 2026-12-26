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

var _voice_ids: PackedStringArray = PackedStringArray()
var _export_as_zip: bool = true
var _import_replace_mode: bool = false
var _pending_confirm_action: Callable

func _ready() -> void:
	window_expand.set_selected(Globals.novel_data.settings.get_or_add("window_expand", 2), true)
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
	if Globals and Globals.download_manager:
		if not Globals.download_manager.queue_updated.is_connected(_on_download_queue_updated):
			Globals.download_manager.queue_updated.connect(_on_download_queue_updated)
		_on_download_queue_updated(Globals.download_manager.get_pending_count(), Globals.download_manager.get_status_text())

func _on_window_expand_item_selected(index: int) -> void:
	get_window().content_scale_factor = window_expand.get_text_from_index(index).to_float()
	Globals.novel_data.settings.set("window_expand", index)
	Globals.display_settings_changed.emit()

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
