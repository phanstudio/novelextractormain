extends Node
signal display_settings_changed
signal theme_changed

const save_path: String = "user://save.tres"
const WINDOW_EXPAND_LABELS: Array[String] = ["Auto", "Compact", "Default", "Large", "Extra Large"]
const WINDOW_EXPAND_DESKTOP: Array[float] = [0.0, 1.0, 1.25, 1.5, 1.75]
const WINDOW_EXPAND_MOBILE: Array[float] = [0.0, 2.1, 2.45, 2.75, 3.0]
const NOW_READING_PILL_SCENE = preload("res://scene/custom_components/now_reading_pill.tscn")

var novel_data: NovelSave
var selected_novel: String
var selected_chapter: int
var max_chapters: int
var voice_id
var tts_model: BaseTTSModel = null
var download_manager: DownloadManager = null
var temp_novel_meta: Dictionary = {} # novel_key -> NovelData (for unsaved Browse novels)
var _now_reading_pill: CanvasLayer = null
#var loaded: String

func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	var voices = DisplayServer.tts_get_voices_for_language("en")
	if voices.size() > 0:
		voice_id = voices[0]
	apply_display_settings()
	apply_app_theme()
	var auto_res: Dictionary = LibraryBackupManager.check_and_run_auto_backup(novel_data)
	if auto_res.get("ran", false) and auto_res.get("ok", false):
		save_info()
	if download_manager == null:
		download_manager = DownloadManager.new()
		add_child(download_manager)
	if _now_reading_pill == null:
		_now_reading_pill = NOW_READING_PILL_SCENE.instantiate()
		add_child(_now_reading_pill)

func get_novel_data_any(novel_key: String) -> NovelData:
	if novel_data and novel_data.novels.has(novel_key):
		return novel_data.novels[novel_key]
	if temp_novel_meta.has(novel_key):
		return temp_novel_meta[novel_key]
	return null

func get_tts_model() -> BaseTTSModel:
	if tts_model == null:
		if OS.has_feature("android"):
			tts_model = AndriodTTSModel.new()
		else:
			tts_model = DefualtTTSModel.new()
		add_child(tts_model)
	return tts_model

func open_active_reading_session() -> void:
	if tts_model == null or tts_model.active_novel_key.is_empty():
		return
	if not novel_data.novels.has(tts_model.active_novel_key):
		return
	selected_novel = tts_model.active_novel_key
	selected_chapter = tts_model.selected_chapter
	get_tree().change_scene_to_file("res://scene/read.tscn")

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		if download_manager:
			download_manager.reconcile_background_downloads()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var scene := get_tree().current_scene
		if scene and scene.has_method("handle_back_request"):
			scene.handle_back_request()
		elif scene is Page and not scene.prev_page.is_empty():
			scene.on_prev_pressed()

func _enter_tree() -> void:
	novel_data = load_novel_save(save_path)
	#novel_data = NovelSave.new()

func get_recommended_scale_factor() -> float:
	if OS.has_feature("android") or OS.has_feature("ios"):
		var dpi: int = DisplayServer.screen_get_dpi()
		if dpi > 0:
			return clampf(float(dpi) / 170.0, 2.2, 2.8)
		return 2.45
	return 1.25

func apply_display_settings() -> void:
	if novel_data == null:
		return
	var expand_index: int = clampi(int(novel_data.settings.get("window_expand", 0)), 0, WINDOW_EXPAND_LABELS.size() - 1)
	var is_mobile: bool = OS.has_feature("android") or OS.has_feature("ios")
	var table: Array[float] = WINDOW_EXPAND_MOBILE if is_mobile else WINDOW_EXPAND_DESKTOP
	var factor: float = get_recommended_scale_factor() if expand_index == 0 else table[expand_index]
	if get_window():
		get_window().content_scale_factor = factor
	set_immersive_mode(is_immersive_mode(), false)

func is_read_aloud_enabled() -> bool:
	if novel_data == null:
		return true
	return bool(novel_data.settings.get("read_aloud_enabled", true))

func set_read_aloud_enabled(enabled: bool, persist: bool = true) -> void:
	if novel_data != null:
		novel_data.settings["read_aloud_enabled"] = enabled
		if persist:
			save_info()
	if not enabled and tts_model:
		tts_model.stop()
	theme_changed.emit()

func is_immersive_mode() -> bool:
	if novel_data == null:
		return false
	return bool(novel_data.settings.get("immersive_mode", false))

