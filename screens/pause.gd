extends CanvasLayer

var _can_resume_with_menu: bool = false

func _ready() -> void:
	Main.set_paused(true)
	_enable_menu_resume.call_deferred()

func _exit_tree() -> void:
	Main.set_paused(false)

func _process(_delta: float) -> void:
	if _can_resume_with_menu and Input.is_action_just_pressed("menu"):
		if Router.history.size() > 0 and Router.history[Router.history.size() - 1].name == "pause":
			Router.go_back()

func _enable_menu_resume() -> void:
	_can_resume_with_menu = true

func _on_resume_button_pressed() -> void:
	Router.go_back()


func _on_settings_button_pressed() -> void:
	Router.navigate('settings')


func _on_quit_button_pressed() -> void:
	Main.set_paused(false)
	Router.navigate("/main_menu")


func _on_restart_button_pressed() -> void:
	Main.set_paused(false)
	Input.action_press('dev_reload')
	Input.action_release('dev_reload')
