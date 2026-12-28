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
	{"id": "appearance", "label": "Theme"},
	{"id": "reader", "label": "Reader"},
	{"id": "downloads", "label": "Cache"},
	{"id": "data", "label": "Data"},
]
const THEME_ORDER: Array[String] = ["dusk", "midnight", "parchment", "oled"]
const FONT_ORDER: Array[String] = ["lora", "garamond", "inter"]
const LAYOUT_KEYS: Array[String] = ["auto", "2col", "3col", "centered"]
const LAYOUT_LABELS: Array[String] = ["Auto Fill", "2 Columns", "3 Columns", "Centered"]
const ICON_TRASH = preload("res://assets/svg/luxury/trash_thin.svg")
const ICON_RESTORE = preload("res://assets/svg/luxury/restore_thin.svg")

var _voice_ids: PackedStringArray = PackedStringArray()
var _export_as_zip: bool = true
var _import_replace_mode: bool = false
var _pending_confirm_action: Callable
var _active_tab: String = "appearance"
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {} # tab_id -> VBoxContainer
var _theme_cards: Dictionary = {}
var _story_font_option: OptionButton = null
var _cover_pct_toggle: CheckButton = null
var _read_aloud_toggle: CheckButton = null
var _library_layout_option: OptionButton = null
var _export_include_chapters_toggle: CheckButton = null
var _segmented_wrap: PanelContainer = null
var _storage_bar_wrap: VBoxContainer = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_bar: ProgressBar = null
var _toast_tween: Tween = null
var _import_mode_dialog: AcceptDialog = null
var _pending_import_path: String = ""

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

func _make_section_header(title: String) -> Label:
	var lbl := Label.new()
	lbl.text = title.to_upper()
	lbl.theme_type_variation = &"SectionHeader"
	return lbl

func _make_inset_card() -> Dictionary:
	var card := PanelContainer.new()
	card.theme_type_variation = &"InsetCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)
	return {"card": card, "box": vbox}

func _move_existing(src_parent: Node, node_name: String, dst_parent: Node) -> Node:
	var n := src_parent.get_node_or_null(node_name)
	if n != null:
		n.reparent(dst_parent, false)
		n.visible = true
	return n

