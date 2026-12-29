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
@onready var cover_clip: PanelContainer = %CoverClip
@onready var cover_full_view: Control = %CoverFullView
@onready var cover_full_image: TextureRect = %CoverFullImage
@onready var novel_author: Label = %NovelAuthor
@onready var novel_status: Label = %NovelStatus
@onready var save_button: Button = %saveButton
@onready var novel_data: NovelData = NovelData.new()
@onready var downloadbutton: MenuButton = %downloadbutton
@onready var customdownloadpopuup: PopupPanel = %customdownloadpopuup
@onready var update_request: HTTPRequest = %updateRequest
@onready var _select_toggle_btn: Button = %SelectToggleButton
@onready var _select_bar: PanelContainer = %SelectBar
@onready var _select_count_label: Label = %SelectCountLabel
@onready var _select_all_btn: Button = %SelectAllBtn
@onready var _mark_read_btn: Button = %MarkReadBtn
@onready var _mark_unread_btn: Button = %MarkUnreadBtn
@onready var _bulk_download_btn: Button = %BulkDownloadBtn
@onready var _exit_select_btn: Button = %ExitSelectBtn

@export var not_main: bool = false

var download_queue: Array[int] = []
var download_list: Array = []
var _downloaded_set: Dictionary = {} # int chap_num -> true (O(1) lookup)
var current_novel: String
var request_handeled: bool = false
var _status_raw: String = ""

# Lazy on-demand chapter instantiation so opening AND first scroll are 60fps even for 2,000+ chapters
const INITIAL_CHAPTER_BATCH: int = 50
const SCROLL_LOAD_BATCH: int = 40
const SCROLL_LOAD_THRESHOLD_PX: float = 700.0
var _pending_chapter_next: int = 0
var _pending_chapter_target: int = 0
var _active_filter: String = "None"
var _novel_scroll: ScrollContainer = null

# Tachiyomi Multi-Select state
var _select_mode: bool = false
var _selected_chapters: Dictionary = {} # int -> true
var _last_selected_chapter: int = -1
var _cover_opened_ms: int = 0

const CHAPTER_ROW_SCENE = preload("res://scene/custom_components/chapter_row.tscn")

const ICON_DOWNLOAD = preload("res://assets/svg/luxury/download_thin.svg")
const ICON_CHECK_SINGLE = preload("res://assets/svg/luxury/check_single.svg")
const ICON_CHECK_DOUBLE = preload("res://assets/svg/luxury/check_double.svg")
const ICON_UNREAD = preload("res://assets/svg/luxury/unread_thin.svg")
const ICON_CLOSE = preload("res://assets/svg/luxury/close_thin.svg")
const ICON_BOOKMARK_ON = preload("res://assets/svg/luxury/bookmark_filled.svg")
const ICON_BOOKMARK_OFF = preload("res://assets/svg/luxury/bookmark_outline.svg")
const ICON_REFRESH = preload("res://assets/svg/luxury/refresh_thin.svg")
const ICON_SEARCH = preload("res://assets/svg/luxury/search_thin.svg")
const ICON_FILTER = preload("res://assets/svg/luxury/filter_thin.svg")
const ICON_SELECT = preload("res://assets/svg/luxury/select_thin.svg")
const ICON_SELECT_ALL = preload("res://assets/svg/luxury/select_all_thin.svg")
const ICON_DESELECT_ALL = preload("res://assets/svg/luxury/deselect_all_thin.svg")
const ICON_PLAY = preload("res://assets/svg/luxury/play_thin.svg")
const ICON_BACK = preload("res://assets/svg/luxury/back_chevron.svg")
const CHEVRON_UP = preload("res://assets/svg/chevron-up.svg")
const CHEVRON_DOWN = preload("res://assets/svg/chevron-down.svg")

func _ready() -> void:
	super._ready()
	set_process(false)
	http_request.request_completed.connect(_on_HTTPRequest_request_completed)
	update_request.request_completed.connect(process_update_request)
	_novel_scroll = get_node_or_null("MarginContainer/Novel/ScrollContainer") as ScrollContainer
	if _novel_scroll and _novel_scroll.get_v_scroll_bar():
		_novel_scroll.get_v_scroll_bar().value_changed.connect(_on_novel_scroll_changed)
	_apply_theme()
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_on_theme_changed)

	current_novel = Globals.selected_novel
	if Globals.novel_data.novels.has(current_novel):
		genrate_from_novel_url(current_novel)
		novel_data = Globals.novel_data.novels[current_novel]
		_update_save_button_visual(true)
	else:
		_update_save_button_visual(false)
	if not not_main:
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

