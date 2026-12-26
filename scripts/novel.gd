extends Page

@onready var http_request: HTTPRequest = %HTTPRequest
@onready var novel_name: Label = %NovelName
@onready var from: TextEdit = %from
@onready var to: TextEdit = %to
@onready var body: VBoxContainer = %body
@onready var chapters: Label = %chapters
@onready var updatetoggle: Button = %updatetoggle
@onready var currently_reading: Button = %currently_reading
@onready var filterbutton: MenuButton = %filterbutton
@onready var expand_button: Button = %ExpandButton
@onready var novel_desc: Label = %NovelDesc
@onready var novel_cover: TextureRect = %NovelCover
@onready var cover_full_view: Control = %CoverFullView
@onready var cover_full_image: TextureRect = %CoverFullImage
@onready var novel_author: Label = %NovelAuthor
@onready var novel_status: Label = %NovelStatus
@onready var save_button: Button = %saveButton
@onready var novel_data: NovelData= NovelData.new()
@onready var downloadbutton: MenuButton = %downloadbutton
@onready var customdownloadpopuup: PopupPanel = %customdownloadpopuup
@onready var update_request: HTTPRequest = %updateRequest

@export var not_main:bool = false

var download_queue: Array[int] = []
var download_list: Array = []
var current_novel: String
var request_handeled: bool = false

const close: Texture = preload("res://assets/svg/x.svg")
const CIRCLE_ELLIPSIS = preload("res://assets/svg/circle-ellipsis.svg")
const ARROW_DOWN_TO_LINE = preload("res://assets/svg/arrow-down-to-line.svg")
# Downloads
const DOWNLOAD = preload("res://assets/svg/download.svg")
const CHECK_LINE = preload("res://assets/svg/check-line.svg")
const CHECK = preload("res://assets/svg/check.svg")
const CHECK_CHECK = preload("res://assets/svg/check-check.svg")
const CHEVRON_UP = preload("res://assets/svg/chevron-up.svg")
const CHEVRON_DOWN = preload("res://assets/svg/chevron-down.svg")
const CIRCLE_CHECK_BIG = preload("res://assets/svg/circle-check-big.svg")
const BOOK_OPEN = preload("res://assets/svg/book-open.svg")
const REFRESH_CW = preload("res://assets/svg/refresh-cw.svg")
const SEARCH = preload("res://assets/svg/search.svg")

func _ready():
	super._ready()
	http_request.request_completed.connect(_on_HTTPRequest_request_completed)
	update_request.request_completed.connect(process_update_request)
	current_novel = Globals.selected_novel
	if Globals.novel_data.novels.has(current_novel):
		genrate_from_novel_url(current_novel)
		save_button.icon = CIRCLE_CHECK_BIG
		novel_data = Globals.novel_data.novels[current_novel]
	if !not_main:
		save_button.pressed.connect(interact_with_lib)
	filterbutton.get_popup().index_pressed.connect(_update_filter)
	downloadbutton.get_popup().index_pressed.connect(_download_chapters)
	if Globals and Globals.download_manager:
		if not Globals.download_manager.chapter_downloaded.is_connected(_on_manager_chapter_downloaded):
			Globals.download_manager.chapter_downloaded.connect(_on_manager_chapter_downloaded)

func _exit_tree() -> void:
	if Globals and Globals.download_manager:
		if Globals.download_manager.chapter_downloaded.is_connected(_on_manager_chapter_downloaded):
			Globals.download_manager.chapter_downloaded.disconnect(_on_manager_chapter_downloaded)

func _on_manager_chapter_downloaded(novel_key: String, chapter: int, is_temp: bool) -> void:
	if novel_key != current_novel:
		return
	if not is_temp and chapter not in download_list:
		download_list.append(chapter)
	var idx: int = chapter - 1
	if idx >= 0 and idx < body.get_child_count():
		var btn := body.get_child(idx) as Button
		if btn:
			_apply_chapter_button_style(btn, chapter, chapter in download_list)