func set_immersive_mode(enabled: bool, persist: bool = true) -> void:
	if novel_data != null and persist:
		novel_data.settings["immersive_mode"] = enabled
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)
	display_settings_changed.emit()

func get_app_theme_id() -> String:
	if novel_data == null:
		return "dusk"
	var tid: String = str(novel_data.settings.get("app_theme", "dusk"))
	return tid if AppTheme.THEMES.has(tid) else "dusk"

func set_app_theme_id(theme_id: String, persist: bool = true) -> void:
	if not AppTheme.THEMES.has(theme_id):
		return
	if novel_data != null and persist:
		novel_data.settings["app_theme"] = theme_id
		save_info()
	apply_app_theme()
	theme_changed.emit()

func apply_app_theme() -> void:
	var tid: String = get_app_theme_id()
	var t: Theme = AppTheme.build_godot_theme(tid)
	if get_tree() and get_tree().root:
		get_tree().root.theme = t
	RenderingServer.set_default_clear_color(AppTheme.color("bg", tid))

func get_story_font_id() -> String:
	if novel_data == null:
		return "lora"
	var fid: String = str(novel_data.settings.get("story_font", "lora"))
	return fid if AppTheme.STORY_FONTS.has(fid) else "lora"

func set_story_font_id(font_id: String, persist: bool = true) -> void:
	if not AppTheme.STORY_FONTS.has(font_id):
		return
	if novel_data != null and persist:
		novel_data.settings["story_font"] = font_id
		save_info()
	theme_changed.emit()

func get_show_cover_percentage() -> bool:
	if novel_data == null:
		return false
	return bool(novel_data.settings.get("show_cover_percentage", false))

func set_show_cover_percentage(enabled: bool, persist: bool = true) -> void:
	if novel_data != null and persist:
		novel_data.settings["show_cover_percentage"] = enabled
		save_info()
	theme_changed.emit()

func get_library_view_mode() -> String:
	if novel_data == null:
		return "compact"
	var mode: String = str(novel_data.settings.get("library_view_mode", "compact"))
	return mode if mode in ["compact", "grid", "list"] else "compact"

func set_library_view_mode(mode: String, persist: bool = true) -> void:
	if not (mode in ["compact", "grid", "list"]):
		return
	if novel_data != null and persist:
		novel_data.settings["library_view_mode"] = mode
		save_info()

func get_library_layout_mode() -> String:
	if novel_data == null:
		return "auto"
	var mode: String = str(novel_data.settings.get("library_layout_mode", "auto"))
	return mode if mode in ["auto", "2col", "3col", "centered"] else "auto"

func set_library_layout_mode(mode: String, persist: bool = true) -> void:
	if not (mode in ["auto", "2col", "3col", "centered"]):
		return
	if novel_data != null and persist:
		novel_data.settings["library_layout_mode"] = mode
		save_info()
	theme_changed.emit()

func save_info() -> void:
	save_novel_save(novel_data, save_path)

func _derived_save_path(path: String, suffix: String) -> String:
	var ext: String = path.get_extension()
	var base: String = path.get_basename()
	return "%s_%s.%s" % [base, suffix, ext] if not ext.is_empty() else "%s_%s" % [path, suffix]

func save_novel_save(save: NovelSave, path := "user://novelsave.tres"):
	var tmp_path: String = _derived_save_path(path, "tmp")
	var bak_path: String = _derived_save_path(path, "bak")
	var err = ResourceSaver.save(save, tmp_path)
	if err != OK:
		push_error("Failed to save novel data: %s" % err)
		return
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_bak := ProjectSettings.globalize_path(bak_path)
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(abs_path, abs_bak)
	var rename_err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if rename_err != OK:
		DirAccess.copy_absolute(abs_tmp, abs_path)
		DirAccess.remove_absolute(abs_tmp)

func load_novel_save(path := "user://novelsave.tres") -> NovelSave:
	var loaded: NovelSave = null
	if ResourceLoader.exists(path, "NovelSave"):
		loaded = ResourceLoader.load(path, "NovelSave", ResourceLoader.CACHE_MODE_IGNORE) as NovelSave
	if loaded == null:
		var bak_path: String = _derived_save_path(path, "bak")
		if ResourceLoader.exists(bak_path, "NovelSave"):
			push_warning("Primary save missing or corrupted; recovering from backup: %s" % bak_path)
			loaded = ResourceLoader.load(bak_path, "NovelSave", ResourceLoader.CACHE_MODE_IGNORE) as NovelSave
	if loaded == null:
		loaded = NovelSave.new()
	return loaded

func _exit_tree() -> void:
	save_info()
