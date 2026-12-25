extends RefCounted
class_name LibraryBackupManager

const FORMAT_ID: String = "novelextractor_library"
const SCHEMA_VERSION: int = 1
const BACKUP_DIR: String = "user://backups"
const EXPORT_FALLBACK_DIR: String = "user://exports"
const MAX_AUTO_BACKUPS: int = 5

const AUTO_BACKUP_INTERVALS: Dictionary = {
	"off": 0,
	"daily": 86400,
	"weekly": 604800,
}

static func get_default_export_dir() -> String:
	var docs_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not docs_dir.is_empty() and DirAccess.dir_exists_absolute(docs_dir):
		return docs_dir
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EXPORT_FALLBACK_DIR))
	return ProjectSettings.globalize_path(EXPORT_FALLBACK_DIR)

static func build_timestamp_slug() -> String:
	var dt := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d_%02d-%02d-%02d" % [
		dt["year"], dt["month"], dt["day"],
		dt["hour"], dt["minute"], dt["second"]
	]

static func serialize_save(save: NovelSave) -> Dictionary:
	var novels_dict: Dictionary = {}
	for novel_key in save.novels.keys():
		var nd: NovelData = save.novels[novel_key]
		if nd == null:
			continue
		var downloaded_chaps: Array[int] = []
		for chap_num in nd.chapters.keys():
			downloaded_chaps.append(int(chap_num))
		downloaded_chaps.sort()
		var genres_copy: Array[String] = []
		for g in nd.genres:
			genres_copy.append(str(g))
		var read_chaps: Array[int] = []
		for rc in nd.read_list:
			read_chaps.append(int(rc))
		read_chaps.sort()
		novels_dict[str(novel_key)] = {
			"name": nd.name,
			"max_chapter_num": nd.max_chapter_num,
			"current_chapter": nd.current_chapter,
			"desc": nd.desc,
			"author": nd.author,
			"genres": genres_copy,
			"status": nd.status,
			"last_update_time": nd.last_update_time,
			"last_update_amount": nd.last_update_amount,
			"downloaded_chapters": downloaded_chaps,
			"read_list": read_chaps,
			"has_cover": (not nd.image_path.is_empty()) and FileAccess.file_exists(nd.image_path),
		}

	var history_copy: Array = []
	for entry in save.history:
		history_copy.append({
			"novel_key": str(entry.get("novel_key", "")),
			"novel_name": str(entry.get("novel_name", "")),
			"chapter": int(entry.get("chapter", 0)),
			"timestamp": int(entry.get("timestamp", 0)),
		})

	var settings_copy: Dictionary = {}
	for k in save.settings.keys():
		var val = save.settings[k]
		if typeof(val) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]:
			settings_copy[str(k)] = val

	return {
		"format": FORMAT_ID,
		"version": SCHEMA_VERSION,
		"exported_at": int(Time.get_unix_time_from_system()),
		"novels": novels_dict,
		"history": history_copy,
		"settings": settings_copy,
	}

static func export_library_json(save: NovelSave, dest_path: String) -> Dictionary:
	if save == null:
		return { "ok": false, "error": "No library data available." }
	var parent_dir: String = dest_path.get_base_dir()
	if not parent_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(parent_dir)

	var payload: Dictionary = serialize_save(save)
	var json_text: String = JSON.stringify(payload, "\t")
	var file := FileAccess.open(dest_path, FileAccess.WRITE)
	if file == null:
		return { "ok": false, "error": "Failed to open file for writing: %s" % dest_path }
	file.store_string(json_text)
	file.close()
	return {
		"ok": true,
		"error": "",
		"path": dest_path,
		"novel_count": payload["novels"].size(),
		"chapter_count": 0,
	}