func _setup_tabbed_settings_ui() -> void:
	var main_vbox := get_node_or_null("MarginContainer/Main") as VBoxContainer
	var list_vbox := get_node_or_null("MarginContainer/Main/ScrollContainer/MarginContainer/VBoxContainer") as VBoxContainer
	if main_vbox == null or list_vbox == null:
		return

	# Use SCROLL_MODE_SHOW_NEVER + clip_contents so wide children NEVER push Settings off-screen!
	var main_scroll := get_node_or_null("MarginContainer/Main/ScrollContainer") as ScrollContainer
	if main_scroll:
		main_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		main_scroll.clip_contents = true

	# Hide redundant bottom Save footer (all settings auto-save immediately)
	var footer := main_vbox.get_node_or_null("footer")
	if footer:
		footer.visible = false

	# Full-width non-scrolling segmented pill bar (ZERO horizontal scrollbar, never clips Data!)
	_segmented_wrap = PanelContainer.new()
	_segmented_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tab_hbox := HBoxContainer.new()
	tab_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hbox.add_theme_constant_override("separation", 4)
	_segmented_wrap.add_child(tab_hbox)

	for tab_def in SETTINGS_TABS:
		var tid: String = str(tab_def["id"])
		var btn := Button.new()
		btn.text = str(tab_def["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.pressed.connect(_select_settings_tab.bind(tid))
		tab_hbox.add_child(btn)
		_tab_buttons[tid] = btn

	main_vbox.add_child(_segmented_wrap)
	main_vbox.move_child(_segmented_wrap, 1)

	# Build 4 clean tab page containers using real InsetCard theme variation
	for tab_def in SETTINGS_TABS:
		var tid: String = str(tab_def["id"])
		var page := VBoxContainer.new()
		page.name = "TabPage_%s" % tid
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 14)
		_tab_pages[tid] = page

	# --- 1. APPEARANCE TAB ---
	var app_page: VBoxContainer = _tab_pages["appearance"]
	app_page.add_child(_make_section_header("App Theme"))
	var swatch_row := HBoxContainer.new()
	swatch_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	swatch_row.add_theme_constant_override("separation", 10)
	app_page.add_child(swatch_row)
	for tid in THEME_ORDER:
		var pal: Dictionary = AppTheme.THEMES[tid]
		var card := _build_tachiyomi_theme_swatch(tid, pal)
		swatch_row.add_child(card)
		_theme_cards[tid] = card

	app_page.add_child(_make_section_header("Display & Library"))
	var disp_card := _make_inset_card()
	app_page.add_child(disp_card["card"])
	var disp_box: VBoxContainer = disp_card["box"]

	# Library Layout row
	var lay_row := HBoxContainer.new()
	var lay_lbl := Label.new()
	lay_lbl.text = "Library Layout"
	lay_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lay_row.add_child(lay_lbl)
	_library_layout_option = OptionButton.new()
	_library_layout_option.custom_minimum_size = Vector2(124, 38)
	for lbl_txt in LAYOUT_LABELS:
		_library_layout_option.add_item(lbl_txt)
	_library_layout_option.select(max(0, LAYOUT_KEYS.find(Globals.get_library_layout_mode())))
	_library_layout_option.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < LAYOUT_KEYS.size():
			Globals.set_library_layout_mode(LAYOUT_KEYS[idx])
	)
	lay_row.add_child(_library_layout_option)
	disp_box.add_child(lay_row)
	disp_box.add_child(HSeparator.new())

	# Show % on Covers row
	var pct_row := HBoxContainer.new()
	var pct_lbl := Label.new()
	pct_lbl.text = "Show % on Covers"
	pct_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pct_row.add_child(pct_lbl)
	_cover_pct_toggle = CheckButton.new()
	_cover_pct_toggle.set_pressed_no_signal(Globals.get_show_cover_percentage())
	_cover_pct_toggle.toggled.connect(func(on: bool): Globals.set_show_cover_percentage(on))
	pct_row.add_child(_cover_pct_toggle)
	disp_box.add_child(pct_row)
	disp_box.add_child(HSeparator.new())

	var we_node := _move_existing(list_vbox, "WindowExpand", disp_box)
	if we_node:
		var we_lbl := we_node.get_node_or_null("Label") as Label
		if we_lbl:
			we_lbl.text = "UI Scale"
	disp_box.add_child(HSeparator.new())
	_move_existing(list_vbox, "ImmersiveModeRow", disp_box)

	# --- 2. READER TAB ---
	var rdr_page: VBoxContainer = _tab_pages["reader"]
	rdr_page.add_child(_make_section_header("Reading Experience"))
	var r_exp := _make_inset_card()
	rdr_page.add_child(r_exp["card"])
	var r_exp_box: VBoxContainer = r_exp["box"]

	var ra_row := HBoxContainer.new()
	var ra_lbl := Label.new()
	ra_lbl.text = "Read-Aloud (TTS) Mode"
	ra_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ra_row.add_child(ra_lbl)
	_read_aloud_toggle = CheckButton.new()
	_read_aloud_toggle.set_pressed_no_signal(Globals.is_read_aloud_enabled())
	_read_aloud_toggle.toggled.connect(func(on: bool): Globals.set_read_aloud_enabled(on))
	ra_row.add_child(_read_aloud_toggle)
	r_exp_box.add_child(ra_row)
	r_exp_box.add_child(HSeparator.new())

	var font_row := HBoxContainer.new()
	var font_lbl := Label.new()
	font_lbl.text = "Story Font"
	font_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_lbl.clip_text = true
	font_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	font_row.add_child(font_lbl)
	_story_font_option = OptionButton.new()
	_story_font_option.custom_minimum_size = Vector2(132, 38)
	_story_font_option.fit_to_longest_item = false
	_story_font_option.clip_text = true
	_story_font_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for fid in FONT_ORDER:
		_story_font_option.add_item(str(AppTheme.STORY_FONTS[fid]["label"]))
	_story_font_option.select(max(0, FONT_ORDER.find(Globals.get_story_font_id())))
	_story_font_option.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < FONT_ORDER.size():
			Globals.set_story_font_id(FONT_ORDER[idx])
	)
	font_row.add_child(_story_font_option)
	r_exp_box.add_child(font_row)
	r_exp_box.add_child(HSeparator.new())
	_move_existing(list_vbox, "DefaultAlignRow", r_exp_box)
	r_exp_box.add_child(HSeparator.new())
	_move_existing(list_vbox, "DefaultSkipRow", r_exp_box)

	rdr_page.add_child(_make_section_header("Voice & Audio"))
	var r_voice := _make_inset_card()
	rdr_page.add_child(r_voice["card"])
	var r_voice_box: VBoxContainer = r_voice["box"]
	_move_existing(list_vbox, "DefaultVoiceRow", r_voice_box)
	_move_existing(list_vbox, "DefaultSpeedRow", r_voice_box)
	_move_existing(list_vbox, "DefaultPitchRow", r_voice_box)
	_move_existing(list_vbox, "DefaultTtsVolRow", r_voice_box)
	_move_existing(list_vbox, "DefaultSampleButton", r_voice_box)

	rdr_page.add_child(_make_section_header("Interruptions"))
	var r_int := _make_inset_card()
	rdr_page.add_child(r_int["card"])
	var r_int_box: VBoxContainer = r_int["box"]
	_move_existing(list_vbox, "DefaultCallRow", r_int_box)
	r_int_box.add_child(HSeparator.new())
	_move_existing(list_vbox, "DefaultAudioRow", r_int_box)

	# --- 3. DOWNLOADS TAB ---
	var dl_page: VBoxContainer = _tab_pages["downloads"]
	dl_page.add_child(_make_section_header("Smart Downloads"))
	var dl_c1 := _make_inset_card()
	dl_page.add_child(dl_c1["card"])
	var dl_b1: VBoxContainer = dl_c1["box"]
	var save_temp_row := _move_existing(list_vbox, "SmartDownloadPermRow", dl_b1)
	if save_temp_row:
		var st_lbl := save_temp_row.get_node_or_null("Label") as Label
		if st_lbl:
			st_lbl.text = "Save Temp:"
			st_lbl.clip_text = true
			st_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	dl_b1.add_child(HSeparator.new())
	var pool_row := _move_existing(list_vbox, "TempPoolSizeRow", dl_b1)
	if pool_row:
		var pl_lbl := pool_row.get_node_or_null("Label") as Label
		if pl_lbl:
			pl_lbl.text = "Download Pool:"
			pl_lbl.clip_text = true
			pl_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	dl_page.add_child(_make_section_header("Queue & Temp Cache"))
	var dl_c2 := _make_inset_card()
	dl_page.add_child(dl_c2["card"])
	var dl_b2: VBoxContainer = dl_c2["box"]
	_move_existing(list_vbox, "DownloadQueueLabel", dl_b2)
	_move_existing(list_vbox, "DownloadQueueButtons", dl_b2)
	_move_existing(list_vbox, "ClearTempCacheButton", dl_b2)

	# --- 4. DATA TAB ---
	var dt_page: VBoxContainer = _tab_pages["data"]
	dt_page.add_child(_make_section_header("Library Export & Import"))
	var dt_c1 := _make_inset_card()
	dt_page.add_child(dt_c1["card"])
	var dt_b1: VBoxContainer = dt_c1["box"]

	# Unified Export toggle (ON = .zip with chapters, OFF = lightweight .json)
	var exp_tog_row := HBoxContainer.new()
	var exp_tog_lbl := Label.new()
	exp_tog_lbl.text = "Include Chapters (.zip)"
	exp_tog_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exp_tog_row.add_child(exp_tog_lbl)
	_export_include_chapters_toggle = CheckButton.new()
	_export_include_chapters_toggle.set_pressed_no_signal(true)
	exp_tog_row.add_child(_export_include_chapters_toggle)
	dt_b1.add_child(exp_tog_row)

	var unified_transfer_row := HBoxContainer.new()
	unified_transfer_row.add_theme_constant_override("separation", 8)
	var unified_export_btn := Button.new()
	unified_export_btn.name = "UnifiedExportButton"
	unified_export_btn.text = "Export Library"
	unified_export_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unified_export_btn.custom_minimum_size = Vector2(0, 42)
	unified_export_btn.focus_mode = Control.FOCUS_NONE
	unified_export_btn.theme_type_variation = &"PrimaryButton"
	unified_export_btn.pressed.connect(_on_unified_export_pressed)
	unified_transfer_row.add_child(unified_export_btn)

	var unified_import_btn := Button.new()
	unified_import_btn.name = "UnifiedImportButton"
	unified_import_btn.text = "Import Library"
	unified_import_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unified_import_btn.custom_minimum_size = Vector2(0, 42)
	unified_import_btn.focus_mode = Control.FOCUS_NONE
	unified_import_btn.pressed.connect(_on_unified_import_pressed)
	unified_transfer_row.add_child(unified_import_btn)
	dt_b1.add_child(unified_transfer_row)

	dt_page.add_child(_make_section_header("Backup & Restore"))
	var dt_c2 := _make_inset_card()
	dt_page.add_child(dt_c2["card"])
	var dt_b2: VBoxContainer = dt_c2["box"]
	_move_existing(list_vbox, "AutoBackupRow", dt_b2)
	dt_b2.add_child(HSeparator.new())
	var inc_row := _move_existing(list_vbox, "IncludeChaptersRow", dt_b2)
	if inc_row:
		var inc_lbl := inc_row.get_node_or_null("Label") as Label
		if inc_lbl:
			inc_lbl.text = "Include Chapters:"
			inc_lbl.clip_text = true
			inc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_move_existing(list_vbox, "CreateBackupButton", dt_b2)
	_move_existing(list_vbox, "BackupsTitle", dt_b2)
	_move_existing(list_vbox, "BackupsList", dt_b2)

	dt_page.add_child(_make_section_header("Storage"))
	var dt_c3 := _make_inset_card()
	dt_page.add_child(dt_c3["card"])
	var dt_b3: VBoxContainer = dt_c3["box"]
	_storage_bar_wrap = VBoxContainer.new()
	_storage_bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_storage_bar_wrap.add_theme_constant_override("separation", 8)
	dt_b3.add_child(_storage_bar_wrap)
	_move_existing(list_vbox, "StorageSummaryLabel", dt_b3)
	if storage_summary_label:
		storage_summary_label.visible = false
	_move_existing(list_vbox, "StorageList", dt_b3)
	_move_existing(list_vbox, "ClearAllDownloadsButton", dt_b3)

	dt_page.add_child(_make_section_header("Cloud Sync"))
	var dt_c4 := _make_inset_card()
	dt_page.add_child(dt_c4["card"])
	var dt_b4: VBoxContainer = dt_c4["box"]
	_move_existing(list_vbox, "CloudSaveDesc", dt_b4)
	_move_existing(list_vbox, "CloudSaveButton", dt_b4)

	# Clean Cloud Sync card (restore crisp secondary button look)
	var cloud_btn := dt_b4.get_node_or_null("CloudSaveButton") as Button
	if cloud_btn:
		cloud_btn.disabled = false
		cloud_btn.focus_mode = Control.FOCUS_NONE
		cloud_btn.custom_minimum_size = Vector2(0, 40)
		cloud_btn.pressed.connect(func(): _show_status("Cloud Sync is coming in a future update."))

	# Setup disappearing toast + unified import mode choice dialog
	_setup_toast_ui()
	_setup_import_mode_dialog()

	# Hide leftover ungrouped legacy headers/separators and mount the 4 clean pages
	for leftover in list_vbox.get_children():
		leftover.visible = false
	for tab_def in SETTINGS_TABS:
		var tid: String = str(tab_def["id"])
		list_vbox.add_child(_tab_pages[tid])

