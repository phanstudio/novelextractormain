extends Resource
class_name NovelSave

const MAX_HISTORY_ENTRIES: int = 200
const TEMP_NOVELS_DIR: String = "user://temp_novels"

@export var novels: Dictionary[String, NovelData] = {} # novel path to the website -> NovelData
@export var settings: Dictionary[String, Variant] = {}
@export var history: Array[Dictionary] = []
@export var temp_chapters: Dictionary = {} # "novel_key:chapter" -> { novel_key, chapter, path, size_bytes, last_access }

var _image_cache: Dictionary = {} # image_path -> ImageTexture

func record_history(novel_key: String, novel_name: String, chapter: int, timestamp: int = -1) -> void:
	if novel_key.is_empty():
		return
	var ts: int = timestamp if timestamp >= 0 else int(Time.get_unix_time_from_system())
	for i in range(history.size() - 1, -1, -1):
		if str(history[i].get("novel_key", "")) == novel_key:
			history.remove_at(i)
	history.insert(0, {
		"novel_key": novel_key,
		"novel_name": novel_name if not novel_name.is_empty() else novel_key,
		"chapter": chapter,
		"timestamp": ts,
	})
	if history.size() > MAX_HISTORY_ENTRIES:
		history.resize(MAX_HISTORY_ENTRIES)

func remove_history_entry(novel_key: String) -> void:
	for i in range(history.size() - 1, -1, -1):
		if str(history[i].get("novel_key", "")) == novel_key:
			history.remove_at(i)

func clear_history() -> void:
	history.clear()

# if this breakes 
func save_chapter_text(novel_data: NovelData, chapter: int, content: String, filename: String) -> void:
	var folder_path = "user://novels/%s" % filename
	var dir = DirAccess.open("user://")
	if not dir.dir_exists(folder_path):
		dir.make_dir_recursive(folder_path)

	var file_path = "%s/chapter_%d.txt" % [folder_path, chapter]
	var file = FileAccess.open(file_path, FileAccess.WRITE)
	if file:
		file.store_string(content)
		file.close()
		novel_data.chapters[chapter] = file_path
	else:
		push_error("Failed to write chapter %d of %s" % [chapter, novel_data.name])

func load_chapter_text(novel_data: NovelData, chapter: int) -> String:
	if not novel_data.chapters.has(chapter):
		return ""

	var file_path = novel_data.chapters[chapter]
	if not FileAccess.file_exists(file_path):
		push_error("Chapter file missing: %s" % file_path)
		return ""

	var file = FileAccess.open(file_path, FileAccess.READ)
	if file:
		var content = file.get_as_text()
		file.close()
		return content
	return ""

func save_image(novel_data: NovelData, content: Image, filename: String) -> void:
	var folder_path = "user://novels/%s" % filename
	var dir = DirAccess.open("user://")
	if not dir.dir_exists(folder_path):
		dir.make_dir_recursive(folder_path)

	var file_path = "%s/cover.jpg" % [folder_path]
	var error = content.save_jpg(file_path)
	if error != OK:
		printerr("Failed! to save image")
		return
	novel_data.image_path = file_path
	_image_cache[file_path] = ImageTexture.create_from_image(content)

func load_image(novel_data: NovelData) -> ImageTexture:
	if novel_data == null or novel_data.image_path.is_empty():
		return null
	if _image_cache.has(novel_data.image_path):
		return _image_cache[novel_data.image_path]
	var img: Image = Image.load_from_file(novel_data.image_path)
	if !img:
		return null
	var tex := ImageTexture.create_from_image(img)
	_image_cache[novel_data.image_path] = tex
	return tex

func delete_info(filename:String):
	var folder_path = "user://novels/%s" % filename
	_image_cache.erase("%s/cover.jpg" % folder_path)
	delete_directory(folder_path)