static func export_library_zip(save: NovelSave, dest_path: String, include_chapters: bool = true) -> Dictionary:
	if save == null:
		return { "ok": false, "error": "No library data available." }
	var parent_dir: String = dest_path.get_base_dir()
	if not parent_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(parent_dir)

	var packer := ZIPPacker.new()
	var err: Error = packer.open(dest_path)
	if err != OK:
		return { "ok": false, "error": "Failed to create zip archive (error %d)." % err }

	var payload: Dictionary = serialize_save(save)
	var json_bytes: PackedByteArray = JSON.stringify(payload, "\t").to_utf8_buffer()
	packer.start_file("library.json")
	packer.write_file(json_bytes)
	packer.close_file()

	var chapter_count: int = 0
	for novel_key in save.novels.keys():
		var nd: NovelData = save.novels[novel_key]
		if nd == null:
			continue
		var key_str: String = str(novel_key)
		if not nd.image_path.is_empty() and FileAccess.file_exists(nd.image_path):
			var cover_bytes: PackedByteArray = FileAccess.get_file_as_bytes(nd.image_path)
			if cover_bytes.size() > 0:
				packer.start_file("novels/%s/cover.jpg" % key_str)
				packer.write_file(cover_bytes)
				packer.close_file()

		if include_chapters:
			for chap_num in nd.chapters.keys():
				var chap_path: String = str(nd.chapters[chap_num])
				if not chap_path.is_empty() and FileAccess.file_exists(chap_path):
					var chap_bytes: PackedByteArray = FileAccess.get_file_as_bytes(chap_path)
					packer.start_file("novels/%s/chapter_%d.txt" % [key_str, int(chap_num)])
					packer.write_file(chap_bytes)
					packer.close_file()
					chapter_count += 1

	packer.close()
	return {
		"ok": true,
		"error": "",
		"path": dest_path,
		"novel_count": payload["novels"].size(),
		"chapter_count": chapter_count,
	}

static func _is_zip_file(src_path: String) -> bool:
	if src_path.to_lower().ends_with(".zip"):
		return true
	var f := FileAccess.open(src_path, FileAccess.READ)
	if f == null or f.get_length() < 2:
		return false
	var header: PackedByteArray = f.get_buffer(2)
	f.close()
	return header.size() == 2 and header[0] == 0x50 and header[1] == 0x4B

