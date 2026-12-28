##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Master gameplay runner
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
class_name Game
extends Node

const DIALOG_CONTROLLER_SCENE: PackedScene = preload(
		"res://!project/build/design/scenes/overlays/dialog/dialog_controller.tscn"
)

const POINTS_VFX_SCENE: PackedScene = preload(
		"res://!project/build/design/vfx/points_vfx.tscn"
)

const TEXT_POPUP_SCENE: PackedScene = preload(
		"res://!project/build/design/scenes/overlays/popups/text_popup.tscn"
)

const GAME_SUMMARY_SCENE: PackedScene = preload(
		"res://!project/build/design/scenes/overlays/popups/game_summary.tscn"
)

const ROUND_TIMER_SCENE: PackedScene = preload(
		"res://!project/build/design/scenes/overlays/round_timer.tscn"
)

const DIALOG_SIZE: Vector2i = Vector2i(1200, 900)

@export_group("Gameplay")
#voting stop sounds play while true; false once the round timer ends
@export var stop_sounds: bool = true

#private vars
var _dialog_controller: DialogController = null
var _dialog_voter: Voter = null
#voting stop the open dialog belongs to
var _dialog_stop_name: String = ""
var _game_descriptor: GameDescriptor = null
var _popup: TextPopup = null
var _round_timer: Timer
var _round_timer_display: RoundTimerDisplay
#stations still to guide Initiate at, each the first time the room voter stops there
var _initiate_guide_stations: Array = Configs.ClassicalControllers["initiate_guide_stations"].duplicate()
#music loop the round plays right now
var _round_music: Globals.Music = Globals.Music.Round
#s of flawless voter bonus this round has gained
var _granted_bonus_time: float = 0.0
#voter whose answers decide the next flawless voter bonus
var _flawless_check_voter: Voter = null
#true while that voter has only best answers
var _is_voter_flawless: bool = true
#true on the learning difficulty: dialogues pause the round time, skipping costs none, flawless voters earn more and the challenge music stays off
var _is_learning: bool = false
#true when this game shows the intro popup and the button highlights, checked once when the game screen opens
var _is_intro_game: bool = false

#onready vars
@onready var stage: Stage = $Stage
@onready var progress_flow: ProgressFlow = $"Progress Flow"
@onready var dialog_layer: CanvasLayer = $"Dialog Layer"
@onready var controls: Controls = $Controls

# called when the node enters the scene tree for the first time.
func _ready() -> void:
	_game_descriptor = GameManager.get_game_descriptor()
	_is_learning = not _game_descriptor.is_challenge()
	_is_intro_game = _is_intro_scheduled()
	progress_flow.init(stage, _game_descriptor.get_controller_type())
	progress_flow.stop_button_pressed.connect(_on_stop_button_pressed)
	stage.dialogue_requested.connect(_open_dialogue)
	stage.room_voter_stopped.connect(_on_room_voter_stopped)

	controls.init(stage, _game_descriptor.get_controller_type(), DIALOG_SIZE.x)
	controls.buttons_moved.connect(_on_controls_buttons_moved)
	Signals.game_close_requested.connect(_on_game_close_requested)
	Signals.help_requested.connect(_on_help_requested)

	_round_timer_display = ROUND_TIMER_SCENE.instantiate() as RoundTimerDisplay
	dialog_layer.add_child(_round_timer_display)
	
	#the intro text opens only on the same games as the start screen's moving finger
	if _is_intro_game:
		_show_start_popup()
	else:
		_start_round()


func _show_start_popup() -> void:
	_open_text_popup()
	#### tentatively commented out
	#### _popup.set_text(GameManager.get_mission_descriptor().get_mission_description())
	_popup.finished.connect(_start_popup_closed)


func _start_popup_closed() -> void:
	_close_text_popup()
	_start_round()