func _on_theme_changed() -> void:
	_apply_theme()
	_refresh_all_chapter_buttons()

func _apply_theme() -> void:
	var p := AppTheme.get_palette()
	# Canvas background (strip old hardcoded dark-blue panel styles)
	var bg_rect := get_node_or_null("ColorRect") as ColorRect
	if bg_rect:
		bg_rect.color = p["bg"]
	for child in get_children():
		if child is PanelContainer and child != _select_bar:
			child.add_theme_stylebox_override("panel", AppTheme.make_flat(p["bg"], 0, 0.0, 0.0))

	# Strip old dark-blue chapter list wrapper panel so chapters sit directly on the canvas
	# with bottom clearance so the floating "Ch. X" FAB never covers the last chapter
	if body and body.get_parent() is PanelContainer:
		var ch_sb := StyleBoxEmpty.new()
		ch_sb.content_margin_bottom = 76.0
		(body.get_parent() as PanelContainer).add_theme_stylebox_override("panel", ch_sb)

	if cover_clip:
		cover_clip.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface"], 9, 0.0, 0.0))

	# Compact left-aligned Tachiyomi action row (remove wasted spacer)
	if save_button and save_button.get_parent() is HBoxContainer:
		var act_row := save_button.get_parent() as HBoxContainer
		act_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		act_row.add_theme_constant_override("separation", 16)
		save_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var spacer := act_row.get_node_or_null("Control")
		if spacer:
			spacer.visible = false

	if novel_name:
		novel_name.label_settings = null
		AppTheme.style_editorial_header(novel_name, 19)
		novel_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		novel_name.max_lines_visible = 3
		novel_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if novel_author:
		novel_author.add_theme_color_override("font_color", p["muted"])
		novel_author.add_theme_font_size_override("font_size", 13)
	if novel_status:
		novel_status.add_theme_color_override("font_color", p["faint"])
		novel_status.add_theme_font_size_override("font_size", 12)
	if novel_desc:
		novel_desc.add_theme_color_override("font_color", p["muted"])
		novel_desc.add_theme_font_size_override("font_size", 13)
	if chapters:
		chapters.add_theme_color_override("font_color", p["fg"])
		chapters.add_theme_font_size_override("font_size", 14)

	if prev_button:
		prev_button.icon = ICON_BACK
		prev_button.custom_minimum_size = Vector2(42, 42)
		AppTheme.style_ghost_icon_button(prev_button, false)
	if updatetoggle:
		updatetoggle.icon = ICON_REFRESH
		updatetoggle.custom_minimum_size = Vector2(42, 42)
		AppTheme.style_ghost_icon_button(updatetoggle, false)
	if downloadbutton:
		downloadbutton.icon = ICON_DOWNLOAD
		downloadbutton.custom_minimum_size = Vector2(42, 42)
		AppTheme.style_ghost_icon_button(downloadbutton, false)
	if filterbutton:
		filterbutton.icon = ICON_FILTER
		filterbutton.custom_minimum_size = Vector2(40, 40)
		AppTheme.style_ghost_icon_button(filterbutton, false)
	if expand_button:
		AppTheme.style_ghost_icon_button(expand_button, false)

	# Auto-sizing Tachiyomi bottom-right floating FAB ("▶ Ch. 2" -> compact, "▶ Ch. 1096" -> grows)
	if currently_reading:
		currently_reading.clip_text = false
		currently_reading.custom_minimum_size = Vector2(0, 46)
		var fab_sb := AppTheme.make_flat(p["accent"], 23, 18.0, 10.0)
		fab_sb.shadow_color = Color(0, 0, 0, 0.35)
		fab_sb.shadow_size = 10
		fab_sb.shadow_offset = Vector2(0, 4)
		currently_reading.add_theme_stylebox_override("normal", fab_sb)
		currently_reading.add_theme_stylebox_override("hover", AppTheme.make_flat(p["accent"].lightened(0.08), 23, 18.0, 10.0))
		currently_reading.add_theme_stylebox_override("pressed", AppTheme.make_flat(p["accent"].darkened(0.08), 23, 18.0, 10.0))
		currently_reading.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		currently_reading.add_theme_color_override("font_color", p["accent_fg"])
		currently_reading.add_theme_color_override("font_hover_color", p["accent_fg"])
		currently_reading.add_theme_color_override("font_pressed_color", p["accent_fg"])
		currently_reading.add_theme_color_override("icon_normal_color", p["accent_fg"])
		currently_reading.add_theme_color_override("icon_hover_color", p["accent_fg"])
		currently_reading.add_theme_color_override("icon_pressed_color", p["accent_fg"])
		currently_reading.visible = not _select_mode
		currently_reading.reset_size()

	if _select_toggle_btn:
		AppTheme.style_ghost_icon_button(_select_toggle_btn, _select_mode)
	if _select_bar:
		AppTheme.apply_glassmorphic(_select_bar, 24.0, 12.0, 8.0)
	for sb in [_select_all_btn, _mark_read_btn, _mark_unread_btn, _exit_select_btn]:
		if sb:
			AppTheme.style_ghost_icon_button(sb, false)
	if _bulk_download_btn:
		AppTheme.style_ghost_icon_button(_bulk_download_btn, true)
	if body:
		body.add_theme_constant_override("separation", 2)
	_update_save_button_visual(Globals.novel_data.novels.has(current_novel))

