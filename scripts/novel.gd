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
@onready var novel_data: NovelData = NovelData.new()
@onready var downloadbutton: MenuButton = %downloadbutton
@onready var customdownloadpopuup: PopupPanel = %customdownloadpopuup
@onready var update_request: HTTPRequest = %updateRequest

@export var not_main: bool = false

var download_queue: Array[int] = []
var download_list: Array = []
var current_novel: String
var request_handeled: bool = false

# Tachiyomi Multi-Select state
var _select_mode: bool = false
var _selected_chapters: Dictionary = {} # int -> true
var _last_selected_chapter: int = -1
var _cover_opened_ms: int = 0
var _select_toggle_btn: Button = null
var _select_bar: PanelContainer = null
var _select_count_label: Label = null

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
const ICON_PLAY = preload("res://assets/svg/luxury/play_thin.svg")
const ICON_BACK = preload("res://assets/svg/luxury/back_chevron.svg")
const CHEVRON_UP = preload("res://assets/svg/chevron-up.svg")
const CHEVRON_DOWN = preload("res://assets/svg/chevron-down.svg")

func _ready() -> void:
	super._ready()
	http_request.request_completed.connect(_on_HTTPRequest_request_completed)
	update_request.request_completed.connect(process_update_request)
	_setup_select_ui()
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

	# Prominent Tachiyomi cover size (118x170) inside 9px rounded clip container + hero spacing
	if novel_cover:
		novel_cover.custom_minimum_size = Vector2(118, 170)
		novel_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if novel_cover.get_parent() is HBoxContainer:
			var hero := novel_cover.get_parent() as HBoxContainer
			hero.add_theme_constant_override("separation", 14)
			var cover_idx: int = novel_cover.get_index()
			var clip_panel := PanelContainer.new()
			clip_panel.name = "CoverClip"
			clip_panel.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
			clip_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			clip_panel.add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface"], 9, 0.0, 0.0))
			hero.add_child(clip_panel)
			hero.move_child(clip_panel, cover_idx)
			novel_cover.reparent(clip_panel, false)
		elif novel_cover.get_parent() is PanelContainer:
			(novel_cover.get_parent() as PanelContainer).add_theme_stylebox_override("panel", AppTheme.make_flat(p["surface"], 9, 0.0, 0.0))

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

	# Hide legacy red bottom-right play button so only our clean "Ch. X" FAB is shown
	var legacy_play := get_node_or_null("MarginContainer/Novel/Control/play")
	if legacy_play:
		legacy_play.visible = false
	var legacy_play_wrap := get_node_or_null("MarginContainer/Novel/Control")
	if legacy_play_wrap:
		legacy_play_wrap.visible = false

	# Anchor currently_reading as an auto-sizing Tachiyomi bottom-right floating FAB ("▶ Ch. 1096")
	if currently_reading:
		if currently_reading.get_parent() != self:
			currently_reading.reparent(self, false)
		currently_reading.clip_text = false
		currently_reading.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		currently_reading.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		currently_reading.grow_vertical = Control.GROW_DIRECTION_BEGIN
		currently_reading.offset_left = -18.0
		currently_reading.offset_top = -64.0
		currently_reading.offset_right = -18.0
		currently_reading.offset_bottom = -18.0
		currently_reading.size = Vector2.ZERO
		currently_reading.z_index = 15
		currently_reading.custom_minimum_size = Vector2(96, 46)
		currently_reading.icon = ICON_PLAY
		currently_reading.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		currently_reading.add_theme_constant_override("h_separation", 6)
		var fab_sb := AppTheme.make_flat(p["accent"], 22, 16.0, 10.0)
		fab_sb.shadow_color = Color(0, 0, 0, 0.35)
		fab_sb.shadow_size = 10
		fab_sb.shadow_offset = Vector2(0, 4)
		currently_reading.add_theme_stylebox_override("normal", fab_sb)
		currently_reading.add_theme_stylebox_override("hover", AppTheme.make_flat(p["accent"].lightened(0.08), 22, 16.0, 10.0))
		currently_reading.add_theme_stylebox_override("pressed", AppTheme.make_flat(p["accent"].darkened(0.08), 22, 16.0, 10.0))
		currently_reading.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		currently_reading.add_theme_color_override("font_color", p["accent_fg"])
		currently_reading.add_theme_color_override("font_hover_color", p["accent_fg"])
		currently_reading.add_theme_color_override("font_pressed_color", p["accent_fg"])
		currently_reading.add_theme_color_override("icon_normal_color", p["accent_fg"])
		currently_reading.add_theme_color_override("icon_hover_color", p["accent_fg"])
		currently_reading.add_theme_color_override("icon_pressed_color", p["accent_fg"])
		currently_reading.visible = not _select_mode

	if _select_toggle_btn:
		AppTheme.style_ghost_icon_button(_select_toggle_btn, _select_mode)
	if _select_bar:
		AppTheme.apply_glassmorphic(_select_bar, 24.0, 12.0, 8.0)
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

