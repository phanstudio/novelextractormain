extends Control

@onready var background: ColorRect = $Background
@onready var tab_container: TabContainer = $VBoxContainer/TopSafeArea/TabContainer
@onready var dock_panel: PanelContainer = $VBoxContainer/BottomSafeArea/DockPanel
@onready var tab_body: TabBody = $VBoxContainer/BottomSafeArea/DockPanel/TabBody
@onready var browse_page: Control = $VBoxContainer/TopSafeArea/TabContainer/Browse

var _tab_history: Array[int] = []
var _last_tab: int = 0
var _exit_dialog: ConfirmationDialog

func _ready() -> void:
	_last_tab = tab_container.current_tab
	tab_container.tab_changed.connect(_on_tab_changed)
	_apply_theme()
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_apply_theme)

	_exit_dialog = ConfirmationDialog.new()
	_exit_dialog.title = "Exit App"
	_exit_dialog.dialog_text = "Are you sure you want to exit Novelextractor?"
	_exit_dialog.ok_button_text = "Exit"
	_exit_dialog.confirmed.connect(_on_exit_confirmed)
	add_child(_exit_dialog)

func _apply_theme() -> void:
	if background:
		background.color = AppTheme.color("bg")
	if dock_panel:
		dock_panel.add_theme_stylebox_override("panel", AppTheme.make_glass(28, 8.0, 6.0))

func _on_tab_changed(new_tab: int) -> void:
	if new_tab != _last_tab:
		_tab_history.append(_last_tab)
		if _tab_history.size() > 20:
			_tab_history.pop_front()
		_last_tab = new_tab

func handle_back_request() -> void:
	if _exit_dialog and _exit_dialog.visible:
		_exit_dialog.hide()
		return

	# If Browse has its embedded Novel preview or loading overlay open, close it first.
	if browse_page and tab_container.current_tab == browse_page.get_index():
		var novel_overlay = browse_page.get("control")
		var loading_overlay = browse_page.get("novel_loading")
		if (novel_overlay and novel_overlay.visible) or (loading_overlay and loading_overlay.visible):
			if browse_page.has_method("_on_close_pressed"):
				browse_page._on_close_pressed()
			if loading_overlay:
				loading_overlay.hide()
			return

	# Navigate back through tab history.
	if not _tab_history.is_empty():
		var prev_tab: int = _tab_history.pop_back()
		_last_tab = prev_tab
		tab_body.set_current_tab(prev_tab)
		return

	# If not on Home (tab 0), go to Home before prompting to exit.
	if tab_container.current_tab != 0:
		_last_tab = 0
		tab_body.set_current_tab(0)
		return

	# On Home with no back history: confirm exit.
	_exit_dialog.popup_centered()

func _on_exit_confirmed() -> void:
	Globals.save_info()
	get_tree().quit()
