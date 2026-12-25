##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Round art update button, a jumbled 3 that assembles while the newest art downloads
#                  also assembles while a theme downloads before the game starts, a tap on it cancels that download
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
class_name ArtUpdateButton
extends Button

#tiles in one row and in one column
const _GRID_SIZE: int = 3
#row and column slides that jumble the 3, the update plays them back
const _SLIDE_COUNT: int = 8
#fewest tiles out of place once jumbled
const _MIN_MISPLACED_TILES: int = 8

#on pretends there is newer art: the 3 is there from the start and a tap plays the whole update; keep off outside testing
@export var is_testing: bool = false

#private vars
#tiles in each cell before every slide of the assembly, the last one is the whole 3
var _tile_layouts: Array[PackedInt32Array] = []
#slides of the assembly in order: x is 1 for a column and 0 for a row, y the row or column index, z the direction
var _assembly_slides: Array[Vector3i] = []
#share of the assembly and of the ring on screen
var _shown_progress: float = 0.0
#share the assembly moves toward
var _target_progress: float = 0.0
var _is_updating: bool = false
var _has_failed: bool = false
var _seam_fading_animation: Tween

#onready vars
@onready var puzzle_material: ShaderMaterial = (%PuzzleFace as ColorRect).material
@onready var rest_seam_opacity: float = Configs.ArtUpdate["seam_opacity"]

#CALLBACKS

#jumbles the 3 and shows it only if newer art already waits for the player or is downloading; art found later waits for the next start screen, so the menu is never swapped in front of the player
func _ready() -> void:
	visible = is_testing or ArtManager.is_art_offered() or ArtManager.is_updating()
	_jumble_tiles()
	puzzle_material.set_shader_parameter(&"seam_opacity", rest_seam_opacity)
	_show_progress(0.0)
	set_process(false)

	pressed.connect(_on_pressed)
	gui_input.connect(_on_gui_input)
	Signals.art_update_progressed.connect(_on_art_update_progressed)
	Signals.art_update_finished.connect(_on_art_update_finished)
	Signals.scene_switched.connect(_on_scene_switched)
	if ArtManager.is_updating(): _start_assembly()
	if not is_testing: ArtManager.check_art_silently()

#moves the assembly toward the downloaded share, never faster than the whole of it in Configs.ArtUpdate["assembly_duration"]
func _process(delta: float) -> void:
	_show_progress(move_toward(_shown_progress, _target_progress, delta / Configs.ArtUpdate["assembly_duration"]))
	if _shown_progress != _target_progress: return

	if _shown_progress == 1.0:
		_is_updating = false
		set_process(false)
		_fade_seams()
	elif _has_failed and _shown_progress > 0.0:
		#a failed update plays the assembly backwards
		_target_progress = 0.0
	elif _has_failed:
		_is_updating = false
		disabled = false
		set_process(false)
		hide()

#only the circle takes taps, not the corners around it
func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= minf(size.x, size.y) * 0.5

#signal Signals.scene_switched => shows the 3 if newer art was found before the player came back to a kept start screen, which does not run _ready again
func _on_scene_switched(switched_scene: Node) -> void:
	if switched_scene == owner and ArtManager.is_art_offered(): show()

#signal pressed => looks for newer art and downloads it
func _on_pressed() -> void:
	_start_assembly()
	if is_testing: _target_progress = 1.0
	else: ArtManager.update_art()

#signal gui_input => a tap cancels the theme download under way; the button takes no presses while it assembles, its gui_input still arrives
func _on_gui_input(event: InputEvent) -> void:
	var tap_event: InputEventMouseButton = event as InputEventMouseButton
	if tap_event and tap_event.pressed and tap_event.button_index == MOUSE_BUTTON_LEFT and ArtManager.is_theme_downloading():
		ArtManager.cancel_theme_download()
		accept_event()

#signal Signals.art_update_progressed => assembles as much of the 3 as there is art downloaded
func _on_art_update_progressed(downloaded_percent: int) -> void:
	if _is_updating: _target_progress = lerpf(Configs.ArtUpdate["check_share"], 1.0, downloaded_percent / 100.0)