func _update_save_button_visual(in_lib: bool) -> void:
	if save_button == null:
		return
	save_button.icon = ICON_BOOKMARK_ON if in_lib else ICON_BOOKMARK_OFF
	save_button.text = ""
	save_button.tooltip_text = "In library" if in_lib else "Add to library"
	save_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	save_button.custom_minimum_size = Vector2(40, 40)
	AppTheme.style_ghost_icon_button(save_button, in_lib)

func _toggle_select_mode() -> void:
	if _select_mode:
		_exit_select_mode()
	else:
		_select_mode = true
		_selected_chapters.clear()
		if _select_bar:
			_select_bar.visible = true
		if currently_reading:
			currently_reading.visible = false
		if _select_toggle_btn:
			_select_toggle_btn.tooltip_text = "Cancel selection"
			AppTheme.style_ghost_icon_button(_select_toggle_btn, true)
		_update_select_count()
		_refresh_all_chapter_buttons()

func _exit_select_mode() -> void:
	_select_mode = false
	_selected_chapters.clear()
	if _select_bar:
		_select_bar.visible = false
	if currently_reading:
		currently_reading.visible = true
	if _select_toggle_btn:
		_select_toggle_btn.tooltip_text = "Select chapters"
		AppTheme.style_ghost_icon_button(_select_toggle_btn, false)
	_refresh_all_chapter_buttons()

func _update_select_count() -> void:
	if _select_count_label:
		_select_count_label.text = "%d" % _selected_chapters.size()
	if _select_all_btn and body:
		var visible_count: int = 0
		for i in range(body.get_child_count()):
			var b := body.get_child(i) as Control
			if b and b.visible:
				visible_count += 1
		var all_selected: bool = visible_count > 0 and _selected_chapters.size() >= visible_count
		_select_all_btn.icon = ICON_DESELECT_ALL if all_selected else ICON_SELECT_ALL
		_select_all_btn.tooltip_text = "Deselect all" if all_selected else "Select all"

func _on_select_all_pressed() -> void:
	_ensure_all_chapters_loaded()
	var total: int = body.get_child_count()
	if _selected_chapters.size() >= total:
		_selected_chapters.clear()
	else:
		for i in range(total):
			var btn := body.get_child(i) as Button
			if btn and btn.visible:
				_selected_chapters[i + 1] = true
	_update_select_count()
	_refresh_all_chapter_buttons()

func _on_bulk_mark_read(mark_read: bool) -> void:
	if _selected_chapters.is_empty() or novel_data == null:
		return
	for ch in _selected_chapters.keys():
		var chap_num: int = int(ch)
		if mark_read:
			novel_data.mark_chapter_read(chap_num)
		else:
			novel_data.mark_chapter_unread(chap_num)
	if Globals.novel_data.novels.has(current_novel):
		Globals.save_info()
	_update_chapters_header(body.get_child_count())
	_update_next_chapter_cta()
	_refresh_status_and_progress()
	_exit_select_mode()

func _on_bulk_download_pressed() -> void:
	if _selected_chapters.is_empty():
		return
	_ensure_saved_for_permanent_download()
	var chaps: Array[int] = []
	for ch in _selected_chapters.keys():
		chaps.append(int(ch))
	chaps.sort()
	if Globals and Globals.download_manager and not chaps.is_empty():
		Globals.download_manager.enqueue_range(current_novel, chaps, false, 0)
	_exit_select_mode()