#true when the start screen's pointing hand showed for this game, never on a replay; an unreadable record counts as the first game
func _is_intro_scheduled() -> bool:
	if GameManager.is_replay(): return false

	var start_record: ConfigFile = ConfigFile.new()
	if start_record.load(Configs.HandHint["plays_record"]) != OK: return true
	var game_start_count: int = int(start_record.get_value("plays", "game_start_count", 0))
	return StartScreen.is_game_scheduled(game_start_count, Configs.HandHint["play_numbers"])

#starts spawning voters and the round music
func _start_round() -> void:
	stage.start_spawning()
	#the round time counts from the first voter waiting in the queue
	stage.queue_count_updated.connect(_on_first_voter_queued, CONNECT_ONE_SHOT)
	_round_music = Globals.Music.Round
	SoundManager.play_jingle(Globals.Sound.RoundStart, _round_music)

#opens the intro text popup with on-screen controls hidden
func _open_text_popup() -> void:
	_popup = TEXT_POPUP_SCENE.instantiate() as TextPopup
	dialog_layer.add_child(_popup)
	_popup.init(_game_descriptor.get_controller_type())
	#on-screen controls stay hidden while the popup is open, whatever the controller type
	controls.hide()

#closes the intro text popup and shows on-screen controls again
func _close_text_popup() -> void:
	_popup.hide()
	_popup.queue_free()
	_popup = null
	controls.show()
	_set_game_frozen(false)

#freezes or resumes the whole game: round time, voter spawning and walking; the popup keeps running
func _set_game_frozen(is_frozen: bool) -> void:
	get_tree().paused = is_frozen
	if _popup:
		_popup.process_mode = Node.PROCESS_MODE_ALWAYS

#signal Signals.help_requested => toggles the intro text; the start popup is left alone
func _on_help_requested() -> void:
	if _popup == null:
		_open_text_popup()
		#clicks pass the popup's backdrop, so Help stays clickable to close it
		_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_popup.finished.connect(_close_text_popup)
		_set_game_frozen(true)
	elif _popup.finished.is_connected(_close_text_popup):
		_close_text_popup()

#signal Stage.queue_count_updated => the first voter stopped in the queue, the round timer starts
func _on_first_voter_queued(_count: int) -> void:
	_start_round_timer()
	if _is_intro_game:
		controls.show_guide_border()

#signal Stage.room_voter_stopped => the first stop at a guided station pulses Initiate
func _on_room_voter_stopped(station_number: int) -> void:
	if not _is_intro_game or not _initiate_guide_stations.has(station_number): return

	_initiate_guide_stations.erase(station_number)
	controls.show_initiate_guide_border()

#starts checking a voter's answers the first time its dialog opens
func _track_flawless_voter(voter: Voter) -> void:
	if voter == _flawless_check_voter: return

	_flawless_check_voter = voter
	_is_voter_flawless = true
	#a voter tracked again after another one keeps its earlier connection
	var exit_check: Callable = _on_voter_course_point_reached.bind(voter)
	if not voter.course_point_reached.is_connected(exit_check):
		voter.course_point_reached.connect(exit_check)

#signal Voter.course_point_reached => a voter leaving with only best answers grants the flawless voter bonus
func _on_voter_course_point_reached(point_name: StringName, voter: Voter) -> void:
	if point_name != &"Exit" or voter != _flawless_check_voter: return

	_flawless_check_voter = null
	if _is_voter_flawless:
		_grant_flawless_voter_bonus()

#adds the flawless voter bonus time to the round, until the bonus limit
func _grant_flawless_voter_bonus() -> void:
	if not _round_timer or _round_timer.is_stopped(): return

	var round_settings: Dictionary[String, Variant] = Configs.LearningRound if _is_learning else Configs.Round
	var bonus_time: float = minf(round_settings["flawless_voter_bonus"], round_settings["bonus_time_limit"] - _granted_bonus_time)
	if bonus_time <= 0.0: return

	_granted_bonus_time += bonus_time
	_round_timer.start(_round_timer.time_left + bonus_time)
	_show_bonus_time_popup(bonus_time)