func _build_tachiyomi_theme_swatch(tid: String, pal: Dictionary) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 96)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = str(pal["label"])
	btn.pressed.connect(func(): Globals.set_app_theme_id(tid))

	var inner := MarginContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("margin_left", 8)
	inner.add_theme_constant_override("margin_top", 8)
	inner.add_theme_constant_override("margin_right", 8)
	inner.add_theme_constant_override("margin_bottom", 8)
	btn.add_child(inner)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	inner.add_child(v)

	# Mini header bar
	var top_bar := Panel.new()
	top_bar.custom_minimum_size = Vector2(0, 8)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_stylebox_override("panel", AppTheme.make_flat(pal["fg"], 4, 0.0, 0.0))
	v.add_child(top_bar)

	# Mini 2-book cover preview with accent badge
	var covers := HBoxContainer.new()
	covers.size_flags_vertical = Control.SIZE_EXPAND_FILL
	covers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	covers.add_theme_constant_override("separation", 5)
	v.add_child(covers)

	var c1 := Panel.new()
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c1.add_theme_stylebox_override("panel", AppTheme.make_flat(pal["surface2"], 5, 0.0, 0.0))
	var badge := Panel.new()
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 3.0
	badge.offset_top = 3.0
	badge.offset_right = 15.0
	badge.offset_bottom = 11.0
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", AppTheme.make_flat(pal["accent"], 3, 0.0, 0.0))
	c1.add_child(badge)
	covers.add_child(c1)

	var c2 := Panel.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c2.add_theme_stylebox_override("panel", AppTheme.make_flat(pal["surface"], 5, 0.0, 0.0))
	covers.add_child(c2)

	# Mini pill dock at bottom
	var mini_dock := Panel.new()
	mini_dock.custom_minimum_size = Vector2(0, 10)
	mini_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_dock.add_theme_stylebox_override("panel", AppTheme.make_flat(pal["accent"], 5, 0.0, 0.0))
	v.add_child(mini_dock)

	return btn