func _on_manager_chapter_downloaded(novel_key: String, chapter: int, is_temp: bool) -> void:
	if novel_key != current_novel:
		return
	if not is_temp and not _downloaded_set.has(chapter):
		_downloaded_set[chapter] = true
		download_list.append(chapter)
	var idx: int = chapter - 1
	if idx >= 0 and idx < body.get_child_count():
		var btn := body.get_child(idx) as Button
		if btn:
			_apply_chapter_button_style(btn, chapter, _downloaded_set.has(chapter))

func _set_novel_properties(propeties: Dictionary) -> void:
	for i in propeties.keys():
		novel_data.set(i, propeties[i])

func generate_content(nov_path: String, nov_name: String, chap_num: int, nov_desc: String = "") -> void:
	set_process(false)
	_pending_chapter_next = 0
	_pending_chapter_target = 0
	for i in body.get_children():
		body.remove_child(i)
		i.queue_free()
	if novel_name:
		novel_name.text = nov_name
		_update_chapters_header(chap_num)
	if nov_desc:
		novel_desc.text = nov_desc
	_downloaded_set.clear()
	if Globals.novel_data.novels.has(nov_path):
		download_list = Globals.novel_data.novels[nov_path].chapters.keys()
		for ch in download_list:
			_downloaded_set[int(ch)] = true
	else:
		download_list = []

	var first_batch: int = mini(chap_num, INITIAL_CHAPTER_BATCH)
	for i in first_batch:
		create_chapters(i)
	_pending_chapter_next = first_batch
	_pending_chapter_target = chap_num
	_update_next_chapter_cta()
	_refresh_status_and_progress()

func _on_novel_scroll_changed(_val: float) -> void:
	if _pending_chapter_next >= _pending_chapter_target or _novel_scroll == null:
		return
	var vbar := _novel_scroll.get_v_scroll_bar()
	if vbar == null:
		return
	var dist_to_bottom: float = (vbar.max_value - vbar.page) - vbar.value
	if dist_to_bottom <= SCROLL_LOAD_THRESHOLD_PX:
		_load_next_chapter_batch(SCROLL_LOAD_BATCH)

func _load_next_chapter_batch(count: int) -> void:
	if _pending_chapter_next >= _pending_chapter_target:
		return
	var batch_end: int = mini(_pending_chapter_next + count, _pending_chapter_target)
	for i in range(_pending_chapter_next, batch_end):
		create_chapters(i)
	_pending_chapter_next = batch_end

func _ensure_all_chapters_loaded() -> void:
	if _pending_chapter_next < _pending_chapter_target:
		_load_next_chapter_batch(_pending_chapter_target - _pending_chapter_next)

func _update_next_chapter_cta() -> void:
	if currently_reading == null:
		return
	var next_ch: int = 1
	if Globals.novel_data.novels.has(current_novel):
		next_ch = Globals.novel_data.novels[current_novel].get_next_chapter_num()
	elif novel_data:
		next_ch = novel_data.get_next_chapter_num()
	currently_reading.text = "Ch. %d" % next_ch
	currently_reading.reset_size()
	currently_reading.offset_right = -18.0
	currently_reading.offset_bottom = -18.0
	currently_reading.offset_left = -18.0 - currently_reading.size.x
	currently_reading.offset_top = -18.0 - currently_reading.size.y

func _refresh_status_and_progress() -> void:
	if novel_status == null:
		return
	var nd: NovelData = Globals.novel_data.novels[current_novel] if Globals.novel_data.novels.has(current_novel) else novel_data
	var base_status: String = _status_raw if not _status_raw.is_empty() else (nd.status if nd else "")
	novel_status.text = base_status

func _update_chapters_header(chap_num: int) -> void:
	if not chapters:
		return
	chapters.text = "%d chapters" % chap_num

func set_cover(img: Texture) -> void:
	novel_cover.texture = img
	if cover_full_image:
		cover_full_image.texture = img

func _on_novel_cover_gui_input(event: InputEvent) -> void:
	# Open on release (not press-down) so lifting finger doesn't immediately trigger the full-view close button
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_open_cover_full_view()
	elif event is InputEventScreenTouch and not event.pressed:
		_open_cover_full_view()

func _open_cover_full_view() -> void:
	if cover_full_view and cover_full_image and novel_cover and novel_cover.texture:
		cover_full_image.texture = novel_cover.texture
		_cover_opened_ms = Time.get_ticks_msec()
		cover_full_view.show()