func _setup_select_ui() -> void:
	# Icon-only Select button beside the filter button in the Chapters header row
	if filterbutton and filterbutton.get_parent() and _select_toggle_btn == null:
		_select_toggle_btn = Button.new()
		_select_toggle_btn.text = ""
		_select_toggle_btn.icon = ICON_SELECT
		_select_toggle_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_select_toggle_btn.tooltip_text = "Select chapters"
		_select_toggle_btn.focus_mode = Control.FOCUS_NONE
		_select_toggle_btn.custom_minimum_size = Vector2(40, 40)
		_select_toggle_btn.pressed.connect(_toggle_select_mode)
		filterbutton.get_parent().add_child(_select_toggle_btn)
		filterbutton.get_parent().move_child(_select_toggle_btn, filterbutton.get_index())

	# Floating Tachiyomi Multi-Select Action Bar at bottom (icons instead of text labels!)
	if _select_bar == null:
		_select_bar = PanelContainer.new()
		_select_bar.visible = false
		_select_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_select_bar.offset_left = 18.0
		_select_bar.offset_right = -18.0
		_select_bar.offset_top = -76.0
		_select_bar.offset_bottom = -14.0
		_select_bar.z_index = 20

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		_select_bar.add_child(row)

		_select_count_label = Label.new()
		_select_count_label.text = "0"
		_select_count_label.custom_minimum_size = Vector2(30, 0)
		_select_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_select_count_label.add_theme_font_size_override("font_size", 13)
		row.add_child(_select_count_label)

		var actions := [
			{"icon": ICON_SELECT, "tip": "Select all / clear", "cb": _on_select_all_pressed, "accent": false},
			{"icon": ICON_CHECK_DOUBLE, "tip": "Mark selected as read", "cb": _on_bulk_mark_read.bind(true), "accent": false},
			{"icon": ICON_UNREAD, "tip": "Mark selected as unread", "cb": _on_bulk_mark_read.bind(false), "accent": false},
			{"icon": ICON_DOWNLOAD, "tip": "Download selected", "cb": _on_bulk_download_pressed, "accent": true},
			{"icon": ICON_CLOSE, "tip": "Exit selection", "cb": _exit_select_mode, "accent": false},
		]
		for act in actions:
			var b := Button.new()
			b.icon = act["icon"]
			b.tooltip_text = str(act["tip"])
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.focus_mode = Control.FOCUS_NONE
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(42, 42)
			AppTheme.style_ghost_icon_button(b, bool(act["accent"]))
			b.pressed.connect(act["cb"])
			row.add_child(b)

		add_child(_select_bar)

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

func _on_select_all_pressed() -> void:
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
	if not is_temp and chapter not in download_list:
		download_list.append(chapter)
	var idx: int = chapter - 1
	if idx >= 0 and idx < body.get_child_count():
		var btn := body.get_child(idx) as Button
		if btn:
			_apply_chapter_button_style(btn, chapter, chapter in download_list)

func _set_novel_properties(propeties: Dictionary) -> void:
	for i in propeties.keys():
		novel_data.set(i, propeties[i])

func generate_content(nov_path: String, nov_name: String, chap_num: int, nov_desc: String = "") -> void:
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
	_update_next_chapter_cta()

func _update_next_chapter_cta() -> void:
	if currently_reading == null:
		return
	var next_ch: int = 1
	if Globals.novel_data.novels.has(current_novel):
		next_ch = Globals.novel_data.novels[current_novel].get_next_chapter_num()
	elif novel_data:
		next_ch = novel_data.get_next_chapter_num()
	currently_reading.text = "Ch. %d" % next_ch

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
		novel_status.text = status

