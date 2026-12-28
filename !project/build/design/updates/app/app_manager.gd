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
#launch screen kept over the paused start screen until the minimum version answers or Configs.ForceUpdate["launch_screen_wait"] passes, and the red hand was seen long enough
const LAUNCH_SCREEN_SCENE: PackedScene = preload("res://!project/build/design/updates/app/launch_screen.tscn")

#private vars
var _version_regex: RegEx = RegEx.create_from_string(VERSION_PATTERN)
var _launch_screen: CanvasLayer
#red hand on the launch screen, hidden until the phone's direction is known
var _launch_hand: TextureRect
#set once the minimum version answers or its wait passes
var _is_launch_wait_over: bool = false
#set once the red hand was visible for Configs.ForceUpdate["launch_hand_duration"]
var _is_launch_hand_seen: bool = false
#set once this app version is below the minimum, so no further round may start
var _is_force_update: bool = false
#radians the content is turned inside the landscape window to stand upright; kept while the phone lies flat
var _upright_angle: float = 0.0
#set by the first motion sensor reading that tells how the phone is held
var _is_upright_known: bool = false

#CALLBACKS
# ██████╗ █████╗ ██╗     ██╗     ██████╗  █████╗  ██████╗██╗  ██╗███████╗
#██╔════╝██╔══██╗██║     ██║     ██╔══██╗██╔══██╗██╔════╝██║ ██╔╝██╔════╝
#██║     ███████║██║     ██║     ██████╔╝███████║██║     █████╔╝ ███████╗
#██║     ██╔══██║██║     ██║     ██╔══██╗██╔══██║██║     ██╔═██╗ ╚════██║
#╚██████╗██║  ██║███████╗███████╗██████╔╝██║  ██║╚██████╗██║  ██╗███████║
# ╚═════╝╚═╝  ╚═╝╚══════╝╚══════╝╚═════╝ ╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝╚══════╝

#web always serves the newest version, so only store builds ask for the minimum version
func _ready() -> void:
	set_process(false)
	if OS.has_feature("web") or not LeaderboardManager.is_enabled():
		return

	#the check keeps running while the game is paused behind the launch screen
	process_mode = Node.PROCESS_MODE_ALWAYS
	_launch_screen = LAUNCH_SCREEN_SCENE.instantiate()
	add_child(_launch_screen)
	_launch_hand = _launch_screen.get_node("%LaunchImage")
	get_tree().paused = true
	set_process(true)

	get_tree().create_timer(Configs.ForceUpdate["launch_hand_wait"], true).timeout.connect(_show_launch_hand)
	get_tree().create_timer(Configs.ForceUpdate["launch_screen_wait"], true).timeout.connect(_end_launch_wait)

	var minimum_version_request: HTTPRequest = HTTPRequest.new()
	minimum_version_request.timeout = Configs.ForceUpdate.request_timeout
	add_child(minimum_version_request)
	minimum_version_request.request_completed.connect(_on_minimum_version_request_completed.bind(minimum_version_request))

	var request_error: Error = minimum_version_request.request(MINIMUM_VERSION_URL_FORMAT % LeaderboardManager.get_database_endpoint())
	if request_error != OK:
		push_warning("AppManager._ready: request failed to start (%s)" % error_string(request_error))
		minimum_version_request.queue_free()
		_end_launch_wait()

#keeps the red hand upright while the launch screen is open, and shows it once the motion sensor tells how the phone is held
func _process(_delta: float) -> void:
	_launch_hand.rotation = read_upright_angle()
	if _is_upright_known:
		_show_launch_hand()

#signal HTTPRequest.request_completed => once this app version is below the minimum, the force update screen replaces the start screen now or on its next opening;
#a failed request or a missing or invalid minimum version lets the player go on
func _on_minimum_version_request_completed(fetch_result: int, response_code: int, _server_headers: PackedStringArray, server_body: PackedByteArray, minimum_version_request: HTTPRequest) -> void:
	minimum_version_request.queue_free()
	#deferred, so a switch to the force update screen lands in the same frame and the start screen never shows
	_end_launch_wait.call_deferred()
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

#signal SceneTreeTimer.timeout => shows the red hand and starts counting how long it is visible; later calls do nothing
func _show_launch_hand() -> void:
	if _launch_screen == null or _launch_hand.visible:
		return

	_launch_hand.show()
	get_tree().create_timer(Configs.ForceUpdate["launch_hand_duration"], true).timeout.connect(_on_launch_hand_seen)

#signal SceneTreeTimer.timeout => the red hand was visible long enough
func _on_launch_hand_seen() -> void:
	_is_launch_hand_seen = true
	_release_launch_screen()

#signal SceneTreeTimer.timeout => the launch screen no longer waits for the minimum version
func _end_launch_wait() -> void:
	_is_launch_wait_over = true
	_release_launch_screen()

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

#gives the radians (steps of 90°) that turn content upright inside the always landscape window, from the motion sensor;
#a phone lying flat or without a reading keeps the last direction, landscape at launch
func read_upright_angle() -> float:
	#points to the ground, in screen axes with y up, on both Android and iOS
	var acceleration: Vector3 = Input.get_accelerometer()
	var screen_gravity: Vector2 = Vector2(acceleration.x, acceleration.y)
	if screen_gravity.length() < Configs.ForceUpdate["upright_gravity"]:
		return _upright_angle

	var held_angle: float = atan2(-screen_gravity.x, -screen_gravity.y)
	var turned_angle: float = absf(angle_difference(_upright_angle, held_angle))
	if not _is_upright_known or turned_angle > deg_to_rad(Configs.ForceUpdate["upright_turn_angle"]):
		_upright_angle = snappedf(held_angle, PI / 2.0)
	_is_upright_known = true
	return _upright_angle

#removes the launch screen and unpauses the game once the wait is over and the red hand was seen; later calls do nothing
func _release_launch_screen() -> void:
	if _launch_screen == null or not _is_launch_wait_over or not _is_launch_hand_seen:
		return

	set_process(false)
	_launch_screen.queue_free()
	_launch_screen = null
	_launch_hand = null
	get_tree().paused = false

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
