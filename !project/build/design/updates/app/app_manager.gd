##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Force update check: blocks the game when the database asks for a newer app version
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
extends Node

#url of the database node holding the lowest app version allowed to play, e.g. "1.3.0"; made readable in database.rules.json
const MINIMUM_VERSION_URL_FORMAT: String = "%s/app/minimum_version.json"
#digits separated by dots, e.g. 1.3.0
const VERSION_PATTERN: String = "^\\d+(\\.\\d+)*$"
#launch screen kept over the paused start screen until the minimum version answers or Configs.ForceUpdate["launch_screen_wait"] passes
const LAUNCH_SCREEN_SCENE: PackedScene = preload("res://!project/build/design/updates/app/launch_screen.tscn")

#private vars
var _version_regex: RegEx = RegEx.create_from_string(VERSION_PATTERN)
var _launch_screen: CanvasLayer
#set once this app version is below the minimum, so the force update screen keeps following how the phone is held
var _is_force_update: bool = false

#CALLBACKS
# ██████╗ █████╗ ██╗     ██╗     ██████╗  █████╗  ██████╗██╗  ██╗███████╗
#██╔════╝██╔══██╗██║     ██║     ██╔══██╗██╔══██╗██╔════╝██║ ██╔╝██╔════╝
#██║     ███████║██║     ██║     ██████╔╝███████║██║     █████╔╝ ███████╗
#██║     ██╔══██║██║     ██║     ██╔══██╗██╔══██║██║     ██╔═██╗ ╚════██║
#╚██████╗██║  ██║███████╗███████╗██████╔╝██║  ██║╚██████╗██║  ██╗███████║
# ╚═════╝╚═╝  ╚═╝╚══════╝╚══════╝╚═════╝ ╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝╚══════╝

#web always serves the newest version, so only store builds ask for the minimum version
func _ready() -> void:
	if OS.has_feature("web") or not LeaderboardManager.is_enabled():
		_lock_landscape()
		return

	#the check keeps running while the game is paused behind the launch screen
	process_mode = Node.PROCESS_MODE_ALWAYS
	_launch_screen = LAUNCH_SCREEN_SCENE.instantiate()
	add_child(_launch_screen)
	get_tree().paused = true
	get_tree().create_timer(Configs.ForceUpdate["launch_screen_wait"], true).timeout.connect(_release_launch_screen)

	var minimum_version_request: HTTPRequest = HTTPRequest.new()
	minimum_version_request.timeout = Configs.ForceUpdate.request_timeout
	add_child(minimum_version_request)
	minimum_version_request.request_completed.connect(_on_minimum_version_request_completed.bind(minimum_version_request))

	var request_error: Error = minimum_version_request.request(MINIMUM_VERSION_URL_FORMAT % LeaderboardManager.get_database_endpoint())
	if request_error != OK:
		push_warning("AppManager._ready: request failed to start (%s)" % error_string(request_error))
		minimum_version_request.queue_free()
		_release_launch_screen()

#signal HTTPRequest.request_completed => once this app version is below the minimum, the force update screen replaces the start screen now or on its next opening;
#a failed request or a missing or invalid minimum version lets the player go on
func _on_minimum_version_request_completed(fetch_result: int, response_code: int, _server_headers: PackedStringArray, server_body: PackedByteArray, minimum_version_request: HTTPRequest) -> void:
	minimum_version_request.queue_free()
	#deferred, so a switch to the force update screen lands in the same frame and the start screen never shows
	_release_launch_screen.call_deferred()
	if fetch_result != HTTPRequest.RESULT_SUCCESS or response_code != HTTPClient.RESPONSE_OK:
		return

	var minimum_version: Variant = JSON.parse_string(server_body.get_string_from_utf8())
	if not minimum_version is String or _version_regex.search(minimum_version) == null:
		return
	if _is_app_version_at_least(minimum_version):
		return

	_is_force_update = true
	Signals.scene_switched.connect(_on_scene_switched)
	_on_scene_switched(ScreenManager.current_scene)

#signal Signals.scene_switched => replaces the start screen with the force update screen, so no run is cut short
func _on_scene_switched(switched_scene: Node) -> void:
	if switched_scene == null:
		return
	if switched_scene.scene_file_path != Globals.Scenes[Globals.Scene.Start]["path"]:
		return

	SoundManager.stop_music()
	ScreenManager.switch_scene(Globals.Scenes[Globals.Scene.ForceUpdate]["path"])

#signal SceneTreeTimer.timeout => removes the launch screen, unpauses the game and turns the screen to landscape unless an update is required; later calls do nothing
func _release_launch_screen() -> void:
	if _launch_screen == null:
		return

	_launch_screen.queue_free()
	_launch_screen = null
	get_tree().paused = false
	if not _is_force_update:
		_lock_landscape()

#FUNCTIONS
#███████╗██╗   ██╗███╗   ██╗ ██████╗████████╗██╗ ██████╗ ███╗   ██╗███████╗
#██╔════╝██║   ██║████╗  ██║██╔════╝╚══██╔══╝██║██╔═══██╗████╗  ██║██╔════╝
#█████╗  ██║   ██║██╔██╗ ██║██║        ██║   ██║██║   ██║██╔██╗ ██║███████╗
#██╔══╝  ██║   ██║██║╚██╗██║██║        ██║   ██║██║   ██║██║╚██╗██║╚════██║
#██║     ╚██████╔╝██║ ╚████║╚██████╗   ██║   ██║╚██████╔╝██║ ╚████║███████║
#╚═╝      ╚═════╝ ╚═╝  ╚═══╝ ╚═════╝   ╚═╝   ╚═╝ ╚═════╝ ╚═╝  ╚═══╝╚══════╝

#true once this app version is below the minimum, so no further round may start
func is_update_required() -> bool:
	return _is_force_update

#turns the screen to landscape for the game; the project allows any orientation so the launch screen and the force update screen follow the phone
func _lock_landscape() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_ORIENTATION):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)

#checks whether this app version (application/config/version) is at least the given one, e.g. "1.3.0"
func _is_app_version_at_least(required_version: String) -> bool:
	var app_version_parts: PackedStringArray = str(ProjectSettings.get_setting("application/config/version")).split(".")
	var required_version_parts: PackedStringArray = required_version.split(".")

	for part_index in maxi(app_version_parts.size(), required_version_parts.size()):
		var app_version_part: int = int(app_version_parts[part_index]) if part_index < app_version_parts.size() else 0
		var required_version_part: int = int(required_version_parts[part_index]) if part_index < required_version_parts.size() else 0
		if app_version_part != required_version_part:
			return app_version_part > required_version_part
	return true
