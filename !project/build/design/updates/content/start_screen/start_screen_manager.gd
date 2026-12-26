##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Start screen provider; keeps the last valid notice, url and themes that differ from the built-in ones
#                  saved on the device and refreshes them from GitHub on every start
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
extends Node

#the notice, the url under it and the themes, published through the start screen branches
#released builds read the live one and debug builds the test one
const LIVE_START_SCREEN: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/start-screen-live/start_screen.json"
const TEST_START_SCREEN: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/start-screen-test/start_screen.json"
const DOWNLOAD_TIMEOUT: float = 10.0

const SAVED_START_SCREEN: String = "user://start_screen.json"
#start screen texts bundled in the build, used while GitHub has the same ones
const BUILT_IN_START_SCREEN: String = "res://!project/dialogues/start_screen.json"

#font and sizes of StartNoticeLabel and StartNoticeUrl in start_screen.tscn, keep them the same
const START_NOTICE_FONT: Font = preload("res://!project/assets/fonts/LiberationSans-Bold.ttf")
const NOTICE_FONT_SIZE: int = 30
const URL_FONT_SIZE: int = 44
#px, width of StartNoticeBox on a 16:9 screen; a wider text would make the box grow off the screen
const START_NOTICE_WIDTH: float = 1000.0

#{notice, url} to show, empty while the start screen keeps its built-in values
var start_notice: Dictionary = {}
#{title, content} of each theme to show, in Literals.THEME_CAPTIONS order, empty if none is valid
var theme_notices: Array = []

#{notice, url, themes} bundled in the build and the ones shown now
var _built_in_start_screen: Dictionary = {}
var _shown_start_screen: Dictionary = {}

#CALLBACKS
# ██████╗ █████╗ ██╗     ██╗     ██████╗  █████╗  ██████╗██╗  ██╗███████╗
#██╔════╝██╔══██╗██║     ██║     ██╔══██╗██╔══██╗██╔════╝██║ ██╔╝██╔════╝
#██║     ███████║██║     ██║     ██████╔╝███████║██║     █████╔╝ ███████╗
#██║     ██╔══██║██║     ██║     ██╔══██╗██╔══██║██║     ██╔═██╗ ╚════██║
#╚██████╗██║  ██║███████╗███████╗██████╔╝██║  ██║╚██████╗██║  ██╗███████║
# ╚═════╝╚═╝  ╚═╝╚══════╝╚══════╝╚═════╝ ╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝╚══════╝

#takes the values saved at an earlier start or the built-in ones, then asks GitHub for newer ones; web keeps the built-in ones
func _ready() -> void:
	_built_in_start_screen = _parse_start_screen(FileAccess.get_file_as_string(BUILT_IN_START_SCREEN))
	if OS.has_feature("web"):
		_show_start_screen(_built_in_start_screen)
		return

	var saved_start_screen: Dictionary = {}
	if FileAccess.file_exists(SAVED_START_SCREEN):
		saved_start_screen = _parse_start_screen(FileAccess.get_file_as_string(SAVED_START_SCREEN))
	_show_start_screen(_built_in_start_screen if saved_start_screen.is_empty() else saved_start_screen)

	var start_notice_request: HTTPRequest = HTTPRequest.new()
	start_notice_request.timeout = DOWNLOAD_TIMEOUT
	add_child(start_notice_request)
	start_notice_request.request_completed.connect(_on_request_completed)
	start_notice_request.request(TEST_START_SCREEN if OS.is_debug_build() else LIVE_START_SCREEN)

#FUNCTIONS
#███████╗██╗   ██╗███╗   ██╗ ██████╗████████╗██╗ ██████╗ ███╗   ██╗███████╗
#██╔════╝██║   ██║████╗  ██║██╔════╝╚══██╔══╝██║██╔═══██╗████╗  ██║██╔════╝
#█████╗  ██║   ██║██╔██╗ ██║██║        ██║   ██║██║   ██║██╔██╗ ██║███████╗
#██╔══╝  ██║   ██║██║╚██╗██║██║        ██║   ██║██║   ██║██║╚██╗██║╚════██║
#██║     ╚██████╔╝██║ ╚████║╚██████╗   ██║   ██║╚██████╔╝██║ ╚████║███████║
#╚═╝      ╚═════╝ ╚═╝  ╚═══╝ ╚═════╝   ╚═╝   ╚═╝ ╚═════╝ ╚═╝  ╚═══╝╚══════╝

#signal HTTPRequest.request_completed => saves valid values that differ from the built-in ones, drops the saved ones when they match, reports a change; a failure keeps the current ones
func _on_request_completed(_fetch_result: int, response_code: int, _server_headers: PackedStringArray, server_body: PackedByteArray) -> void:
	if response_code != HTTPClient.RESPONSE_OK: return

	var hosted_start_screen: Dictionary = _parse_start_screen(server_body.get_string_from_utf8())
	if hosted_start_screen.is_empty(): return

	if hosted_start_screen == _built_in_start_screen:
		if FileAccess.file_exists(SAVED_START_SCREEN): DirAccess.remove_absolute(SAVED_START_SCREEN)
	else:
		var saved_start_screen_file: FileAccess = FileAccess.open(SAVED_START_SCREEN, FileAccess.WRITE)
		if saved_start_screen_file: saved_start_screen_file.store_string(JSON.stringify(hosted_start_screen))
	if hosted_start_screen == _shown_start_screen: return

	_show_start_screen(hosted_start_screen)
	Signals.start_notice_changed.emit()

#hands the notice, url and themes over to the start screen
func _show_start_screen(start_screen_texts: Dictionary) -> void:
	_shown_start_screen = start_screen_texts
	start_notice = {} if start_screen_texts.is_empty() else {"notice": start_screen_texts.notice, "url": start_screen_texts.url}
	theme_notices = start_screen_texts.get("themes", [])

#returns {notice, url, themes}, or an empty dictionary if any of the values is not valid
func _parse_start_screen(start_screen_text: String) -> Dictionary:
	var parsed_start_screen: Variant = JSON.parse_string(start_screen_text)
	if not parsed_start_screen is Dictionary: return {}

	var notice: Variant = parsed_start_screen.get("notice")
	var url: Variant = parsed_start_screen.get("url")
	if not notice is String or not url is String: return {}
	if notice.strip_edges().is_empty() or not url.begins_with("https://"): return {}
	if not _is_fitting(notice, NOTICE_FONT_SIZE, 2) or not _is_fitting(url, URL_FONT_SIZE, 1): return {}

	var themes: Variant = parsed_start_screen.get("themes")
	if not themes is Array or themes.size() != Literals.THEME_CAPTIONS.size(): return {}
	var theme_texts: Array = []
	for theme: Variant in themes:
		if not theme is Dictionary or not theme.get("title") is String or not theme.get("content") is String: return {}
		if theme.title.strip_edges().is_empty() or theme.content.strip_edges().is_empty(): return {}
		theme_texts.append({"title": theme.title, "content": theme.content})
	return {"notice": notice, "url": url, "themes": theme_texts}

#checks whether the text fits the width of StartNoticeBox and the number of lines
func _is_fitting(shown_text: String, font_size: int, line_limit: int) -> bool:
	var text_size: Vector2 = START_NOTICE_FONT.get_multiline_string_size(shown_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	return text_size.x <= START_NOTICE_WIDTH and shown_text.count("\n") < line_limit
