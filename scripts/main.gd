extends Page

@onready var saved: HFlowContainer = %Saved
@onready var library_search: LineEdit = %LibrarySearch
@onready var library_clear_button: Button = %LibraryClearButton
@onready var empty_label: Label = %EmptyLabel

const NOVEL_CONTAINER = preload("res://scene/custom_components/novel_container.tscn")
const NOVEL = preload("res://scene/Novel.tscn")

var tween: Tween
var search_query: String = ""

func _ready():
	super._ready()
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

func _reload():
	for child in saved.get_children():
		saved.remove_child(child)
		child.queue_free()

	var total_novels: int = Globals.novel_data.novels.size()
	var shown_count: int = 0
	var trimmed_query: String = search_query.strip_edges()

	for novel_key in Globals.novel_data.novels.keys():
		var novel: NovelData = Globals.novel_data.novels[novel_key]
		if not _matches_query(novel_key, novel, trimmed_query):
			continue
		var novel_container: NovelContainer = NOVEL_CONTAINER.instantiate()
		saved.add_child(novel_container)
		novel_container.set_info(novel.name)
		novel_container.set_progress(novel.get_progress_text())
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