## put things like name, url, cover and so on
func _set_novel_properties(propeties:Dictionary):
	for i in propeties.keys():
		novel_data.set(i, propeties[i])

func generate_content(nov_path:String, nov_name:String, chap_num:int, nov_desc:String =""):
	for i in body.get_children():
		body.remove_child(i)
		i.queue_free()
	if novel_name:
		novel_name.text = nov_name
		_update_chapters_header(chap_num)
	if nov_desc:
		novel_desc.text = nov_desc
	if Globals.novel_data.novels.has(nov_path):
		download_list = Globals.novel_data.novels[nov_path].chapters.keys()
	else:
		download_list = []
	for i in chap_num:
		create_chapters(i)
	if Globals.novel_data.novels.has(nov_path):
		var nd: NovelData = Globals.novel_data.novels[nov_path]
		if nd.current_chapter != 0:
			currently_reading.text = "Currently reading Chapter %s  (%s)" % [
				nd.current_chapter,
				nd.get_progress_text()
			]

func _update_chapters_header(chap_num: int) -> void:
	if not chapters:
		return
	if Globals.novel_data.novels.has(current_novel):
		var nd: NovelData = Globals.novel_data.novels[current_novel]
		chapters.text = "Chapters (%d)  •  %s" % [chap_num, nd.get_progress_text()]
	else:
		chapters.text = "Chapters (%d)" % chap_num

func set_cover(img:Texture):
	novel_cover.texture = img
	if cover_full_image:
		cover_full_image.texture = img

func _on_novel_cover_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_open_cover_full_view()
	elif event is InputEventScreenTouch and event.pressed:
		_open_cover_full_view()

func _open_cover_full_view() -> void:
	if cover_full_view and cover_full_image and novel_cover and novel_cover.texture:
		cover_full_image.texture = novel_cover.texture
		cover_full_view.show()

func _on_cover_full_view_close_pressed() -> void:
	if cover_full_view:
		cover_full_view.hide()

func set_author_and_status(author:String="", status:String = ""): # the other one
	if author:
		novel_author.text = author
	if status:
		novel_status.text = status

func genrate_from_novel_url(novel_url):
	novel_data = Globals.novel_data.novels[novel_url]
	generate_content(novel_url, novel_data.name, novel_data.max_chapter_num, novel_data.desc)
	set_cover(Globals.novel_data.load_image(novel_data))
	set_author_and_status(novel_data.author, novel_data.status)

func _update_filter(id:int):
	var filters = filterbutton.get_popup().get_item_text(id)
	for i in range(body.get_child_count()):
		var btn := body.get_child(i) as Button
		if btn == null:
			continue
		var chap_num: int = i + 1
		var is_downloaded: bool = chap_num in download_list
		var is_read: bool = novel_data != null and novel_data.is_chapter_read(chap_num)
		match filters:
			"None":
				btn.visible = true
			"Only downloaded", "Only download":
				btn.visible = is_downloaded
			"Unread":
				btn.visible = not is_read

func _apply_chapter_button_style(button: Button, chap_num: int, is_downloaded: bool) -> void:
	var is_read: bool = novel_data != null and novel_data.is_chapter_read(chap_num)
	button.text = "Chapter %d  •  Read" % chap_num if is_read else "Chapter %d" % chap_num
	if is_read and is_downloaded:
		button.icon = CHECK_CHECK
	elif is_downloaded:
		button.icon = CHECK_LINE
	elif is_read:
		button.icon = CHECK
	else:
		button.icon = DOWNLOAD
	button.modulate = Color(0.62, 0.66, 0.76, 1.0) if is_read else Color(1.0, 1.0, 1.0, 1.0)
	# All chapters remain clickable for Smart Downloading on demand.
	button.disabled = false

