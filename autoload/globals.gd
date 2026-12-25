extends Node
signal display_settings_changed

const save_path: String = "user://save.tres"
const WINDOW_EXPAND_SCALES: Array[float] = [1.0, 1.2, 1.5, 1.8, 2.0]

var novel_data: NovelSave
var selected_novel: String
var selected_chapter: int
var max_chapters: int
var voice_id
#var loaded: String

func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	var voices = DisplayServer.tts_get_voices_for_language("en")
	if voices.size() > 0:
		voice_id = voices[0]
	apply_display_settings()
	var auto_res: Dictionary = LibraryBackupManager.check_and_run_auto_backup(novel_data)
	if auto_res.get("ran", false) and auto_res.get("ok", false):
		save_info()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var scene := get_tree().current_scene
		if scene and scene.has_method("handle_back_request"):
			scene.handle_back_request()
		elif scene is Page and not scene.prev_page.is_empty():
			scene.on_prev_pressed()

func _enter_tree() -> void:
	novel_data = load_novel_save(save_path)
	#novel_data = NovelSave.new()

func apply_display_settings() -> void:
	if novel_data == null:
		return
	var expand_index: int = int(novel_data.settings.get("window_expand", 2))
	if expand_index >= 0 and expand_index < WINDOW_EXPAND_SCALES.size():
		if get_window():
			get_window().content_scale_factor = WINDOW_EXPAND_SCALES[expand_index]
	set_immersive_mode(is_immersive_mode(), false)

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
