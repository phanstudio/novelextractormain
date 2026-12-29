extends Resource
class_name NovelData

@export var name: String
@export var max_chapter_num: int = 0
@export var chapters: Dictionary[int, String] = {} # chapter number -> file path
@export var current_chapter: int = 0
@export var desc: String =  ""
@export var image_path: String = ""
@export var author: String = ""
@export var genres: Array[String] = [] # can become genre enum
@export var status: String = "" # can become Status enum
@export var last_update_time: float = 0.0 # change as appropriate
@export var last_update_amount: int = 0
@export var read_list: Array[int] = []
@export var chapter_progress: Dictionary = {} # int chapter_num -> int percent (1..94)

var _read_set_cache: Dictionary = {}
var _read_set_synced_len: int = -1

func _ensure_read_set() -> void:
	if _read_set_synced_len == read_list.size():
		return
	_read_set_cache.clear()
	for ch in read_list:
		_read_set_cache[ch] = true
	_read_set_synced_len = read_list.size()

func mark_chapter_read(chapter_num: int) -> void:
	if chapter_num > 0:
		_ensure_read_set()
		if not _read_set_cache.has(chapter_num):
			read_list.append(chapter_num)
			_read_set_cache[chapter_num] = true
			_read_set_synced_len = read_list.size()
	chapter_progress.erase(chapter_num)

func mark_chapter_unread(chapter_num: int) -> void:
	var idx: int = read_list.find(chapter_num)
	if idx >= 0:
		read_list.remove_at(idx)
		_read_set_cache.erase(chapter_num)
		_read_set_synced_len = read_list.size()
	chapter_progress.erase(chapter_num)

func set_chapter_progress(chapter_num: int, pct: int) -> void:
	if chapter_num <= 0:
		return
	var clamped: int = clampi(pct, 0, 100)
	if clamped >= 95:
		mark_chapter_read(chapter_num)
	elif clamped <= 0:
		chapter_progress.erase(chapter_num)
	elif not is_chapter_read(chapter_num):
		chapter_progress[chapter_num] = clamped

func get_chapter_progress(chapter_num: int) -> int:
	if chapter_num <= 0 or is_chapter_read(chapter_num):
		return 0
	return clampi(int(chapter_progress.get(chapter_num, 0)), 0, 94)

func is_chapter_read(chapter_num: int) -> bool:
	_ensure_read_set()
	return _read_set_cache.has(chapter_num)

func get_read_count() -> int:
	return read_list.size() if not read_list.is_empty() else max(0, current_chapter)

func get_unread_count() -> int:
	if max_chapter_num <= 0:
		return 0
	return maxi(0, max_chapter_num - get_read_count())

func get_read_percentage() -> int:
	if max_chapter_num <= 0:
		return 0
	return clampi(int(round(float(get_read_count()) * 100.0 / float(max_chapter_num))), 0, 100)

func get_next_chapter_num() -> int:
	if current_chapter > 0:
		if not is_chapter_read(current_chapter):
			return current_chapter
		if max_chapter_num > 0:
			return mini(current_chapter + 1, max_chapter_num)
		return current_chapter + 1
	if max_chapter_num > 0:
		for ch in range(1, max_chapter_num + 1):
			if not is_chapter_read(ch):
				return ch
	return 1

func get_progress_text() -> String:
	var read_count: int = get_read_count()
	if max_chapter_num > 0:
		return "Read %d / %d" % [read_count, max_chapter_num]
	return "Read %d" % read_count