func create_chapters(key):
	var chap_num: int = key + 1
	var button = PassthroughButton.new()
	button.custom_minimum_size.y = 40
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func(): _open_chapter(chap_num))
	_apply_chapter_button_style(button, chap_num, chap_num in download_list)
	body.add_child(button)

func _open_chapter(chap_num: int) -> void:
	if current_novel.is_empty():
		return
	if not Globals.novel_data.novels.has(current_novel) and novel_data != null:
		Globals.temp_novel_meta[current_novel] = novel_data
	Globals.selected_novel = current_novel
	Globals.selected_chapter = chap_num
	if next_page.is_empty():
		get_tree().change_scene_to_file("res://scene/read.tscn")
	else:
		self.on_next_pressed()

func _ensure_saved_for_permanent_download() -> void:
	if current_novel.is_empty():
		return
	if not Globals.novel_data.novels.has(current_novel):
		if novel_cover and novel_cover.texture:
			var img: Image = novel_cover.texture.get_image()
			if img:
				Globals.novel_data.save_image(novel_data, img, current_novel)
		Globals.novel_data.novels[current_novel] = novel_data
		save_button.icon = CIRCLE_CHECK_BIG
		Globals.save_info()

func update_chapters(index, disabled:bool = true):
	var chap_num: int = index + 1
	if not disabled and chap_num not in download_list:
		download_list.append(chap_num)
	if index >= 0 and index < body.get_child_count():
		var button = body.get_child(index) as Button
		_apply_chapter_button_style(button, chap_num, not disabled)
		Globals.save_info()

func update_max(new_max: int):
	var count:int = 0
	var old_max:int = body.get_child_count()
	if old_max > new_max:
		for i in body.get_children():
			if count >= new_max:
				body.remove_child(i)
			count += 1
	elif old_max == new_max: return
	else:
		for i in range(old_max, new_max):
			create_chapters(i)
	chapters.text = "Chapters(%s)"% new_max

func send_post_request(novel:String, num:int):
	request_handeled = true
	var url = "https://novelextractor.vercel.app/extract_text"
	#prints(novel, num)
	var json_data = {
		"novel": novel,
		"num": str(num)
	}

	var headers = ["Content-Type: application/json"]
	var jsonbody = JSON.stringify(json_data)
	var err = http_request.request(
		url,
		headers,
		HTTPClient.METHOD_POST,
		jsonbody
	)
	if err != OK:
		push_error("HTTP request failed to start: %s" % err)

func send_update_request(novel:String):
	request_handeled = true
	var url = "https://novelextractor.vercel.app/update"
	var json_data = {
		"path": novel,
	}
	updatetoggle.icon = SEARCH
	var headers = ["Content-Type: application/json"]
	var jsonbody = JSON.stringify(json_data)
	var err = update_request.request(
		url,
		headers,
		HTTPClient.METHOD_POST,
		jsonbody
	)
	if err != OK:
		push_error("HTTP request failed to start: %s" % err)

func _on_HTTPRequest_request_completed(_result, response_code, _headers, jsonbody):
	if response_code == 200:
		var json = JSON.parse_string(jsonbody.get_string_from_utf8())
		if json and "text" in json:
			var result_text = json["text"]
			var num = download_queue.pop_front()
			Globals.novel_data.save_chapter_text(
				novel_data,
				num,
				result_text,
				current_novel
			)
			update_chapters(num-1, false)
			if !download_queue.is_empty():
				send_post_request(current_novel, download_queue[0])
			else:
				request_handeled = false
			return
		else:
			push_error("Missing 'text' field in response.")
	else:
		push_error("HTTP Error %s" % response_code)
	request_handeled = false

func process_update_request(_result, response_code, _headers, jsonbody):
	if response_code == 200:
		var json = JSON.parse_string(jsonbody.get_string_from_utf8())
		updatetoggle.icon = REFRESH_CW
		novel_data.max_chapter_num = json["last_update"].to_int()
		update_max(novel_data.max_chapter_num)
		Globals.novel_data.novels[current_novel] = novel_data
		Globals.save_info()
		request_handeled = false
	else:
		print("show reload button and error screen")