func _on_cover_full_view_close_pressed() -> void:
	if Time.get_ticks_msec() - _cover_opened_ms < 220:
		return
	if cover_full_view:
		cover_full_view.hide()

func set_author_and_status(author: String = "", status: String = "") -> void:
	if author:
		novel_author.text = author
	if status:
		_status_raw = status
	_refresh_status_and_progress()

func genrate_from_novel_url(novel_url) -> void:
	novel_data = Globals.novel_data.novels[novel_url]
	generate_content(novel_url, novel_data.name, novel_data.max_chapter_num, novel_data.desc)
	set_cover(Globals.novel_data.load_image(novel_data))
	set_author_and_status(novel_data.author, novel_data.status)

func _update_filter(id: int) -> void:
	_active_filter = filterbutton.get_popup().get_item_text(id)
	if _active_filter != "None":
		_ensure_all_chapters_loaded()
	for i in range(body.get_child_count()):
		var btn := body.get_child(i) as Button
		if btn == null:
			continue
		var chap_num: int = i + 1
		btn.visible = _chapter_matches_filter(chap_num)

func _chapter_matches_filter(chap_num: int) -> bool:
	match _active_filter:
		"Only downloaded", "Only download":
			return _downloaded_set.has(chap_num)
		"Unread":
			return not (novel_data != null and novel_data.is_chapter_read(chap_num))
		_:
			return true

func _refresh_all_chapter_buttons() -> void:
	if body == null:
		return
	for i in range(body.get_child_count()):
		var btn := body.get_child(i) as Button
		if btn:
			var ch: int = i + 1
			_apply_chapter_button_style(btn, ch, _downloaded_set.has(ch))

func _apply_chapter_button_style(button: Button, chap_num: int, is_downloaded: bool) -> void:
	var is_read: bool = novel_data != null and novel_data.is_chapter_read(chap_num)
	var is_selected: bool = _select_mode and _selected_chapters.has(chap_num)
	var prog_pct: int = novel_data.get_chapter_progress(chap_num) if novel_data else 0
	if button is ChapterRow:
		(button as ChapterRow).setup(chap_num, is_read, is_downloaded, is_selected, prog_pct)

func create_chapters(key) -> void:
	var chap_num: int = key + 1
	var row := CHAPTER_ROW_SCENE.instantiate() as ChapterRow
	row.pressed.connect(func(): _on_chapter_clicked(chap_num))
	row.long_pressed.connect(func(): _on_chapter_long_pressed(chap_num))
	var prog_pct: int = novel_data.get_chapter_progress(chap_num) if novel_data else 0
	row.setup(chap_num, novel_data != null and novel_data.is_chapter_read(chap_num), _downloaded_set.has(chap_num), _select_mode and _selected_chapters.has(chap_num), prog_pct)
	row.visible = _chapter_matches_filter(chap_num)
	body.add_child(row)

func _on_chapter_long_pressed(chap_num: int) -> void:
	if not _select_mode:
		_select_mode = true
		_selected_chapters.clear()
		_selected_chapters[chap_num] = true
		_last_selected_chapter = chap_num
		if _select_bar:
			_select_bar.visible = true
		if currently_reading:
			currently_reading.visible = false
		if _select_toggle_btn:
			_select_toggle_btn.tooltip_text = "Cancel selection"
			AppTheme.style_ghost_icon_button(_select_toggle_btn, true)
		_update_select_count()
		_refresh_all_chapter_buttons()
		return

	# Bi-directional shift/range select when already in select mode
	var anchor: int = _last_selected_chapter if _last_selected_chapter > 0 else chap_num
	var start_ch: int = mini(anchor, chap_num)
	var end_ch: int = maxi(anchor, chap_num)
	for ch in range(start_ch, end_ch + 1):
		var idx: int = ch - 1
		if idx >= 0 and idx < body.get_child_count():
			var btn := body.get_child(idx) as Button
			if btn and btn.visible:
				_selected_chapters[ch] = true
	_last_selected_chapter = chap_num
	_update_select_count()
	_refresh_all_chapter_buttons()

func _on_chapter_clicked(chap_num: int) -> void:
	if _select_mode:
		if _selected_chapters.has(chap_num):
			_selected_chapters.erase(chap_num)
		else:
			_selected_chapters[chap_num] = true
		_last_selected_chapter = chap_num
		_update_select_count()
		var idx: int = chap_num - 1
		if idx >= 0 and idx < body.get_child_count():
			var btn := body.get_child(idx) as Button
			if btn:
				_apply_chapter_button_style(btn, chap_num, _downloaded_set.has(chap_num))
		return
	_open_chapter(chap_num)