#signal DialogController.lock_skipped => takes the skip penalty off the round timer, never on the learning difficulty
func _on_dialog_lock_skipped(round_penalty: float) -> void:
	if _is_learning or not _round_timer or _round_timer.is_stopped(): return

	#a penalty eating the rest of the round ends it on the next frame, as a regular timeout
	_round_timer.start(maxf(_round_timer.time_left - round_penalty, 0.01))
	_round_timer_display.explode_last_digit()

#bursts the bonus seconds into the round timer, the way the skip penalty bursts out of it
func _show_bonus_time_popup(bonus_time: float) -> void:
	_round_timer_display.implode_bonus_time("+%.0fs" % bonus_time)

#starts the one-shot timer that ends the run
func _start_round_timer() -> void:
	_round_timer = Timer.new()
	_round_timer.one_shot = true
	_round_timer.wait_time = Configs.Round.duration
	_round_timer.timeout.connect(_on_round_timer_timeout)
	add_child(_round_timer)
	_round_timer.start()
	_round_timer_display.set_round_timer(_round_timer)

#holds the round time still while a dialogue is open, learning difficulty only
func _set_round_timer_paused(is_paused: bool) -> void:
	if _is_learning and _round_timer:
		_round_timer.paused = is_paused

#signal Timer.timeout => the round is over, submit the score on the leaderboard
func _on_round_timer_timeout() -> void:
	#voters still walking the course no longer play their stop sounds over the round jingle and summary
	stop_sounds = false
	var round_jingle: Globals.Sound = Globals.Sound.RoundWin if _game_descriptor.get_points() > 0 else Globals.Sound.RoundLose
	SoundManager.play_jingle(round_jingle, Globals.Music.Summary)
	#a dialogue left open would still take answers under the summary
	if _dialog_controller != null:
		_on_dialog_finished()
	_show_game_summary()
	

func _show_game_summary() -> void:
	#the timer draws above everything, it would cover the summary
	_round_timer_display.hide()
	var summary_instance: GameSummary = GAME_SUMMARY_SCENE.instantiate()
	dialog_layer.add_child(summary_instance)
	summary_instance.set_choices(_game_descriptor.get_choice_history())
	summary_instance.continue_pressed.connect(GameManager.end_run)


#signal Signals.game_close_requested => quits the application
func _on_game_close_requested() -> void:
	get_tree().quit()

# called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	_update_round_music()
	_update_timer_paleness()

#turns the round timer pale while a voter walks behind it, never while a dialogue is open
func _update_timer_paleness() -> void:
	var is_voter_behind: bool = _dialog_controller == null and stage.is_voter_in_screen_area(_round_timer_display.get_plate_rect())
	_round_timer_display.set_voter_behind(is_voter_behind)

#switches the music while the round runs: challenge for its last seconds and while a timed dialogue is open, the round music otherwise and always on the learning difficulty
func _update_round_music() -> void:
	if not _round_timer or _round_timer.is_stopped(): return

	var is_timed_dialogue_open: bool = _dialog_controller != null and _game_descriptor.are_timers_enabled()
	var fitting_music: Globals.Music = Globals.Music.Round
	if not _is_learning and (_round_timer.time_left <= Configs.Round["challenge_time"] or is_timed_dialogue_open):
		fitting_music = Globals.Music.Challenge
	if fitting_music != _round_music:
		_round_music = fitting_music
		SoundManager.play_music(_round_music)

func _on_stop_button_pressed(stop_name: String, stop_index: int) -> void:
	if _dialog_controller != null:
		return

	var voter: Voter = stage.get_stopped_voter_at_stop(stop_index)
	if voter == null:
		return

	_open_dialogue(voter, stop_name)

