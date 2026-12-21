##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Start screen provider; keeps the last valid notice and url saved on the device
#                  and refreshes them from GitHub on every start
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
extends Node

#the notice and the url under it, published through the dialogue branches
#released builds read the live one and debug builds the test one
const LIVE_START_SCREEN: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/dialogues-live/start_screen.json"
const TEST_START_SCREEN: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/dialogues-test/start_screen.json"
const DOWNLOAD_TIMEOUT: float = 10.0

const SAVED_START_SCREEN: String = "user://start_screen.json"

#font and sizes of StartNoticeLabel and StartNoticeUrl in start_screen.tscn, keep them the same
const START_NOTICE_FONT: Font = preload("res://!project/assets/fonts/LiberationSans-Bold.ttf")
const NOTICE_FONT_SIZE: int = 30
const URL_FONT_SIZE: int = 44
#px, width of StartNoticeBox on a 16:9 screen; a wider text would make the box grow off the screen
const START_NOTICE_WIDTH: float = 1000.0

#{notice, url} to show, empty while the start screen keeps its built-in values
var start_notice: Dictionary = {}

#CALLBACKS
# ██████╗ █████╗ ██╗     ██╗     ██████╗  █████╗  ██████╗██╗  ██╗███████╗
#██╔════╝██╔══██╗██║     ██║     ██╔══██╗██╔══██╗██╔════╝██║ ██╔╝██╔════╝
#██║     ███████║██║     ██║     ██████╔╝███████║██║     █████╔╝ ███████╗
#██║     ██╔══██║██║     ██║     ██╔══██╗██╔══██║██║     ██╔═██╗ ╚════██║
#╚██████╗██║  ██║███████╗███████╗██████╔╝██║  ██║╚██████╗██║  ██╗███████║
# ╚═════╝╚═╝  ╚═╝╚══════╝╚══════╝╚═════╝ ╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝╚══════╝

#takes the values saved at an earlier start, then asks GitHub for newer ones; web never shows the start notice
func _ready() -> void:
	if OS.has_feature("web"): return

	if FileAccess.file_exists(SAVED_START_SCREEN):
		start_notice = _parse_start_notice(FileAccess.get_file_as_string(SAVED_START_SCREEN))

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

#signal HTTPRequest.request_completed => uses, saves and reports valid changed values; a failure keeps the current ones
func _on_request_completed(_fetch_result: int, response_code: int, _server_headers: PackedStringArray, server_body: PackedByteArray) -> void:
	if response_code != HTTPClient.RESPONSE_OK: return

	var hosted_start_notice: Dictionary = _parse_start_notice(server_body.get_string_from_utf8())
	if hosted_start_notice.is_empty() or hosted_start_notice == start_notice: return

	start_notice = hosted_start_notice
	var saved_start_notice_file: FileAccess = FileAccess.open(SAVED_START_SCREEN, FileAccess.WRITE)
	if saved_start_notice_file: saved_start_notice_file.store_string(JSON.stringify(start_notice))
	Signals.start_notice_changed.emit()

#returns {notice, url}, or an empty dictionary if any of the values is not valid
func _parse_start_notice(start_notice_text: String) -> Dictionary:
	var parsed_start_notice: Variant = JSON.parse_string(start_notice_text)
	if not parsed_start_notice is Dictionary: return {}

	var notice: Variant = parsed_start_notice.get("notice")
	var url: Variant = parsed_start_notice.get("url")
	if not notice is String or not url is String: return {}
	if notice.strip_edges().is_empty() or not url.begins_with("https://"): return {}
	if not _is_fitting(notice, NOTICE_FONT_SIZE, 2) or not _is_fitting(url, URL_FONT_SIZE, 1): return {}
	return {"notice": notice, "url": url}

#checks whether the text fits the width of StartNoticeBox and the number of lines
func _is_fitting(shown_text: String, font_size: int, line_limit: int) -> bool:
	var text_size: Vector2 = START_NOTICE_FONT.get_multiline_string_size(shown_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	return text_size.x <= START_NOTICE_WIDTH and shown_text.count("\n") < line_limit