func _setup_toast_ui() -> void:
	if _toast_panel != null:
		return
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.z_index = 40
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast_panel.offset_left = 20.0
	_toast_panel.offset_right = -20.0
	_toast_panel.offset_top = -78.0
	_toast_panel.offset_bottom = -14.0

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_toast_panel.add_child(vbox)

	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_toast_label)

	_toast_bar = ProgressBar.new()
	_toast_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_bar.show_percentage = false
	_toast_bar.custom_minimum_size = Vector2(0, 3)
	_toast_bar.min_value = 0.0
	_toast_bar.max_value = 100.0
	_toast_bar.value = 100.0
	vbox.add_child(_toast_bar)

	add_child(_toast_panel)

func _setup_import_mode_dialog() -> void:
	if _import_mode_dialog != null:
		return
	_import_mode_dialog = AcceptDialog.new()
	_import_mode_dialog.title = "Import Library"
	_import_mode_dialog.dialog_text = "How should this file be imported?"
	_import_mode_dialog.ok_button_text = "Merge"
	_import_mode_dialog.add_button("Replace All", true, "replace")
	_import_mode_dialog.add_cancel_button("Cancel")
	_import_mode_dialog.confirmed.connect(func(): _run_import_with_mode(false))
	_import_mode_dialog.custom_action.connect(func(action: StringName):
		if action == &"replace":
			_import_mode_dialog.hide()
			_run_import_with_mode(true)
	)
	add_child(_import_mode_dialog)

