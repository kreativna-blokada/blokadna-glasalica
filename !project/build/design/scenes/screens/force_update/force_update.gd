##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Full screen block shown while this app version is below the minimum one; only leads to the store
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
class_name ForceUpdateScreen
extends Control

#design size while the phone is held upright: the portrait panel fits with a margin on each side
const PORTRAIT_DESIGN_SIZE: Vector2i = Vector2i(1040, 1850)
#panel width and update button height while the phone is held upright, sized for the broken texts
const PORTRAIT_PANEL_WIDTH: float = 900.0
const PORTRAIT_UPDATE_BUTTON_HEIGHT: float = 180.0

#exported vars
@export_multiline var portrait_title_text: String
@export_multiline var portrait_message_text: String
@export_multiline var portrait_update_text: String

#private vars
var _landscape_design_size: Vector2i
var _landscape_aspect: Window.ContentScaleAspect
var _landscape_title_text: String
var _landscape_message_text: String
var _landscape_update_text: String
var _landscape_panel_width: float
var _landscape_update_button_height: float

#onready vars
@onready var _panel: PanelContainer = %Panel
@onready var _title_label: Label = %TitleLabel
@onready var _message_label: Label = %MessageLabel
@onready var _update_label: Label = %UpdateLabel
@onready var _update_button: Button = %UpdateButton

func _ready() -> void:
	_update_button.pressed.connect(_on_update_button_pressed)

	if DisplayServer.has_feature(DisplayServer.FEATURE_ORIENTATION):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)

	var window: Window = get_window()
	_landscape_design_size = window.content_scale_size
	_landscape_aspect = window.content_scale_aspect

	_landscape_title_text = _title_label.text
	_landscape_message_text = _message_label.text
	_landscape_update_text = _update_label.text
	_landscape_panel_width = _panel.custom_minimum_size.x
	_landscape_update_button_height = _update_button.custom_minimum_size.y

	window.size_changed.connect(_on_window_size_changed)
	_on_window_size_changed()

#signal Window.size_changed => switches the design size, texts and panel between portrait and landscape as the phone turns
func _on_window_size_changed() -> void:
	var window: Window = get_window()
	if window.size.x < window.size.y:
	####if true:
		window.content_scale_size = PORTRAIT_DESIGN_SIZE
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP_WIDTH
		_apply_layout(portrait_title_text, portrait_message_text, portrait_update_text, PORTRAIT_PANEL_WIDTH, PORTRAIT_UPDATE_BUTTON_HEIGHT)
	else:
		window.content_scale_size = _landscape_design_size
		window.content_scale_aspect = _landscape_aspect
		_apply_layout(_landscape_title_text, _landscape_message_text, _landscape_update_text, _landscape_panel_width, _landscape_update_button_height)

#sets the texts and sizes, then lets the panel grow back around its content from the screen centre
func _apply_layout(title_text: String, message_text: String, update_text: String, panel_width: float, update_button_height: float) -> void:
	_title_label.text = title_text
	_message_label.text = message_text
	_update_label.text = update_text
	_panel.custom_minimum_size.x = panel_width
	_update_button.custom_minimum_size.y = update_button_height

	_panel.offset_left = 0.0
	_panel.offset_top = 0.0
	_panel.offset_right = 0.0
	_panel.offset_bottom = 0.0

#signal Button.pressed => opens this platform's store page of the game
func _on_update_button_pressed() -> void:
	var store_url: String = Configs.ForceUpdate.ios_store_url if OS.has_feature("ios") else Configs.ForceUpdate.android_store_url
	var open_error: Error = OS.shell_open(store_url)
	if open_error != OK:
		push_warning("ForceUpdateScreen._on_update_button_pressed: cannot open %s (%s)" % [store_url, error_string(open_error)])