static func import_library(save: NovelSave, src_path: String, replace_existing: bool = false) -> Dictionary:
	if save == null:
		return { "ok": false, "error": "No target library save available." }
	if not FileAccess.file_exists(src_path):
		return { "ok": false, "error": "File not found: %s" % src_path }

	var is_zip: bool = _is_zip_file(src_path)
	var zip_reader: ZIPReader = null
	var json_text: String = ""

	if is_zip:
		zip_reader = ZIPReader.new()
		var err: Error = zip_reader.open(src_path)
		if err != OK:
			return { "ok": false, "error": "Failed to open zip archive (error %d)." % err }
		if not zip_reader.file_exists("library.json"):
			zip_reader.close()
			return { "ok": false, "error": "Invalid archive: missing library.json." }
		json_text = zip_reader.read_file("library.json").get_string_from_utf8()
	else:
		var f := FileAccess.open(src_path, FileAccess.READ)
		if f == null:
			return { "ok": false, "error": "Failed to read file: %s" % src_path }
		json_text = f.get_as_text()
		f.close()

	var parsed = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		if zip_reader:
			zip_reader.close()
		return { "ok": false, "error": "Invalid JSON format." }

	var data: Dictionary = parsed
	if str(data.get("format", "")) != FORMAT_ID or typeof(data.get("novels", null)) != TYPE_DICTIONARY:
		if zip_reader:
			zip_reader.close()
		return { "ok": false, "error": "Unrecognized library export format." }

	if replace_existing:
		for existing_key in save.novels.keys():
			save.delete_info(str(existing_key))
		save.novels.clear()
		save.history.clear()

	var novels_imported: int = 0
	var chapters_imported: int = 0
	var novels_dict: Dictionary = data["novels"]
	var user_dir := DirAccess.open("user://")

	for novel_key in novels_dict.keys():
		var raw = novels_dict[novel_key]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var key_str: String = str(novel_key)
		var nd: NovelData
		if save.novels.has(key_str) and not replace_existing:
			nd = save.novels[key_str]
			nd.name = str(raw.get("name", nd.name))
			nd.max_chapter_num = max(nd.max_chapter_num, int(raw.get("max_chapter_num", nd.max_chapter_num)))
			nd.current_chapter = max(nd.current_chapter, int(raw.get("current_chapter", nd.current_chapter)))
			if nd.desc.is_empty():
				nd.desc = str(raw.get("desc", ""))
			if nd.author.is_empty():
				nd.author = str(raw.get("author", ""))
			if nd.status.is_empty():
				nd.status = str(raw.get("status", ""))
		else:
			nd = NovelData.new()
			nd.name = str(raw.get("name", key_str))
			nd.max_chapter_num = int(raw.get("max_chapter_num", 0))
			nd.current_chapter = int(raw.get("current_chapter", 0))
			nd.desc = str(raw.get("desc", ""))
			nd.author = str(raw.get("author", ""))
			nd.status = str(raw.get("status", ""))
			nd.last_update_time = float(raw.get("last_update_time", 0.0))
			nd.last_update_amount = int(raw.get("last_update_amount", 0))
			var genres_arr: Array[String] = []
			for g in raw.get("genres", []):
				genres_arr.append(str(g))
			nd.genres = genres_arr
			save.novels[key_str] = nd

		for rc in raw.get("read_list", []):
			nd.mark_chapter_read(int(rc))

		var folder_path: String = "user://novels/%s" % key_str
		if zip_reader:
			var cover_zip_path: String = "novels/%s/cover.jpg" % key_str
			if zip_reader.file_exists(cover_zip_path):
				if user_dir and not user_dir.dir_exists(folder_path):
					user_dir.make_dir_recursive(folder_path)
				var cover_dest: String = "%s/cover.jpg" % folder_path
				var cf := FileAccess.open(cover_dest, FileAccess.WRITE)
				if cf:
					cf.store_buffer(zip_reader.read_file(cover_zip_path))
					cf.close()
					nd.image_path = cover_dest

			for chap_val in raw.get("downloaded_chapters", []):
				var chap_num: int = int(chap_val)
				var chap_zip_path: String = "novels/%s/chapter_%d.txt" % [key_str, chap_num]
				if zip_reader.file_exists(chap_zip_path):
					if user_dir and not user_dir.dir_exists(folder_path):
						user_dir.make_dir_recursive(folder_path)
					var chap_dest: String = "%s/chapter_%d.txt" % [folder_path, chap_num]
					var chf := FileAccess.open(chap_dest, FileAccess.WRITE)
					if chf:
						chf.store_buffer(zip_reader.read_file(chap_zip_path))
						chf.close()
						nd.chapters[chap_num] = chap_dest
						chapters_imported += 1

		novels_imported += 1

	if zip_reader:
		zip_reader.close()

	# Merge or restore history
	var history_imported: int = 0
	var imported_history = data.get("history", [])
	if typeof(imported_history) == TYPE_ARRAY:
		if replace_existing:
			for entry in imported_history:
				if typeof(entry) == TYPE_DICTIONARY:
					save.history.append({
						"novel_key": str(entry.get("novel_key", "")),
						"novel_name": str(entry.get("novel_name", "")),
						"chapter": int(entry.get("chapter", 0)),
						"timestamp": int(entry.get("timestamp", 0)),
					})
					history_imported += 1
		else:
			var existing_by_key: Dictionary = {}
			for entry in save.history:
				existing_by_key[str(entry.get("novel_key", ""))] = entry
			for entry in imported_history:
				if typeof(entry) != TYPE_DICTIONARY:
					continue
				var hk: String = str(entry.get("novel_key", ""))
				if hk.is_empty():
					continue
				var h_ts: int = int(entry.get("timestamp", 0))
				if not existing_by_key.has(hk) or h_ts > int(existing_by_key[hk].get("timestamp", 0)):
					existing_by_key[hk] = {
						"novel_key": hk,
						"novel_name": str(entry.get("novel_name", hk)),
						"chapter": int(entry.get("chapter", 0)),
						"timestamp": h_ts,
					}
					history_imported += 1
			var merged: Array[Dictionary] = []
			for entry in existing_by_key.values():
				merged.append(entry)
			merged.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("timestamp", 0)) > int(b.get("timestamp", 0))
			)
			if merged.size() > NovelSave.MAX_HISTORY_ENTRIES:
				merged.resize(NovelSave.MAX_HISTORY_ENTRIES)
			save.history = merged

	# Restore settings on replace (or fill missing keys on merge)
	var imported_settings = data.get("settings", {})
	if typeof(imported_settings) == TYPE_DICTIONARY:
		for sk in imported_settings.keys():
			if replace_existing or not save.settings.has(sk):
				save.settings[sk] = imported_settings[sk]

	return {
		"ok": true,
		"error": "",
		"novels_imported": novels_imported,
		"chapters_imported": chapters_imported,
		"history_imported": history_imported,
	}

static func _ensure_backup_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir and not dir.dir_exists(BACKUP_DIR):
		dir.make_dir_recursive(BACKUP_DIR)

static func create_backup(save: NovelSave, include_chapters: bool = true, is_auto: bool = false) -> Dictionary:
	_ensure_backup_dir()
	var prefix: String = "autobackup_" if is_auto else "backup_"
	var filename: String = "%s%s.zip" % [prefix, build_timestamp_slug()]
	var dest_path: String = BACKUP_DIR.path_join(filename)
	var result: Dictionary = export_library_zip(save, dest_path, include_chapters)
	if result["ok"] and is_auto:
		_prune_auto_backups()
	return result