func _on_unified_export_pressed() -> void:
	var with_chaps: bool = _export_include_chapters_toggle.button_pressed if _export_include_chapters_toggle else true
	if with_chaps:
		_on_export_zip_button_pressed()
	else:
		_on_export_json_button_pressed()

func _on_unified_import_pressed() -> void:
	_pending_import_path = ""
	import_dialog.current_dir = LibraryBackupManager.get_default_export_dir()
	import_dialog.popup_centered()

func _run_import_with_mode(replace_mode: bool) -> void:
	if _pending_import_path.is_empty():
		return
	var res: Dictionary = LibraryBackupManager.import_library(Globals.novel_data, _pending_import_path, replace_mode)
	_pending_import_path = ""
	if res.get("ok", false):
		Globals.save_info()
		Globals.apply_display_settings()
		_show_status("Imported %d novel(s), %d chapter(s)." % [
			int(res.get("novels_imported", 0)),
			int(res.get("chapters_imported", 0)),
		])
	else:
		_show_status("Import failed: %s" % str(res.get("error", "Unknown error")), true)

func _select_settings_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for tid in _tab_pages.keys():
		(_tab_pages[tid] as Control).visible = (tid == tab_id)
	_style_tab_buttons()

func _style_tab_buttons() -> void:
	for tid in _tab_buttons.keys():
		var btn := _tab_buttons[tid] as Button
		if btn == null:
			continue
		btn.theme_type_variation = &"TabPillActive" if tid == _active_tab else &"TabPill"