func delete_directory(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir:
		var files := dir.get_files()
		for file in files:
			var file_path := path.path_join(file)
			DirAccess.remove_absolute(file_path)
		
		var subdirs := dir.get_directories()
		for subdir in subdirs:
			delete_directory(path.path_join(subdir))  # Recursively delete subdirectories
		
		DirAccess.remove_absolute(path)  # Finally remove the empty directory
		print("Deleted:", path)
	else:
		print("Directory not found:", path)

func _temp_key(novel_key: String, chapter: int) -> String:
	return "%s:%d" % [novel_key, chapter]

func save_temp_chapter_text(novel_key: String, chapter: int, content: String, max_pool_mb: int = 50) -> String:
	var folder_path: String = "%s/%s" % [TEMP_NOVELS_DIR, novel_key]
	var dir := DirAccess.open("user://")
	if dir and not dir.dir_exists(folder_path):
		dir.make_dir_recursive(folder_path)
	var file_path: String = "%s/chapter_%d.txt" % [folder_path, chapter]
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("Failed to write temp chapter %d of %s" % [chapter, novel_key])
		return ""
	file.store_string(content)
	file.close()
	var size_bytes: int = content.to_utf8_buffer().size()
	temp_chapters[_temp_key(novel_key, chapter)] = {
		"novel_key": novel_key,
		"chapter": chapter,
		"path": file_path,
		"size_bytes": size_bytes,
		"last_access": int(Time.get_unix_time_from_system()),
	}
	enforce_temp_pool_limit(max_pool_mb)
	return file_path

func has_any_chapter(novel_key: String, chapter: int) -> bool:
	return not get_any_chapter_path(novel_key, chapter).is_empty()

func get_any_chapter_path(novel_key: String, chapter: int) -> String:
	if novels.has(novel_key):
		var nd: NovelData = novels[novel_key]
		if nd and nd.chapters.has(chapter):
			var perm_path: String = str(nd.chapters[chapter])
			if not perm_path.is_empty() and FileAccess.file_exists(perm_path):
				return perm_path
	var tk: String = _temp_key(novel_key, chapter)
	if temp_chapters.has(tk):
		var entry: Dictionary = temp_chapters[tk]
		var tp: String = str(entry.get("path", ""))
		if not tp.is_empty() and FileAccess.file_exists(tp):
			entry["last_access"] = int(Time.get_unix_time_from_system())
			return tp
		temp_chapters.erase(tk)
	return ""

func register_external_chapter(novel_key: String, chapter: int, file_path: String, is_temp: bool, max_pool_mb: int = 50) -> bool:
	if novel_key.is_empty() or chapter <= 0 or file_path.is_empty() or not FileAccess.file_exists(file_path):
		return false
	if (not is_temp) and novels.has(novel_key):
		var nd: NovelData = novels[novel_key]
		if nd and nd.chapters.get(chapter, "") != file_path:
			nd.chapters[chapter] = file_path
			return true
		return false
	var tk: String = _temp_key(novel_key, chapter)
	var f := FileAccess.open(file_path, FileAccess.READ)
	var sz: int = int(f.get_length()) if f else 0
	if f:
		f.close()
	var is_new: bool = not temp_chapters.has(tk)
	temp_chapters[tk] = {
		"novel_key": novel_key,
		"chapter": chapter,
		"path": file_path,
		"size_bytes": sz,
		"last_access": int(Time.get_unix_time_from_system()),
	}
	enforce_temp_pool_limit(max_pool_mb)
	return is_new

func reconcile_external_downloads(max_pool_mb: int = 50) -> int:
	var added: int = 0
	# 1. Scan permanent novel folders
	for novel_key in novels.keys():
		var nd: NovelData = novels[novel_key]
		if nd == null:
			continue
		var dir_path: String = "user://novels/%s" % novel_key
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for fname in dir.get_files():
			if fname.begins_with("chapter_") and fname.ends_with(".txt"):
				var num_str: String = fname.replace("chapter_", "").replace(".txt", "")
				if num_str.is_valid_int():
					var ch_num: int = num_str.to_int()
					var full_path: String = "%s/%s" % [dir_path, fname]
					if not nd.chapters.has(ch_num):
						nd.chapters[ch_num] = full_path
						added += 1
	# 2. Scan temp novel folders
	var temp_root := DirAccess.open(TEMP_NOVELS_DIR)
	if temp_root:
		for novel_key in temp_root.get_directories():
			var dir_path: String = "%s/%s" % [TEMP_NOVELS_DIR, novel_key]
			var dir := DirAccess.open(dir_path)
			if dir == null:
				continue
			for fname in dir.get_files():
				if fname.begins_with("chapter_") and fname.ends_with(".txt"):
					var num_str: String = fname.replace("chapter_", "").replace(".txt", "")
					if num_str.is_valid_int():
						var ch_num: int = num_str.to_int()
						var full_path: String = "%s/%s" % [dir_path, fname]
						if not temp_chapters.has(_temp_key(novel_key, ch_num)):
							if register_external_chapter(novel_key, ch_num, full_path, true, max_pool_mb):
								added += 1
	return added

func load_any_chapter_text(novel_key: String, chapter: int) -> String:
	var file_path: String = get_any_chapter_path(novel_key, chapter)
	if file_path.is_empty():
		return ""
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file:
		var content: String = file.get_as_text()
		file.close()
		return content
	return ""

func get_temp_pool_bytes() -> int:
	var total: int = 0
	var stale_keys: Array[String] = []
	for k in temp_chapters.keys():
		var entry = temp_chapters[k]
		if typeof(entry) != TYPE_DICTIONARY:
			stale_keys.append(str(k))
			continue
		var tp: String = str(entry.get("path", ""))
		if tp.is_empty() or not FileAccess.file_exists(tp):
			stale_keys.append(str(k))
			continue
		total += int(entry.get("size_bytes", 0))
	for sk in stale_keys:
		temp_chapters.erase(sk)
	return total

func enforce_temp_pool_limit(max_pool_mb: int) -> int:
	var max_bytes: int = max(1, max_pool_mb) * 1024 * 1024
	return enforce_temp_pool_limit_bytes(max_bytes)

func enforce_temp_pool_limit_bytes(max_bytes: int) -> int:
	var total: int = get_temp_pool_bytes()
	if total <= max_bytes:
		return 0
	var entries: Array[Dictionary] = []
	for k in temp_chapters.keys():
		var e: Dictionary = temp_chapters[k]
		entries.append({ "key": str(k), "last_access": int(e.get("last_access", 0)), "path": str(e.get("path", "")), "size_bytes": int(e.get("size_bytes", 0)) })
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["last_access"]) < int(b["last_access"])
	)
	var evicted: int = 0
	for item in entries:
		if total <= max_bytes:
			break
		var tp: String = str(item["path"])
		if not tp.is_empty() and FileAccess.file_exists(tp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tp))
		temp_chapters.erase(item["key"])
		total -= int(item["size_bytes"])
		evicted += 1
	return evicted

func clear_temp_pool() -> int:
	var count: int = temp_chapters.size()
	temp_chapters.clear()
	delete_directory(TEMP_NOVELS_DIR)
	return count