func _open_chapter(chap_num: int) -> void:
	if _select_mode or current_novel.is_empty():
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
		_update_save_button_visual(true)
		Globals.save_info()

func update_chapters(index, disabled: bool = true) -> void:
	var chap_num: int = index + 1
	if not disabled and not _downloaded_set.has(chap_num):
		_downloaded_set[chap_num] = true
		download_list.append(chap_num)
	if index >= 0 and index < body.get_child_count():
		var button = body.get_child(index) as Button
		_apply_chapter_button_style(button, chap_num, not disabled)
		Globals.save_info()

func update_max(new_max: int) -> void:
	var count: int = 0
	var old_max: int = max(body.get_child_count(), _pending_chapter_target)
	if old_max > new_max:
		_pending_chapter_target = mini(_pending_chapter_target, new_max)
		for i in body.get_children():
			if count >= new_max:
				body.remove_child(i)
				i.queue_free()
			count += 1
	elif old_max == new_max:
		return
	else:
		_pending_chapter_next = body.get_child_count()
		_pending_chapter_target = new_max
		if _pending_chapter_next < INITIAL_CHAPTER_BATCH:
			_load_next_chapter_batch(INITIAL_CHAPTER_BATCH - _pending_chapter_next)
	_update_chapters_header(new_max)

func send_post_request(novel: String, num: int) -> void:
	request_handeled = true
	var url = "https://novelextractor.vercel.app/extract_text"
	var json_data = {"novel": novel, "num": str(num)}
	var headers = ["Content-Type: application/json"]
	var err = http_request.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(json_data))
	if err != OK:
		push_error("HTTP request failed to start: %s" % err)

func send_update_request(novel: String) -> void:
	request_handeled = true
	var url = "https://novelextractor.vercel.app/update"
	var json_data = {"path": novel}
	updatetoggle.icon = ICON_SEARCH
	var headers = ["Content-Type: application/json"]
	var err = update_request.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(json_data))
	if err != OK:
		push_error("HTTP request failed to start: %s" % err)

func _on_HTTPRequest_request_completed(_result, response_code, _headers, jsonbody) -> void:
	if response_code == 200:
		var json = JSON.parse_string(jsonbody.get_string_from_utf8())
		if json and "text" in json:
			var result_text = json["text"]
			var num = download_queue.pop_front()
			Globals.novel_data.save_chapter_text(novel_data, num, result_text, current_novel)
			update_chapters(num - 1, false)
			if not download_queue.is_empty():
				send_post_request(current_novel, download_queue[0])
			else:
				request_handeled = false
			return
		else:
			push_error("Missing 'text' field in response.")
	else:
		push_error("HTTP Error %s" % response_code)
	request_handeled = false

func process_update_request(_result, response_code, _headers, jsonbody) -> void:
	if response_code == 200:
		var json = JSON.parse_string(jsonbody.get_string_from_utf8())
		updatetoggle.icon = ICON_REFRESH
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
	if Globals.novel_data.novels.has(current_novel):
		target_ch = Globals.novel_data.novels[current_novel].get_next_chapter_num()
	elif novel_data:
		target_ch = novel_data.get_next_chapter_num()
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

func interact_with_lib() -> void:
	if Globals.novel_data.novels.has(current_novel):
		Globals.novel_data.delete_info(current_novel)
		Globals.novel_data.novels.erase(current_novel)
		_update_save_button_visual(false)
	else:
		Globals.novel_data.novels[current_novel] = novel_data
		_update_save_button_visual(true)
	Globals.save_info()

func check_lib() -> void:
	_update_save_button_visual(Globals.novel_data.novels.has(current_novel))
	novel_data = NovelData.new()

func _download_chapters(id: int) -> void:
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
				_downloaded_set.clear()
				Globals.save_info()
				_refresh_all_chapter_buttons()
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
	if _select_mode:
		_exit_select_mode()
		return
	if cover_full_view and cover_full_view.visible:
		cover_full_view.hide()
		return
	if customdownloadpopuup and customdownloadpopuup.visible:
		customdownloadpopuup.hide()
		return
	on_prev_pressed()

func on_prev_pressed() -> void:
	super.on_prev_pressed()
	Globals.selected_novel = ""

func _on_updatetoggle_pressed() -> void:
	send_update_request(current_novel)