func _apply_theme() -> void:
	var p := AppTheme.get_palette()
	var outer := get_node_or_null("MarginContainer") as PanelContainer
	if outer:
		outer.add_theme_stylebox_override("panel", AppTheme.make_flat(p["bg"], 0, 16.0, 12.0))
	var inner := get_node_or_null("MarginContainer/Main/ScrollContainer/MarginContainer") as PanelContainer
	if inner:
		inner.add_theme_stylebox_override("panel", AppTheme.make_flat(p["bg"], 0, 0.0, 4.0))
	if _segmented_wrap:
		_segmented_wrap.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface"], 22, 4.0, 4.0))
	var title_lbl := get_node_or_null("MarginContainer/Main/title/Label") as Label
	if title_lbl:
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title_lbl.theme_type_variation = &"EditorialHeader"
	if clear_temp_cache_btn:
		clear_temp_cache_btn.theme_type_variation = &"DangerButton"
	if clear_all_downloads_btn:
		clear_all_downloads_btn.theme_type_variation = &"DangerButton"
	var create_bkp := get_node_or_null("MarginContainer/Main/ScrollContainer/MarginContainer/VBoxContainer/TabPage_data")
	if create_bkp:
		var bkp_btn := create_bkp.find_child("CreateBackupButton", true, false) as Button
		if bkp_btn:
			bkp_btn.theme_type_variation = &"PrimaryButton"
		var exp_zip := create_bkp.find_child("ExportZipButton", true, false) as Button
		if exp_zip:
			exp_zip.theme_type_variation = &"PrimaryButton"
		var imp_rep := create_bkp.find_child("ImportReplaceButton", true, false) as Button
		if imp_rep:
			imp_rep.theme_type_variation = &"DangerButton"
	if window_expand:
		var opt := window_expand.get_node_or_null("OptionButton") as OptionButton
		if opt:
			opt.custom_minimum_size = Vector2(116, 38)
	var cur_tid: String = Globals.get_app_theme_id()
	for tid in _theme_cards.keys():
		var card := _theme_cards[tid] as Button
		if card == null:
			continue
		var tpal: Dictionary = AppTheme.THEMES[tid]
		var is_cur: bool = (tid == cur_tid)
		card.add_theme_stylebox_override("normal", AppTheme.make_flat(tpal["bg"], 14, 0.0, 0.0, tpal["accent"], 2 if is_cur else 0))
		card.add_theme_stylebox_override("hover", AppTheme.make_flat(tpal["bg"], 14, 0.0, 0.0, tpal["accent"], 2))
		card.add_theme_stylebox_override("pressed", AppTheme.make_flat(tpal["bg"], 14, 0.0, 0.0, tpal["accent"], 2))
		card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if _toast_panel:
		AppTheme.apply_glassmorphic(_toast_panel, 16.0, 14.0, 10.0)
	_style_tab_buttons()
	if backups_list:
		_refresh_backups_list()
	if storage_list and storage_summary_label:
		_refresh_storage_list()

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
	_pending_import_path = path
	if _import_mode_dialog:
		_import_mode_dialog.popup_centered()
	else:
		_run_import_with_mode(_import_replace_mode)