#opens the voter's dialog for the stop it stands at, or lets it walk on when it has none there
func _open_dialogue(voter: Voter, stop_name: String) -> void:
	if _dialog_controller != null or not voter.is_awaiting_dialogue():
		return

	var dialog_id: String = voter.get_dialog_id(stop_name)
	if not DialoguesManager.has_dialogue(dialog_id):
		voter.leave_answered_stop()
		return

	_dialog_voter = voter
	_dialog_stop_name = stop_name
	_track_flawless_voter(voter)
	_dialog_controller = DIALOG_CONTROLLER_SCENE.instantiate() as DialogController
	#### commented out 7b64814055ee6b6eb9d15d2b811ccde201717f87
	#### _dialog_controller.initialize(dialog_path, DIALOG_SIZE)
	var dialog_color: Color = DialogColors.get_color(_dialog_voter.name)
	var staff_portrait: Texture2D = DialogPortraits.get_staff_portrait(stop_name)
	var voter_portrait: Texture2D = DialogPortraits.get_voter_portrait(voter.voter_factory_index)
	_dialog_controller.initialize(_game_descriptor, DialoguesManager.get_dialogue(dialog_id), dialog_color, DIALOG_SIZE, staff_portrait, voter_portrait)
	_sync_dialog_with_controls()
	_dialog_controller.finished.connect(_on_dialog_finished)
	_dialog_controller.choice_made.connect(_on_dialog_choice_made)
	_dialog_controller.lock_skipped.connect(_on_dialog_lock_skipped)
	dialog_layer.add_child(_dialog_controller)

	controls.set_dialog_open(true)
	stage.set_voter_control_enabled(false)
	_set_round_timer_paused(true)

	var voter_personality: String = _dialog_voter.get_personality()
	if Globals.DialogueMoodSounds.has(voter_personality):
		SoundManager.play_stinger(Globals.DialogueMoodSounds[voter_personality])

#moves the dim holes of an open dialog onto the buttons' new places and its speakers clear of them
func _on_controls_buttons_moved() -> void:
	if _dialog_controller and is_instance_valid(_dialog_controller):
		_sync_dialog_with_controls()

#leaves the buttons uncovered by the dialog dim and keeps the speaker name plates above them
func _sync_dialog_with_controls() -> void:
	_dialog_controller.set_spotlights(controls.get_button_spotlights())
	_dialog_controller.set_speakers_bottom_limit(controls.get_buttons_top() - Configs.ClassicalControllers["dialog_clearance"])

func _on_dialog_finished() -> void:
	var voter: Voter = _dialog_voter
	var controller: DialogController = _dialog_controller
	_dialog_voter = null
	_dialog_controller = null

	controls.set_dialog_open(false)
	stage.set_voter_control_enabled(true)
	_set_round_timer_paused(false)

	if controller and is_instance_valid(controller):
		controller.queue_free()
	if voter and is_instance_valid(voter) and voter.is_stopping:
		voter.leave_answered_stop()

func _on_dialog_choice_made(dialog_descriptor: DialogDescriptor, choice_descriptor: DialogDescriptor.ChoiceDescriptor, answer_time: float, is_best_choice: bool) -> void:
	if not is_best_choice:
		_is_voter_flawless = false

	var actual_score := DialogScoreCalculator.calculate_score(choice_descriptor, answer_time)
	_game_descriptor.track_choice(_dialog_stop_name, dialog_descriptor, choice_descriptor, actual_score)
	var popup: Node = POINTS_VFX_SCENE.instantiate()
	dialog_layer.add_child(popup)  # or a dedicated "VFXLayer" node
	popup.global_position = _dialog_controller.global_position + _dialog_controller.size / 2
	var points_str: String = ("+" if actual_score >= 0.0 else "") + DialogScoreCalculator.format_points(actual_score)
	var points_color: Color = Color.GREEN
	var choice_stinger: Globals.Sound = Globals.Sound.ChoiceRight
	#only answers scoring zero or below count as wrong, as on the game summary
	if not choice_descriptor.is_correct():
		points_color = Color.RED
		choice_stinger = Globals.Sound.ChoiceWrong
	SoundManager.play_stinger(choice_stinger)
		
	popup.setup(points_str, points_color)
	popup.play()
