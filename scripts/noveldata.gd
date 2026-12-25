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
# add from where later # website

func mark_chapter_read(chapter_num: int) -> void:
	if chapter_num > 0 and chapter_num not in read_list:
		read_list.append(chapter_num)

func is_chapter_read(chapter_num: int) -> bool:
	return chapter_num in read_list

func get_read_count() -> int:
	return read_list.size() if not read_list.is_empty() else max(0, current_chapter)

func get_progress_text() -> String:
	var read_count: int = get_read_count()
	if max_chapter_num > 0:
		return "Read %d / %d" % [read_count, max_chapter_num]
	return "Read %d" % read_count
