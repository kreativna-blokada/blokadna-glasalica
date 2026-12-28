class_name RoundTimerDisplay
extends Control

#s left when the rim and the digits turn amber, and when they turn red and the digits grow
const WARNING_TIME: float = 60.0
const DANGER_TIME: float = 30.0
#s left when the digits start to beat every second, before that every CALM_BEAT_PERIOD s from WARNING_TIME
const FINAL_BEAT_TIME: float = 10.0
const CALM_BEAT_PERIOD: float = 10.0

const DIGITS_COLOR: Color = Color("f3efe4")
const RIM_COLOR: Color = Color("ffd58a")
const WARNING_COLOR: Color = Color("f2b13c")
const DANGER_COLOR: Color = Color("e5533d")
const RIM_CASING_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const RIM_TRACK_COLOR: Color = Color(1.0, 1.0, 1.0, 0.2)

#px width of the burning line and of the dark casing around it
const RIM_WIDTH: float = 6.0
const RIM_CASING_WIDTH: float = 12.0
#px corner radius of the plate, the same as its background's
const PLATE_CORNER_RADIUS: float = 18.0
#points along each rounded corner of the rim
const RIM_CORNER_POINTS: int = 8
#share of the remaining way the rim covers per second, eases it after a bonus or a penalty
const RIM_EASE_SPEED: float = 7.0

#digits scale from DANGER_TIME on, and what a beat adds to it for a moment
const DANGER_DIGITS_SCALE: float = 1.15
const CALM_BEAT_SCALE: float = 0.09
const FINAL_BEAT_SCALE: float = 0.14
const BEAT_FADE_SPEED: float = 5.0

#opacity of the plate parts normally, and pale while a voter walks behind them
const BACKGROUND_OPACITY: float = 0.85
const PALE_BACKGROUND_OPACITY: float = 0.22
const PALE_RIM_OPACITY: float = 0.4
const PALE_DIGITS_OPACITY: float = 0.8
#opacity of the whole plate while the round time is paused
const PAUSED_OPACITY: float = 0.55
#s the plate takes to turn pale or dim, and back
const FADE_TIME: float = 0.3

#px between the plate and the bonus text about to slide in
const BONUS_START_GAP: float = 50.0
const EFFECT_OUTLINE_SIZE: int = 15

@onready var _plate: Control = $Plate
@onready var _background: Panel = $Plate/Background
@onready var _fuse_rim: Control = $Plate/FuseRim
@onready var _fuse_sparks: CPUParticles2D = $Plate/FuseRim/FuseSparks
@onready var _label: Label = $Plate/TimeLabel

var _round_timer: Timer
#### redraws on its own 1 s beat, out of step with the round timer, so the shown second lagged up to almost a second
####var _update_timer: Timer
#whole seconds the time text shows, redrawn the moment the round timer crosses into another one
var _shown_seconds_left: int = -1
#share of the round the rim shows as left, easing towards the real one
var _shown_time_share: float = 1.0
#closed line the rim follows, clockwise from the top centre, and its px length
var _rim_points: PackedVector2Array = []
var _rim_length: float = 0.0
#true while a voter walks behind the plate
var _is_voter_behind: bool = false
#0 for the normal plate, 1 for the fully pale one
var _pale_amount: float = 0.0

func _ready() -> void:
	####_update_timer = Timer.new()
	####_update_timer.wait_time = 1.0
	####_update_timer.timeout.connect(_update_display)
	####add_child(_update_timer)
	####_update_timer.start()
	_build_rim_points()
	_fuse_rim.draw.connect(_draw_fuse_rim)
	_label.pivot_offset = _plate.size / 2.0
	_update_display()
	_update_digits()

#redraws the time text as soon as the shown whole second changes, animates the rim, the digits and the opacity
func _process(delta: float) -> void:
	if _get_seconds_left() != _shown_seconds_left:
		_update_display()
	_update_digits()
	_update_opacity(delta)
	_update_fuse_rim(delta)

#screen area the plate covers
func get_plate_rect() -> Rect2:
	return _plate.get_global_rect()

#turns the plate pale while a voter walks behind it, so the voter stays visible
func set_voter_behind(is_voter_behind: bool) -> void:
	_is_voter_behind = is_voter_behind

#connects the display to the timer of the running round
func set_round_timer(timer: Timer) -> void:
	_round_timer = timer
	_update_display()