func _on_download_pressed() -> void:
	_ensure_saved_for_permanent_download()
	var max_ch: int = max(1, novel_data.max_chapter_num if novel_data else body.get_child_count())
	var new_min: int = clampi(from.text.to_int(), 1, max_ch)
	var new_max: int = clampi(max(to.text.to_int(), new_min), new_min, max_ch)
	from.text = str(new_min)
	to.text = str(new_max)
	var chaps: Array[int] = []
	for i in range(new_min, new_max + 1):
		chaps.append(i)
	if Globals and Globals.download_manager:
		Globals.download_manager.enqueue_range(current_novel, chaps, false, 0)
	customdownloadpopuup.hide()

func _on_play_pressed() -> void:
	if current_novel.is_empty():
		return
	var target_ch: int = 1
	if Globals.novel_data.novels.has(current_novel) and Globals.novel_data.novels[current_novel].current_chapter > 0:
		target_ch = Globals.novel_data.novels[current_novel].current_chapter
	_open_chapter(target_ch)

func _on_expand_button_toggled(toggled_on: bool) -> void:
	if toggled_on:
		expand_button.icon = CHEVRON_UP
		novel_desc.max_lines_visible = -1
	else:
		expand_button.icon = CHEVRON_DOWN
		novel_desc.max_lines_visible = 2
	novel_desc.text += " "
	novel_desc.text = novel_desc.text.rstrip(" ")

func interact_with_lib():
	if Globals.novel_data.novels.has(current_novel):
		Globals.novel_data.delete_info(current_novel)
		Globals.novel_data.novels.erase(current_novel)
		save_button.icon = BOOK_OPEN
	else:
		Globals.novel_data.novels[current_novel] = novel_data
		save_button.icon = CIRCLE_CHECK_BIG

func check_lib():
	if Globals.novel_data.novels.has(current_novel):
		save_button.icon = CIRCLE_CHECK_BIG
	else:
		save_button.icon = BOOK_OPEN
	novel_data = NovelData.new()

func _download_chapters(id: int):
	var filters = downloadbutton.get_popup().get_item_text(id)
	var download_amount = 0
	match filters:
		"Next Chapter":
			download_amount = 1
		"Next 5 Chapters":
			download_amount = 5
		"Next 10 Chapters":
			download_amount = 10
		"Custom Download":
			customdownloadpopuup.show()
			return
		"Delete Downloads":
			if Globals.novel_data.novels.has(current_novel):
				LibraryBackupManager.clear_novel_downloads(Globals.novel_data, current_novel)
				download_list.clear()
				Globals.save_info()
				for idx in range(body.get_child_count()):
					var btn := body.get_child(idx) as Button
					if btn:
						_apply_chapter_button_style(btn, idx + 1, false)
			return

	_ensure_saved_for_permanent_download()
	var chap_keys = novel_data.chapters.keys()
	var chapter_max: int = chap_keys.max() if chap_keys.size() > 0 else 0
	var next_ch: int = chapter_max + 1
	var max_ch: int = max(1, novel_data.max_chapter_num)
	var chaps: Array[int] = []
	for i in range(next_ch, min(next_ch + download_amount, max_ch + 1)):
		chaps.append(i)
	if Globals and Globals.download_manager and not chaps.is_empty():
		Globals.download_manager.enqueue_range(current_novel, chaps, false, 0)

func handle_back_request() -> void:
	if cover_full_view and cover_full_view.visible:
		cover_full_view.hide()
		return
	if customdownloadpopuup and customdownloadpopuup.visible:
		customdownloadpopuup.hide()
		return
	on_prev_pressed()

func on_prev_pressed():
	super.on_prev_pressed()
	Globals.selected_novel = ""

func _on_updatetoggle_pressed() -> void:
	send_update_request(current_novel)