func _on_create_backup_button_pressed() -> void:
	var include_chaps: bool = include_chapters_toggle.button_pressed
	var res: Dictionary = LibraryBackupManager.create_backup(Globals.novel_data, include_chaps, false)
	if res.get("ok", false):
		_show_status("Backup created (%d novel(s), %d chapter(s))." % [
			int(res.get("novel_count", 0)),
			int(res.get("chapter_count", 0)),
		])
		_refresh_backups_list()
		_refresh_storage_list()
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
	var p := AppTheme.get_palette()
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface2"], 10, 10.0, 8.0))

	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.custom_minimum_size.x = 0
	info.add_theme_constant_override("separation", 2)
	hbox.add_child(info)

	var name_lbl := Label.new()
	name_lbl.text = str(item["filename"]).replace("novelextractor_", "").replace(".zip", "").replace(".json", "")
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", p["fg"])
	info.add_child(name_lbl)

	var meta_lbl := Label.new()
	var kind_tag: String = "Auto" if bool(item["is_auto"]) else "Manual"
	meta_lbl.text = "%s · %s" % [kind_tag, LibraryBackupManager.format_size(int(item["size_bytes"]))]
	meta_lbl.clip_text = true
	meta_lbl.add_theme_font_size_override("font_size", 11)
	meta_lbl.add_theme_color_override("font_color", p["muted"])
	info.add_child(meta_lbl)

	var backup_path: String = str(item["path"])
	var restore_btn := Button.new()
	restore_btn.icon = ICON_RESTORE
	restore_btn.tooltip_text = "Restore backup"
	restore_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	restore_btn.focus_mode = Control.FOCUS_NONE
	restore_btn.custom_minimum_size = Vector2(36, 36)
	AppTheme.style_ghost_icon_button(restore_btn, true)
	restore_btn.pressed.connect(_on_restore_backup_pressed.bind(backup_path, str(item["filename"])))
	hbox.add_child(restore_btn)

	var delete_btn := Button.new()
	delete_btn.icon = ICON_TRASH
	delete_btn.tooltip_text = "Delete backup"
	delete_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	delete_btn.focus_mode = Control.FOCUS_NONE
	delete_btn.custom_minimum_size = Vector2(36, 36)
	AppTheme.style_ghost_icon_button(delete_btn, false)
	delete_btn.add_theme_color_override("icon_normal_color", p["danger"])
	delete_btn.add_theme_color_override("icon_hover_color", p["danger"])
	delete_btn.add_theme_color_override("icon_pressed_color", p["danger"])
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
				_refresh_storage_list()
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
		status_label.visible = false
	if msg.is_empty() or _toast_panel == null or _toast_label == null or _toast_bar == null:
		return
	var p := AppTheme.get_palette()
	var bar_col: Color = p["danger"] if is_error else p["accent"]
	_toast_label.text = msg
	_toast_label.add_theme_color_override("font_color", p["danger"] if is_error else p["fg"])
	_toast_bar.add_theme_stylebox_override("background", AppTheme.make_flat(p["surface2"], 2, 0.0, 0.0))
	_toast_bar.add_theme_stylebox_override("fill", AppTheme.make_flat(bar_col, 2, 0.0, 0.0))
	_toast_bar.value = 100.0

	if _toast_tween:
		_toast_tween.kill()
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.16)
	_toast_tween.tween_property(_toast_bar, "value", 0.0, 3.2)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.22)
	_toast_tween.tween_callback(func(): _toast_panel.visible = false)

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
	if default_voice_option:
		default_voice_option.fit_to_longest_item = false
		default_voice_option.clip_text = true
		default_voice_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
	_render_samsung_storage_bar(dl_bytes, temp_bytes, bk_bytes)

	var novels: Array = summary.get("novels", [])
	if clear_all_downloads_btn:
		clear_all_downloads_btn.disabled = novels.is_empty()

	if novels.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No downloaded chapters stored."
		empty_lbl.add_theme_color_override("font_color", AppTheme.color("muted"))
		empty_lbl.add_theme_font_size_override("font_size", 12)
		storage_list.add_child(empty_lbl)
		return

	for item in novels:
		storage_list.add_child(_build_storage_row(item))