#the bonus text slides in from the left of the plate along the time and, reaching the end of the numbers, bursts into the new time, sparks closing in
func implode_bonus_time(bonus_text: String) -> void:
	#the time is wider while its digits are enlarged
	var char_width: float = _get_char_width() * _get_digits_scale()
	var time_text_width: float = char_width * _label.text.length()
	var plate_centre: Vector2 = _plate.position + _plate.size / 2.0

	var bonus_label: Label = _create_effect_label(bonus_text, Configs.BonusTime["text_color"])
	#ends with its last character over the last digit, starts just left of the plate
	var overlap_position: Vector2 = plate_centre + Vector2(time_text_width / 2.0 - bonus_label.size.x, -bonus_label.size.y / 2.0)
	bonus_label.position = Vector2(_plate.position.x - BONUS_START_GAP - bonus_label.size.x, overlap_position.y)
	bonus_label.modulate.a = 0.0
	var seconds_length: int = _label.text.length() - _label.text.find(":") - 1
	var seconds_centre: Vector2 = plate_centre + Vector2((time_text_width - char_width * seconds_length) / 2.0, 0.0)

	var slide_time: float = Configs.BonusTime["slide_time"]
	var burst_time: float = Configs.BonusTime["burst_time"]
	var implode_tween: Tween = bonus_label.create_tween()
	implode_tween.tween_property(bonus_label, "position", overlap_position, slide_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	implode_tween.parallel().tween_property(bonus_label, "modulate:a", 1.0, slide_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	implode_tween.tween_callback(_update_display)
	implode_tween.tween_callback(_converge_sparks.bind(seconds_centre))
	implode_tween.tween_property(bonus_label, "scale", Vector2.ONE * Configs.BonusTime["burst_end_scale"], burst_time).set_ease(Tween.EASE_IN)
	implode_tween.parallel().tween_property(bonus_label, "modulate:a", 0.0, burst_time).set_ease(Tween.EASE_IN)
	implode_tween.finished.connect(bonus_label.queue_free)

#shows the new time at once while the old last digit grows red and fades over it, bursting sparks
func explode_last_digit() -> void:
	var old_time_text: String = _label.text
	_update_display()

	var digit_label: Label = _create_effect_label(old_time_text.right(1), Configs.SkipPenalty["digit_color"])
	#the last digit sits further out while the time is enlarged
	var digit_offset: float = _get_char_width() * (old_time_text.length() - 1) / 2.0 * _label.scale.x
	digit_label.position = _plate.position + (_plate.size - digit_label.size) / 2.0 + Vector2(digit_offset, 0.0)
	digit_label.scale = _label.scale

	var explode_time: float = Configs.SkipPenalty["explode_time"]
	var explode_tween: Tween = digit_label.create_tween().set_parallel()
	explode_tween.tween_property(digit_label, "scale", _label.scale * Configs.SkipPenalty["digit_peak_scale"], explode_time).set_ease(Tween.EASE_OUT)
	explode_tween.tween_property(digit_label, "modulate:a", 0.0, explode_time).set_ease(Tween.EASE_IN)
	explode_tween.finished.connect(digit_label.queue_free)

	_burst_sparks(digit_label.position + digit_label.pivot_offset)

#adds an outlined text in the time's font over the plate, free of the plate's paleness, dimming and digit scale
func _create_effect_label(effect_text: String, text_color: Color) -> Label:
	var effect_label := Label.new()
	effect_label.text = effect_text
	effect_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effect_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	effect_label.add_theme_font_override("font", _label.get_theme_font("font"))
	effect_label.add_theme_font_size_override("font_size", _label.get_theme_font_size("font_size"))
	effect_label.add_theme_color_override("font_color", text_color)
	effect_label.add_theme_constant_override("outline_size", EFFECT_OUTLINE_SIZE)
	add_child(effect_label)

	effect_label.size = Vector2(_get_char_width() * effect_text.length(), _plate.size.y)
	effect_label.pivot_offset = effect_label.size / 2.0
	return effect_label

#px width of one character of the time at its normal scale, the same for all in the mono font
func _get_char_width() -> float:
	return _label.get_theme_font("font").get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, _label.get_theme_font_size("font_size")).x

#one-shot spark burst at the given point, freed once the sparks die
func _burst_sparks(burst_position: Vector2) -> void:
	var spark_fade := Gradient.new()
	spark_fade.set_color(0, Configs.SkipPenalty["digit_color"])
	spark_fade.set_color(1, Color(Configs.SkipPenalty["digit_color"], 0.0))

	var sparks := CPUParticles2D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = Configs.SkipPenalty["spark_count"]
	sparks.lifetime = Configs.SkipPenalty["explode_time"]
	sparks.spread = 180.0
	sparks.gravity = Vector2.ZERO
	sparks.initial_velocity_min = Configs.SkipPenalty["spark_speed"] / 2.0
	sparks.initial_velocity_max = Configs.SkipPenalty["spark_speed"]
	sparks.scale_amount_min = Configs.SkipPenalty["spark_size"]
	sparks.scale_amount_max = Configs.SkipPenalty["spark_size"]
	sparks.color_ramp = spark_fade
	sparks.finished.connect(sparks.queue_free)
	add_child(sparks)
	sparks.position = burst_position
	sparks.emitting = true

#one-shot sparks closing in from a ring onto the given point, freed once they arrive
func _converge_sparks(converge_position: Vector2) -> void:
	var spark_color: Color = Configs.BonusTime["text_color"]
	var spark_fade := Gradient.new()
	spark_fade.set_color(0, Color(spark_color, 0.0))
	spark_fade.set_color(1, spark_color)

	#from rest, this pull inward reaches the centre exactly as the sparks die
	var burst_time: float = Configs.BonusTime["burst_time"]
	var ring_radius: float = Configs.BonusTime["spark_ring_radius"]
	var inward_pull: float = -2.0 * ring_radius / (burst_time * burst_time)

	var sparks := CPUParticles2D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = Configs.BonusTime["spark_count"]
	sparks.lifetime = burst_time
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	sparks.emission_sphere_radius = ring_radius
	sparks.gravity = Vector2.ZERO
	sparks.initial_velocity_min = 0.0
	sparks.initial_velocity_max = 0.0
	sparks.radial_accel_min = inward_pull
	sparks.radial_accel_max = inward_pull
	sparks.scale_amount_min = Configs.BonusTime["spark_size"]
	sparks.scale_amount_max = Configs.BonusTime["spark_size"]
	sparks.color_ramp = spark_fade
	sparks.finished.connect(sparks.queue_free)
	add_child(sparks)
	sparks.position = converge_position
	sparks.emitting = true

#writes the whole seconds left as minutes and seconds
func _update_display() -> void:
	if not is_instance_valid(_label):
		return
	var seconds_left: int = _get_seconds_left()
	_shown_seconds_left = seconds_left
	var minutes: int = seconds_left / 60
	var seconds: int = seconds_left % 60
	_label.text = "%02d:%02d" % [minutes, seconds]

#colours the digits by the time left, enlarges them near the end and beats them
func _update_digits() -> void:
	_label.self_modulate = _get_time_color(DIGITS_COLOR)
	_label.scale = Vector2.ONE * (_get_digits_scale() + _get_beat_scale())

#scale of the digits without a beat, enlarged from DANGER_TIME on
func _get_digits_scale() -> float:
	return DANGER_DIGITS_SCALE if _get_time_left() <= DANGER_TIME else 1.0

#fades the plate towards pale while a voter is behind it, and towards dim while the round time is paused
func _update_opacity(delta: float) -> void:
	var fade_step: float = delta / FADE_TIME
	_pale_amount = move_toward(_pale_amount, 1.0 if _is_voter_behind else 0.0, fade_step)
	_background.modulate.a = lerpf(BACKGROUND_OPACITY, PALE_BACKGROUND_OPACITY, _pale_amount)
	_fuse_rim.modulate.a = lerpf(1.0, PALE_RIM_OPACITY, _pale_amount)
	_label.modulate.a = lerpf(1.0, PALE_DIGITS_OPACITY, _pale_amount)

	var plate_opacity: float = PAUSED_OPACITY if _is_time_paused() else 1.0
	_plate.modulate.a = move_toward(_plate.modulate.a, plate_opacity, fade_step * (1.0 - PAUSED_OPACITY))

#eases the rim to the time left and keeps the sparks at its burning end
func _update_fuse_rim(delta: float) -> void:
	var time_share: float = clampf(_get_time_left() / Configs.Round.duration, 0.0, 1.0)
	_shown_time_share = lerpf(_shown_time_share, time_share, 1.0 - exp(-RIM_EASE_SPEED * delta))
	_fuse_rim.queue_redraw()

	_fuse_sparks.position = _get_rim_part(1.0 - _shown_time_share)[0]
	_fuse_sparks.emitting = is_instance_valid(_round_timer) and not _round_timer.is_stopped() and not _round_timer.paused

#signal FuseRim.draw => draws the dark casing, the faint track and the part still to burn
func _draw_fuse_rim() -> void:
	_fuse_rim.draw_polyline(_rim_points, RIM_CASING_COLOR, RIM_CASING_WIDTH, true)
	_fuse_rim.draw_polyline(_rim_points, RIM_TRACK_COLOR, RIM_WIDTH, true)
	var unburnt_points: PackedVector2Array = _get_rim_part(1.0 - _shown_time_share)
	if unburnt_points.size() > 1:
		_fuse_rim.draw_polyline(unburnt_points, _get_time_color(RIM_COLOR), RIM_WIDTH, true)

#lays the rim along the rounded plate edge, inside it, so it never reaches over the dialogue box
func _build_rim_points() -> void:
	var rim_inset: float = RIM_CASING_WIDTH / 2.0
	var corner_radius: float = PLATE_CORNER_RADIUS - rim_inset
	var corner_centres: Rect2 = Rect2(Vector2.ZERO, _plate.size).grow(-PLATE_CORNER_RADIUS)
	var top_centre := Vector2(_plate.size.x / 2.0, rim_inset)

	_rim_points = [top_centre]
	var clockwise_corners: Array[Vector2] = [Vector2(corner_centres.end.x, corner_centres.position.y), corner_centres.end, Vector2(corner_centres.position.x, corner_centres.end.y), corner_centres.position]
	for corner_index in clockwise_corners.size():
		for point_index in RIM_CORNER_POINTS + 1:
			var corner_angle: float = (corner_index - 1 + float(point_index) / RIM_CORNER_POINTS) * PI / 2.0
			_rim_points.append(clockwise_corners[corner_index] + Vector2.from_angle(corner_angle) * corner_radius)
	_rim_points.append(top_centre)

	_rim_length = 0.0
	for point_index in range(1, _rim_points.size()):
		_rim_length += _rim_points[point_index - 1].distance_to(_rim_points[point_index])

#rim points from the given share of its length to its end, the first one is the burning end
func _get_rim_part(start_share: float) -> PackedVector2Array:
	var length_to_skip: float = start_share * _rim_length
	for point_index in range(1, _rim_points.size()):
		var segment_length: float = _rim_points[point_index - 1].distance_to(_rim_points[point_index])
		if length_to_skip < segment_length:
			var rim_part: PackedVector2Array = [_rim_points[point_index - 1].lerp(_rim_points[point_index], length_to_skip / segment_length)]
			rim_part.append_array(_rim_points.slice(point_index))
			return rim_part
		length_to_skip -= segment_length
	return [_rim_points[-1]]

#amber in the last minute, red in the last half of it, the given colour before
func _get_time_color(normal_color: Color) -> Color:
	var time_left: float = _get_time_left()
	if time_left <= DANGER_TIME: return DANGER_COLOR
	if time_left <= WARNING_TIME: return WARNING_COLOR
	return normal_color

#scale the current beat adds to the digits, highest as a beat starts, none while the time is paused
func _get_beat_scale() -> float:
	var time_left: float = _get_time_left()
	if time_left > WARNING_TIME or time_left <= 0.0 or _is_time_paused(): return 0.0

	var is_final: bool = time_left <= FINAL_BEAT_TIME
	var beat_period: float = 1.0 if is_final else CALM_BEAT_PERIOD
	var beat_age: float = beat_period - fmod(time_left, beat_period)
	return (FINAL_BEAT_SCALE if is_final else CALM_BEAT_SCALE) * exp(-beat_age * BEAT_FADE_SPEED)

#true while a dialogue holds the round time still on the learning difficulty
func _is_time_paused() -> bool:
	return is_instance_valid(_round_timer) and _round_timer.paused

#s left in the round, the full round before it starts
func _get_time_left() -> float:
	return _round_timer.time_left if is_instance_valid(_round_timer) else float(Configs.Round.duration)

#whole seconds left in the round, rounded up
func _get_seconds_left() -> int:
	return ceili(_get_time_left())