static func list_backups() -> Array[Dictionary]:
	_ensure_backup_dir()
	var items: Array[Dictionary] = []
	var dir := DirAccess.open(BACKUP_DIR)
	if dir == null:
		return items
	for fname in dir.get_files():
		if not fname.to_lower().ends_with(".zip"):
			continue
		var full_path: String = BACKUP_DIR.path_join(fname)
		var mod_time: int = int(FileAccess.get_modified_time(full_path))
		var f := FileAccess.open(full_path, FileAccess.READ)
		var size_bytes: int = f.get_length() if f else 0
		if f:
			f.close()
		items.append({
			"path": full_path,
			"filename": fname,
			"modified_time": mod_time,
			"size_bytes": size_bytes,
			"is_auto": fname.begins_with("autobackup_"),
		})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["modified_time"]) != int(b["modified_time"]):
			return int(a["modified_time"]) > int(b["modified_time"])
		return str(a["filename"]) > str(b["filename"])
	)
	return items

static func restore_backup(save: NovelSave, backup_path: String) -> Dictionary:
	return import_library(save, backup_path, true)

static func delete_backup(backup_path: String) -> Error:
	return DirAccess.remove_absolute(backup_path)

static func _prune_auto_backups() -> void:
	var auto_items: Array[Dictionary] = []
	for item in list_backups():
		if item["is_auto"]:
			auto_items.append(item)
	for i in range(MAX_AUTO_BACKUPS, auto_items.size()):
		delete_backup(str(auto_items[i]["path"]))

static func check_and_run_auto_backup(save: NovelSave) -> Dictionary:
	if save == null:
		return { "ran": false }
	var interval_name: String = str(save.settings.get("auto_backup_interval", "off"))
	var interval_sec: int = int(AUTO_BACKUP_INTERVALS.get(interval_name, 0))
	if interval_sec <= 0:
		return { "ran": false }
	var now: int = int(Time.get_unix_time_from_system())
	var last_ts: int = int(save.settings.get("last_auto_backup", 0))
	if now - last_ts < interval_sec:
		return { "ran": false }
	var include_chapters: bool = bool(save.settings.get("backup_include_chapters", true))
	var res: Dictionary = create_backup(save, include_chapters, true)
	if res.get("ok", false):
		save.settings["last_auto_backup"] = now
	res["ran"] = true
	return res

static func format_size(size_bytes: int) -> String:
	if size_bytes < 1024:
		return "%d B" % size_bytes
	if size_bytes < 1024 * 1024:
		return "%.1f KB" % (float(size_bytes) / 1024.0)
	return "%.2f MB" % (float(size_bytes) / (1024.0 * 1024.0))

static func _file_size(path: String) -> int:
	if path.is_empty() or not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var sz: int = f.get_length()
	f.close()
	return sz

static func get_storage_summary(save: NovelSave) -> Dictionary:
	var total_downloads_bytes: int = 0
	var novel_items: Array[Dictionary] = []
	if save != null:
		for novel_key in save.novels.keys():
			var nd: NovelData = save.novels[novel_key]
			if nd == null:
				continue
			var bytes: int = 0
			var chap_count: int = 0
			for chap_num in nd.chapters.keys():
				var cp: String = str(nd.chapters[chap_num])
				var sz: int = _file_size(cp)
				if sz > 0:
					bytes += sz
					chap_count += 1
			var cover_bytes: int = _file_size(nd.image_path)
			total_downloads_bytes += bytes + cover_bytes
			if chap_count > 0 or bytes > 0:
				novel_items.append({
					"key": str(novel_key),
					"name": nd.name if not nd.name.is_empty() else str(novel_key),
					"chapter_count": chap_count,
					"size_bytes": bytes,
				})
	novel_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["size_bytes"]) > int(b["size_bytes"])
	)

	var total_backups_bytes: int = 0
	for b in list_backups():
		total_backups_bytes += int(b.get("size_bytes", 0))

	return {
		"downloads_bytes": total_downloads_bytes,
		"backups_bytes": total_backups_bytes,
		"novels": novel_items,
	}

static func clear_novel_downloads(save: NovelSave, novel_key: String) -> int:
	if save == null or not save.novels.has(novel_key):
		return 0
	var nd: NovelData = save.novels[novel_key]
	var removed: int = 0
	for chap_num in nd.chapters.keys():
		var cp: String = str(nd.chapters[chap_num])
		if not cp.is_empty() and FileAccess.file_exists(cp):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(cp)) == OK:
				removed += 1
	nd.chapters.clear()
	return removed

static func clear_all_downloads(save: NovelSave) -> int:
	if save == null:
		return 0
	var total_removed: int = 0
	for novel_key in save.novels.keys():
		total_removed += clear_novel_downloads(save, str(novel_key))
	return total_removed