func _render_samsung_storage_bar(dl_bytes: int, temp_bytes: int, bk_bytes: int) -> void:
	if _storage_bar_wrap == null:
		return
	for c in _storage_bar_wrap.get_children():
		_storage_bar_wrap.remove_child(c)
		c.queue_free()

	var p := AppTheme.get_palette()
	var total_bytes: int = dl_bytes + temp_bytes + bk_bytes

	# Top total readout
	var top_row := HBoxContainer.new()
	var total_lbl := Label.new()
	total_lbl.text = LibraryBackupManager.format_size(total_bytes)
	AppTheme.style_editorial_header(total_lbl, 22)
	top_row.add_child(total_lbl)
	var sub_lbl := Label.new()
	sub_lbl.text = "  used"
	sub_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", p["muted"])
	top_row.add_child(sub_lbl)
	_storage_bar_wrap.add_child(top_row)

	# Rounded segmented bar (Samsung Device Care style)
	var bar_clip := PanelContainer.new()
	bar_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	bar_clip.custom_minimum_size = Vector2(0, 12)
	bar_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_clip.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface2"], 6, 0.0, 0.0))
	_storage_bar_wrap.add_child(bar_clip)

	var seg_hbox := HBoxContainer.new()
	seg_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seg_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	seg_hbox.add_theme_constant_override("separation", 2)
	bar_clip.add_child(seg_hbox)

	var col_dl: Color = p["accent"]
	var col_temp := Color("#7B9ACC")
	var col_bk: Color = p["success"]

	if total_bytes > 0:
		for seg in [
			{"bytes": dl_bytes, "col": col_dl},
			{"bytes": temp_bytes, "col": col_temp},
			{"bytes": bk_bytes, "col": col_bk},
		]:
			var b: int = int(seg["bytes"])
			if b <= 0:
				continue
			var r := ColorRect.new()
			r.color = seg["col"]
			r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.size_flags_vertical = Control.SIZE_EXPAND_FILL
			r.size_flags_stretch_ratio = maxf(0.04, float(b) / float(total_bytes))
			seg_hbox.add_child(r)

	# Clean 3-column legend
	var leg_row := HBoxContainer.new()
	leg_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg_row.add_theme_constant_override("separation", 8)
	_storage_bar_wrap.add_child(leg_row)

	for item in [
		{"name": "Chapters", "bytes": dl_bytes, "col": col_dl},
		{"name": "Temp", "bytes": temp_bytes, "col": col_temp},
		{"name": "Backups", "bytes": bk_bytes, "col": col_bk},
	]:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 1)
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 5)
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", AppTheme.make_flat(item["col"], 4, 0.0, 0.0))
		hdr.add_child(dot)
		var nl := Label.new()
		nl.text = str(item["name"])
		nl.add_theme_font_size_override("font_size", 11)
		nl.add_theme_color_override("font_color", p["muted"])
		hdr.add_child(nl)
		cell.add_child(hdr)

		var sz := Label.new()
		sz.text = LibraryBackupManager.format_size(int(item["bytes"]))
		sz.add_theme_font_size_override("font_size", 12)
		sz.add_theme_color_override("font_color", p["fg"])
		cell.add_child(sz)
		leg_row.add_child(cell)

func _build_storage_row(item: Dictionary) -> Control:
	var p := AppTheme.get_palette()
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface2"], 10, 10.0, 8.0))

	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.custom_minimum_size.x = 0
	info.add_theme_constant_override("separation", 2)
	hbox.add_child(info)

	var name_lbl := Label.new()
	name_lbl.text = str(item["name"])
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", p["fg"])
	info.add_child(name_lbl)

	var meta_lbl := Label.new()
	meta_lbl.text = "%d ch · %s" % [
		int(item["chapter_count"]),
		LibraryBackupManager.format_size(int(item["size_bytes"])),
	]
	meta_lbl.clip_text = true
	meta_lbl.add_theme_font_size_override("font_size", 11)
	meta_lbl.add_theme_color_override("font_color", p["muted"])
	info.add_child(meta_lbl)

	var clear_btn := Button.new()
	clear_btn.icon = ICON_TRASH
	clear_btn.tooltip_text = "Delete downloads"
	clear_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clear_btn.focus_mode = Control.FOCUS_NONE
	clear_btn.custom_minimum_size = Vector2(36, 36)
	AppTheme.style_ghost_icon_button(clear_btn, false)
	clear_btn.add_theme_color_override("icon_normal_color", p["danger"])
	clear_btn.add_theme_color_override("icon_hover_color", p["danger"])
	clear_btn.add_theme_color_override("icon_pressed_color", p["danger"])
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
