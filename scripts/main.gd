extends Page

@onready var title_label: Label = %Label
@onready var view_mode_button: Button = %ViewModeButton
@onready var saved: HFlowContainer = %Saved
@onready var saved_list: VBoxContainer = %SavedList
@onready var library_search: LineEdit = %LibrarySearch
@onready var library_clear_button: Button = %LibraryClearButton
@onready var empty_label: Label = %EmptyLabel

const NOVEL_CONTAINER = preload("res://scene/custom_components/novel_container.tscn")
const ICON_COMPACT = preload("res://assets/svg/luxury/view_compact.svg")
const ICON_GRID = preload("res://assets/svg/luxury/view_grid.svg")
const ICON_LIST = preload("res://assets/svg/luxury/view_list.svg")
const VIEW_CYCLE := ["compact", "grid", "list"]

var search_query: String = ""

func _ready() -> void:
	super._ready()
	_apply_theme()
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_on_theme_changed)
	_reload()

func _on_theme_changed() -> void:
	_apply_theme()
	_reload()

func _apply_theme() -> void:
	AppTheme.style_editorial_header(title_label, 25)
	AppTheme.style_ghost_icon_button(view_mode_button, true)
	AppTheme.style_ghost_icon_button(library_clear_button, false)
	if empty_label:
		empty_label.add_theme_color_override("font_color", AppTheme.color("muted"))
	_update_view_mode_icon()

func _update_view_mode_icon() -> void:
	if view_mode_button == null:
		return
	var mode: String = Globals.get_library_view_mode()
	match mode:
		"grid":
			view_mode_button.icon = ICON_GRID
			view_mode_button.tooltip_text = "View: Poster Grid"
		"list":
			view_mode_button.icon = ICON_LIST
			view_mode_button.tooltip_text = "View: List"
		_:
			view_mode_button.icon = ICON_COMPACT
			view_mode_button.tooltip_text = "View: Compact"

func _on_view_mode_button_pressed() -> void:
	var cur: String = Globals.get_library_view_mode()
	var idx: int = VIEW_CYCLE.find(cur)
	var next_mode: String = VIEW_CYCLE[(idx + 1) % VIEW_CYCLE.size()]
	Globals.set_library_view_mode(next_mode)
	_update_view_mode_icon()
	_reload()

func _matches_query(novel_key: String, novel: NovelData, query: String) -> bool:
	if query.is_empty():
		return true
	var q: String = query.to_lower()
	if novel.name.to_lower().contains(q):
		return true
	if novel.author.to_lower().contains(q):
		return true
	if novel_key.to_lower().contains(q):
		return true
	return false

func _reload() -> void:
	for child in saved.get_children():
		saved.remove_child(child)
		child.queue_free()
	for child in saved_list.get_children():
		saved_list.remove_child(child)
		child.queue_free()

	var mode: String = Globals.get_library_view_mode()
	var is_list: bool = (mode == "list")
	saved.visible = not is_list
	saved_list.visible = is_list
	@warning_ignore("incompatible_ternary")
	var target_container: Container = saved_list if is_list else saved

	var total_novels: int = Globals.novel_data.novels.size()
	var shown_count: int = 0
	var trimmed_query: String = search_query.strip_edges()

	for novel_key in Globals.novel_data.novels.keys():
		var novel: NovelData = Globals.novel_data.novels[novel_key]
		if not _matches_query(novel_key, novel, trimmed_query):
			continue
		var novel_container: NovelContainer = NOVEL_CONTAINER.instantiate()
		target_container.add_child(novel_container)
		novel_container.set_view_mode(mode)
		novel_container.set_info(novel.name, novel.author)
		novel_container.set_reading_metrics(novel.get_unread_count(), novel.get_read_percentage())
		novel_container.get_image_from_url("", Globals.novel_data.load_image(novel))
		novel_container.pressed.connect(
			func():
				Globals.selected_novel = novel_key
				self.on_next_pressed()
		)
		shown_count += 1

	if empty_label:
		if shown_count == 0:
			empty_label.visible = true
			if total_novels == 0:
				empty_label.text = "Your library is empty"
			else:
				empty_label.text = "No novels match '%s'" % trimmed_query
		else:
			empty_label.visible = false

func _on_library_search_text_changed(new_text: String) -> void:
	search_query = new_text
	if library_clear_button:
		library_clear_button.visible = not new_text.is_empty()
	_reload()

func _on_library_clear_button_pressed() -> void:
	if library_search:
		library_search.text = ""
	search_query = ""
	if library_clear_button:
		library_clear_button.visible = false
	_reload()

func _on_tab_container_tab_changed(tab: int) -> void:
	if tab == get_index():
		_reload()