#signal Signals.art_update_finished => finishes the 3 once that art is in use, jumbles it again after a failure; art found after a tap is downloaded right away
func _on_art_update_finished(update_result: Globals.ArtUpdate) -> void:
	if not _is_updating: return

	match update_result:
		Globals.ArtUpdate.Offered:
			ArtManager.update_art()
		Globals.ArtUpdate.Failed, Globals.ArtUpdate.Offline, Globals.ArtUpdate.Cancelled:
			#the tap is seen to do something even if the update fails at once
			_has_failed = true
			_target_progress = maxf(_shown_progress, Configs.ArtUpdate["check_share"])
		_:
			_target_progress = 1.0

#FUNCTIONS

#shows the 3 and puts it together while ArtManager downloads a theme; assembling before showing, so the start screen sees the update under way once the 3 appears
func show_theme_download() -> void:
	_start_assembly()
	show()

#starts putting the 3 together, no tap counts until it is done
func _start_assembly() -> void:
	disabled = true
	_is_updating = true
	_has_failed = false
	_target_progress = Configs.ArtUpdate["check_share"]
	set_process(true)

#fades the seams out, leaves the clean 3 on screen for a moment, then hides it
func _fade_seams() -> void:
	if _seam_fading_animation: _seam_fading_animation.kill()
	_seam_fading_animation = create_tween()
	_seam_fading_animation.tween_property(puzzle_material, ^"shader_parameter/seam_opacity", 0.0, Configs.ArtUpdate["seam_fade_duration"])
	_seam_fading_animation.tween_interval(Configs.ArtUpdate["whole_numeral_duration"])
	_seam_fading_animation.tween_callback(hide)

#slides random rows and columns of the whole 3 and keeps the way back, so the assembly always ends with the whole 3
func _jumble_tiles() -> void:
	var misplaced_count: int = 0
	while misplaced_count < _MIN_MISPLACED_TILES:
		var jumbled_tiles: PackedInt32Array = range(_GRID_SIZE * _GRID_SIZE)
		_tile_layouts = [jumbled_tiles]
		_assembly_slides = []
		for slide_index: int in _SLIDE_COUNT:
			#rows and columns take turns, so no slide undoes the one before it
			var jumbling_slide: Vector3i = Vector3i(slide_index % 2, randi_range(0, _GRID_SIZE - 1), [-1, 1].pick_random())
			jumbled_tiles = _slide_tiles(jumbled_tiles, jumbling_slide)
			_tile_layouts.push_front(jumbled_tiles)
			_assembly_slides.push_front(Vector3i(jumbling_slide.x, jumbling_slide.y, -jumbling_slide.z))

		misplaced_count = 0
		for cell_index: int in jumbled_tiles.size():
			if jumbled_tiles[cell_index] != cell_index: misplaced_count += 1

#returns the tiles after one row or column moved by one, the tile pushed out comes back on the other side
func _slide_tiles(current_tiles: PackedInt32Array, tile_slide: Vector3i) -> PackedInt32Array:
	var slid_tiles: PackedInt32Array = current_tiles.duplicate()
	for tile_step: int in _GRID_SIZE:
		var next_step: int = posmod(tile_step + tile_slide.z, _GRID_SIZE)
		if tile_slide.x == 1:
			slid_tiles[next_step * _GRID_SIZE + tile_slide.y] = current_tiles[tile_step * _GRID_SIZE + tile_slide.y]
		else:
			slid_tiles[tile_slide.y * _GRID_SIZE + next_step] = current_tiles[tile_slide.y * _GRID_SIZE + tile_step]
	return slid_tiles

#shows the ring and the tiles at the given share of the assembly
func _show_progress(progress_share: float) -> void:
	_shown_progress = progress_share
	var slide_progress: float = progress_share * _SLIDE_COUNT
	var slide_index: int = mini(int(slide_progress), _SLIDE_COUNT - 1)
	var current_slide: Vector3i = _assembly_slides[slide_index]

	puzzle_material.set_shader_parameter(&"progress", progress_share)
	puzzle_material.set_shader_parameter(&"cell_tiles", _tile_layouts[slide_index])
	puzzle_material.set_shader_parameter(&"is_column_sliding", current_slide.x == 1)
	puzzle_material.set_shader_parameter(&"slide_line", current_slide.y)
	puzzle_material.set_shader_parameter(&"slide_offset", current_slide.z * smoothstep(0.0, 1.0, slide_progress - slide_index))