func genrate_from_novel_url(novel_url) -> void:
	novel_data = Globals.novel_data.novels[novel_url]
	generate_content(novel_url, novel_data.name, novel_data.max_chapter_num, novel_data.desc)
	set_cover(Globals.novel_data.load_image(novel_data))
	set_author_and_status(novel_data.author, novel_data.status)

func _update_filter(id: int) -> void:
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

func _refresh_all_chapter_buttons() -> void:
	if body == null:
		return
	for i in range(body.get_child_count()):
		var btn := body.get_child(i) as Button
		if btn:
			var ch: int = i + 1
			_apply_chapter_button_style(btn, ch, ch in download_list)

func _apply_chapter_button_style(button: Button, chap_num: int, is_downloaded: bool) -> void:
	var p := AppTheme.get_palette()
	var is_read: bool = novel_data != null and novel_data.is_chapter_read(chap_num)
	var is_selected: bool = _select_mode and _selected_chapters.has(chap_num)

	button.text = "Chapter %d" % chap_num
	button.add_theme_font_size_override("font_size", 14)

	# Icons: double check = read, single check = downloaded, download arrow = not downloaded
	if is_read:
		button.icon = ICON_CHECK_DOUBLE
	elif is_downloaded:
		button.icon = ICON_CHECK_SINGLE
	else:
		button.icon = ICON_DOWNLOAD

	# Clean flat row with NO dividing lines
	var row_normal: StyleBox = AppTheme.make_flat(p["accent_soft"], 10, 12.0, 10.0) if is_selected else AppTheme.make_flat(Color(0, 0, 0, 0), 10, 12.0, 10.0)
	var row_hover := AppTheme.make_flat(p["surface"], 10, 12.0, 10.0)
	var row_pressed := AppTheme.make_flat(p["accent_soft"], 10, 12.0, 10.0)
	button.add_theme_stylebox_override("normal", row_normal)
	button.add_theme_stylebox_override("hover", row_hover)
	button.add_theme_stylebox_override("pressed", row_pressed)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	var text_col: Color = p["faint"] if is_read else p["fg"]
	var icon_col: Color = p["faint"] if is_read else (p["accent"] if is_downloaded else p["muted"])
	button.add_theme_color_override("font_color", text_col)
	button.add_theme_color_override("font_hover_color", p["fg"])
	button.add_theme_color_override("font_pressed_color", p["accent"])
	button.add_theme_color_override("icon_normal_color", icon_col)
	button.add_theme_color_override("icon_hover_color", p["fg"])
	button.add_theme_color_override("icon_pressed_color", p["accent"])
	button.modulate = Color.WHITE
	button.disabled = false

func create_chapters(key) -> void:
	var chap_num: int = key + 1
	var button := PassthroughButton.new()
	button.custom_minimum_size.y = 46
	button.focus_mode = Control.FOCUS_NONE
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func(): _on_chapter_clicked(chap_num))
	button.long_pressed.connect(func(): _on_chapter_long_pressed(chap_num))
	_apply_chapter_button_style(button, chap_num, chap_num in download_list)
	body.add_child(button)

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
				_apply_chapter_button_style(btn, chap_num, chap_num in download_list)
		if _selected_chapters.is_empty():
			_exit_select_mode()
		return
	_open_chapter(chap_num)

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
		_update_save_button_visual(true)
		Globals.save_info()

func update_chapters(index, disabled: bool = true) -> void:
	var chap_num: int = index + 1
	if not disabled and chap_num not in download_list:
		download_list.append(chap_num)
	if index >= 0 and index < body.get_child_count():
		var button = body.get_child(index) as Button
		_apply_chapter_button_style(button, chap_num, not disabled)
		Globals.save_info()

func update_max(new_max: int) -> void:
	var count: int = 0
	var old_max: int = body.get_child_count()
	if old_max > new_max:
		for i in body.get_children():
			if count >= new_max:
				body.remove_child(i)
			count += 1
	elif old_max == new_max:
		return
	else:
		for i in range(old_max, new_max):
			create_chapters(i)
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
