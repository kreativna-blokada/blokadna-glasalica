##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Art content provider; mounts the saved art pack before any art loads
#                  looks for a newer one on GitHub and downloads, checks and applies it on request
#                  themes 1-5 and 7-9 are not in store builds: each one downloads as its own pack the first time a game starts with it
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
extends Node

#branches holding only the published !project/update_art/ folder: the newest manifest and its pack, written by prod/update_art.gd
#released builds read the live one and debug builds the test one
const LIVE_ART_DIRECTORY: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/art-live/"
const TEST_ART_DIRECTORY: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/art-test/"
const MANIFEST_NAME: String = "art_manifest.json"
#the same manifest as it was when this build was exported; its art version is the version of the built-in art
const BUILTIN_MANIFEST: String = "res://!project/update_art/art_manifest.json"

const SAVED_MANIFEST: String = "user://art_manifest.json"
const UNCHECKED_MANIFEST: String = "user://art_manifest.tmp"
#filled with the art version, so a pack already mounted is never overwritten
const SAVED_PACK_FORMAT: String = "user://art_pack_%d.zip"
const SAVED_PACK_PATTERN: String = "art_pack_*.zip"
#pack downloaded so far, kept after a broken download so the next one only asks for the rest
const PARTIAL_PACK_FORMAT: String = "user://art_pack_%d.part"
const PARTIAL_PACK_PATTERN: String = "art_pack_*.part"
#most reads of the pack per frame, each up to 64 KB, so a fast download never holds up the game
const READS_PER_FRAME: int = 16
#longest time one frame adds to a stall, so coming back to the app is not taken for one
const STALL_FRAME_LIMIT: float = 0.25

#only textures below this folder can be replaced
const ART_DIRECTORY: String = "res://!project/art/"

#branches holding only the published !project/update_themes_art/ folder, a theme-N folder per theme with its manifest and pack, written by prod/update_art.gd --theme N
#released builds read the live one and debug builds the test one
const LIVE_THEMES_ART_DIRECTORY: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/themes-art-live/"
const TEST_THEMES_ART_DIRECTORY: String = "https://raw.githubusercontent.com/kreativna-blokada/blokadna-glasalica/themes-art-test/"
#filled with the theme number, 1-9: the theme's folder on the themes branches and on the device, and its art in the project
const THEME_FOLDER_FORMAT: String = "theme-%d/"
const SAVED_THEMES_DIRECTORY: String = "user://themes/"
const THEMED_ART_FORMAT: String = "res://!project/art/themes/theme-%d/"
const THEME_MANIFEST_NAME: String = "theme_art_manifest.json"
#filled with the art version of the theme's pack
const THEME_PACK_FORMAT: String = "theme_art_pack_%d.zip"
const THEME_PACK_PATTERN: String = "theme_art_pack_*.zip"
const THEME_PARTIAL_PACK_FORMAT: String = "theme_art_pack_%d.part"
const THEME_PARTIAL_PACK_PATTERN: String = "theme_art_pack_*.part"
#where every imported texture of a theme pack must be
const IMPORTED_DIRECTORY: String = "res://.godot/imported/"
#manifest request results that mean the device is offline
const OFFLINE_RESULTS: Array[HTTPRequest.Result] = [HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_TIMEOUT]

#how an art update ended, shown over any screen; it must not use textures from ART_DIRECTORY, as it loads before the saved pack is mounted
const NOTICE_SCENE: PackedScene = preload("res://!project/build/design/updates/content/art/art_update_notice.tscn")
#group of the start screen button, which shows the result itself while it is in sight
const UPDATE_BUTTON_GROUP: StringName = &"art_update_button"

#private vars
var _active_art_version: int = 0
var _is_updating: bool = false
#the check under way was not asked for by the player, so only newer art is reported
var _is_check_silent: bool = false
#the silent check runs once per game launch
var _is_silent_check_done: bool = false
#manifest of the newer art the player was told about and can now download, empty if none
var _offered_manifest: Dictionary = {}
#theme number => art version of its pack mounted since the game launched
var _mounted_theme_versions: Dictionary[int, int] = {}
var _is_theme_downloading: bool = false
#the player cancelled the theme download under way
var _is_theme_download_cancelled: bool = false
#manifest request of the theme download under way, null while none runs
var _theme_manifest_request: HTTPRequest = null

#CALLBACKS
# ██████╗ █████╗ ██╗     ██╗     ██████╗  █████╗  ██████╗██╗  ██╗███████╗
#██╔════╝██╔══██╗██║     ██║     ██╔══██╗██╔══██╗██╔════╝██║ ██╔╝██╔════╝
#██║     ███████║██║     ██║     ██████╔╝███████║██║     █████╔╝ ███████╗
#██║     ██╔══██║██║     ██║     ██╔══██╗██╔══██║██║     ██╔═██╗ ╚════██║
#╚██████╗██║  ██║███████╗███████╗██████╔╝██║  ██║╚██████╗██║  ██╗███████║
# ╚═════╝╚═╝  ╚═╝╚══════╝╚══════╝╚═════╝ ╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝╚══════╝

#mounts the saved pack here and not in _ready, as the next autoloads already load art while they are created
func _init() -> void:
	if OS.has_feature("web"):
		return

	#the download keeps running while a popup pauses the game
	process_mode = Node.PROCESS_MODE_ALWAYS
	_active_art_version = _read_manifest(BUILTIN_MANIFEST).get("art_version", 0)
	#in the editor a saved pack would hide the art being worked on, and prod/update_art.gd would pack the hidden one
	if not OS.has_feature("editor"):
		_mount_saved_pack()

#FUNCTIONS
#███████╗██╗   ██╗███╗   ██╗ ██████╗████████╗██╗ ██████╗ ███╗   ██╗███████╗
#██╔════╝██║   ██║████╗  ██║██╔════╝╚══██╔══╝██║██╔═══██╗████╗  ██║██╔════╝
#█████╗  ██║   ██║██╔██╗ ██║██║        ██║   ██║██║   ██║██╔██╗ ██║███████╗
#██╔══╝  ██║   ██║██║╚██╗██║██║        ██║   ██║██║   ██║██║╚██╗██║╚════██║
#██║     ╚██████╔╝██║ ╚████║╚██████╗   ██║   ██║╚██████╔╝██║ ╚████║███████║
#╚═╝      ╚═════╝ ╚═╝  ╚═══╝ ╚═════╝   ╚═╝   ╚═╝ ╚═════╝ ╚═╝  ╚═══╝╚══════╝

#checks whether an art update the player asked for is under way
func is_updating() -> bool:
	return _is_updating and not _is_check_silent

#checks whether the player was told about newer art that is not downloaded yet
func is_art_offered() -> bool:
	return not _offered_manifest.is_empty()

#looks for newer art and offers it, or downloads and applies the art already offered; then emits Signals.art_update_finished; while a silent check is under way its result is reported instead
func update_art() -> void:
	if _is_updating:
		_is_check_silent = false
		return

	_is_updating = true
	var chosen_manifest: Dictionary = _offered_manifest
	_offered_manifest = {}
	var update_result: Globals.ArtUpdate
	if chosen_manifest.is_empty():
		update_result = await _find_newest_art()
	else:
		update_result = await _apply_art(chosen_manifest)
	_finish_update(update_result)

#looks for newer art once per game launch without the player asking; reports no failure and shows no notice, unless the player taps the button meanwhile
func check_art_silently() -> void:
	if _is_silent_check_done or _is_updating or is_art_offered() or OS.has_feature("web"):
		return

	_is_silent_check_done = true
	_is_updating = true
	_is_check_silent = true
	var check_result: Globals.ArtUpdate = await _find_newest_art()
	#while a theme downloads the start screen button belongs to it; the offer shows on the next start screen
	if _is_check_silent and (check_result != Globals.ArtUpdate.Offered or _is_theme_downloading):
		_is_check_silent = false
		_is_updating = false
		return
	_finish_update(check_result)

#makes a saved theme pack loadable unless it is damaged or does not fit this build; returns whether the theme's pack is mounted; emits Signals.theme_art_mounted when it mounts it now
func mount_saved_theme_art(theme_number: int) -> bool:
	if _mounted_theme_versions.has(theme_number): return true
	if OS.has_feature("web") or OS.has_feature("editor"): return false

	var theme_directory: String = SAVED_THEMES_DIRECTORY + THEME_FOLDER_FORMAT % theme_number
	if not DirAccess.dir_exists_absolute(theme_directory): return false
	var saved_manifest: Dictionary = _read_manifest(theme_directory + THEME_MANIFEST_NAME)
	var saved_pack: String = ""
	if not saved_manifest.is_empty() and saved_manifest.godot_version == _get_godot_version() and _is_theme_manifest(saved_manifest, theme_number):
		saved_pack = theme_directory + THEME_PACK_FORMAT % saved_manifest.art_version

	for theme_file: String in DirAccess.get_files_at(theme_directory):
		if theme_file.match(THEME_PACK_PATTERN) and theme_file != saved_pack.get_file():
			_remove_file(theme_directory + theme_file)
		#a part of art no newer than the saved one is of no use any more
		elif theme_file.match(THEME_PARTIAL_PACK_PATTERN) and not saved_pack.is_empty() and theme_file.to_int() <= saved_manifest.art_version:
			_remove_file(theme_directory + theme_file)

	if saved_pack.is_empty() or not FileAccess.file_exists(saved_pack):
		_remove_file(theme_directory + THEME_MANIFEST_NAME)
		return false

	#the sizes were checked at download, only a store update since then can have changed the default textures
	var is_app_updated: bool = saved_manifest.get("app_version") != _get_app_version()
	if FileAccess.get_sha256(saved_pack) != saved_manifest.pack_sha256 or (is_app_updated and not _has_matching_theme_sizes(saved_manifest.textures, theme_number)):
		push_warning("ArtManager.mount_saved_theme_art: %s is damaged or does not fit this build, deleted" % saved_pack)
		_remove_file(saved_pack)
		_remove_file(theme_directory + THEME_MANIFEST_NAME)
		return false
	if is_app_updated:
		_save_manifest(saved_manifest, theme_directory + THEME_MANIFEST_NAME)

	if not ProjectSettings.load_resource_pack(saved_pack, false):
		push_warning("ArtManager.mount_saved_theme_art: cannot mount %s" % saved_pack)
		return false
	_mounted_theme_versions[theme_number] = saved_manifest.art_version
	Signals.theme_art_mounted.emit(theme_number)
	return true

#downloads, checks and mounts the newest pack of the theme; emits Signals.art_update_finished and returns Updated, Offline, Failed or Cancelled
func download_theme_art(theme_number: int) -> Globals.ArtUpdate:
	if _is_theme_downloading or OS.has_feature("web"):
		Signals.art_update_finished.emit(Globals.ArtUpdate.Failed)
		return Globals.ArtUpdate.Failed

	_is_theme_downloading = true
	_is_theme_download_cancelled = false
	var download_result: Globals.ArtUpdate = await _apply_theme_art(theme_number)
	if _is_theme_download_cancelled and download_result != Globals.ArtUpdate.Updated:
		download_result = Globals.ArtUpdate.Cancelled
	_is_theme_downloading = false
	Signals.art_update_finished.emit(download_result)
	return download_result

#stops the theme download under way; what is downloaded so far is kept, so the next download only asks for the rest
func cancel_theme_download() -> void:
	if not _is_theme_downloading: return

	_is_theme_download_cancelled = true
	#cancel_request does not report the end of the request on its own
	if _theme_manifest_request != null:
		_theme_manifest_request.cancel_request()
		_theme_manifest_request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())

#checks whether a theme download is under way
func is_theme_downloading() -> bool:
	return _is_theme_downloading

#shows over the current screen for a moment how a theme download that did not succeed ended
func show_theme_download_notice(download_result: Globals.ArtUpdate) -> void:
	if Literals.THEME_DOWNLOAD_CAPTIONS.has(download_result):
		_show_caption(Literals.THEME_DOWNLOAD_CAPTIONS[download_result])

#ends the update under way and reports its result
func _finish_update(update_result: Globals.ArtUpdate) -> void:
	_is_check_silent = false
	_is_updating = false
	Signals.art_update_finished.emit(update_result)
	if update_result != Globals.ArtUpdate.Offered:
		_show_notice(Literals.ART_UPDATE_CAPTIONS[update_result])

#asks for the newest art and offers it if it is newer and fits this build; nothing large is downloaded before the player agrees
func _find_newest_art() -> Globals.ArtUpdate:
	var manifest_response: Array = await _download(_get_hosted_directory() + MANIFEST_NAME, Configs.ArtUpdate["manifest_stall_timeout"])
	if not _is_download_complete(manifest_response):
		return Globals.ArtUpdate.Failed

	var manifest_body: PackedByteArray = manifest_response[3]
	var hosted_manifest: Dictionary = _parse_manifest(manifest_body.get_string_from_utf8())
	if hosted_manifest.is_empty():
		push_warning("ArtManager._find_newest_art: hosted manifest is invalid, ignored")
		return Globals.ArtUpdate.Failed
	if hosted_manifest.art_version <= _active_art_version:
		return Globals.ArtUpdate.Current

	#only the download of this art can be resumed, any other one is out of date
	_remove_partial_packs(hosted_manifest.art_version)
	var is_art_fitting: bool = hosted_manifest.godot_version == _get_godot_version()
	for replaced_texture: Dictionary in hosted_manifest.textures:
		if not is_art_fitting:
			break
		is_art_fitting = _has_matching_size(replaced_texture)
		#one per frame, as the silent check runs while the player uses the start screen
		await get_tree().process_frame
	if not is_art_fitting:
		push_warning("ArtManager._find_newest_art: art %d does not fit this build, ignored" % hosted_manifest.art_version)
		return Globals.ArtUpdate.Failed

	_offered_manifest = hosted_manifest
	return Globals.ArtUpdate.Offered

#asks for the theme's manifest, then downloads, checks, saves and mounts its pack; every check happens before mounting, as a mounted pack can not be unmounted
func _apply_theme_art(theme_number: int) -> Globals.ArtUpdate:
	var hosted_directory: String = _get_hosted_themes_directory() + THEME_FOLDER_FORMAT % theme_number
	var manifest_response: Array = await _download(hosted_directory + THEME_MANIFEST_NAME, Configs.ArtUpdate["manifest_stall_timeout"], true)
	if _is_theme_download_cancelled:
		return Globals.ArtUpdate.Cancelled
	if manifest_response.is_empty() or manifest_response[0] in OFFLINE_RESULTS:
		return Globals.ArtUpdate.Offline
	if not _is_download_complete(manifest_response):
		return Globals.ArtUpdate.Failed

	var manifest_body: PackedByteArray = manifest_response[3]
	var hosted_manifest: Dictionary = _parse_manifest(manifest_body.get_string_from_utf8())
	if hosted_manifest.is_empty() or not _is_theme_manifest(hosted_manifest, theme_number):
		push_warning("ArtManager._apply_theme_art: hosted manifest of theme %d is invalid, ignored" % theme_number)
		return Globals.ArtUpdate.Failed
	if hosted_manifest.godot_version != _get_godot_version() or not _has_matching_theme_sizes(hosted_manifest.textures, theme_number):
		push_warning("ArtManager._apply_theme_art: art %d of theme %d does not fit this build, ignored" % [hosted_manifest.art_version, theme_number])
		return Globals.ArtUpdate.Failed

	var theme_directory: String = SAVED_THEMES_DIRECTORY + THEME_FOLDER_FORMAT % theme_number
	DirAccess.make_dir_recursive_absolute(theme_directory)
	var partial_pack: String = theme_directory + THEME_PARTIAL_PACK_FORMAT % hosted_manifest.art_version
	#only the download of this art can be resumed, any other one is out of date
	for theme_file: String in DirAccess.get_files_at(theme_directory):
		if theme_file.match(THEME_PARTIAL_PACK_PATTERN) and theme_file != partial_pack.get_file():
			_remove_file(theme_directory + theme_file)
	if not await _download_pack(hosted_manifest, partial_pack, hosted_directory + hosted_manifest.pack_name, true):
		return Globals.ArtUpdate.Failed

	if not _has_only_theme_textures(partial_pack, hosted_manifest.textures):
		push_warning("ArtManager._apply_theme_art: pack of theme %d does not hold exactly the listed textures, ignored" % theme_number)
		_remove_file(partial_pack)
		return Globals.ArtUpdate.Failed

	#the manifest is saved before mounting, so art that would be lost at the next start is never shown
	var saved_pack: String = theme_directory + THEME_PACK_FORMAT % hosted_manifest.art_version
	var saved_manifest: String = theme_directory + THEME_MANIFEST_NAME
	if DirAccess.rename_absolute(partial_pack, saved_pack) != OK or not _save_manifest(hosted_manifest, saved_manifest):
		push_warning("ArtManager._apply_theme_art: cannot save art %d of theme %d" % [hosted_manifest.art_version, theme_number])
		_remove_file(partial_pack)
		_remove_file(saved_pack)
		_remove_file(saved_manifest)
		return Globals.ArtUpdate.Failed

	if not ProjectSettings.load_resource_pack(saved_pack, false):
		push_warning("ArtManager._apply_theme_art: cannot mount %s" % saved_pack)
		_remove_file(saved_pack)
		_remove_file(saved_manifest)
		return Globals.ArtUpdate.Failed

	for theme_file: String in DirAccess.get_files_at(theme_directory):
		if theme_file.match(THEME_PACK_PATTERN) and theme_file != saved_pack.get_file():
			_remove_file(theme_directory + theme_file)
	_mounted_theme_versions[theme_number] = hosted_manifest.art_version
	Signals.theme_art_mounted.emit(theme_number)
	return Globals.ArtUpdate.Updated

#downloads, checks and applies the art; every check happens before mounting, as a mounted pack can not be unmounted
func _apply_art(hosted_manifest: Dictionary) -> Globals.ArtUpdate:
	var partial_pack: String = PARTIAL_PACK_FORMAT % hosted_manifest.art_version
	if not await _download_pack(hosted_manifest, partial_pack):
		return Globals.ArtUpdate.Failed

	if not _has_only_textures(partial_pack, hosted_manifest.textures):
		push_warning("ArtManager._apply_art: pack does not hold exactly the listed textures, ignored")
		_remove_file(partial_pack)
		return Globals.ArtUpdate.Failed

	#the manifest is saved before mounting, so art that would be lost at the next start is never shown
	var saved_pack: String = SAVED_PACK_FORMAT % hosted_manifest.art_version
	var previous_manifest: Dictionary = _read_manifest(SAVED_MANIFEST)
	if DirAccess.rename_absolute(partial_pack, saved_pack) != OK or not _save_manifest(hosted_manifest):
		push_warning("ArtManager._apply_art: cannot save art %d" % hosted_manifest.art_version)
		_remove_file(partial_pack)
		_remove_file(saved_pack)
		return Globals.ArtUpdate.Failed

	if not ProjectSettings.load_resource_pack(saved_pack, true):
		push_warning("ArtManager._apply_art: cannot mount %s" % saved_pack)
		_remove_file(saved_pack)
		_remove_file(SAVED_MANIFEST)
		if not previous_manifest.is_empty():
			_save_manifest(previous_manifest)
		return Globals.ArtUpdate.Failed

	_active_art_version = hosted_manifest.art_version
	await _reload_textures(hosted_manifest.textures)
	return Globals.ArtUpdate.Updated

#mounts the pack of the saved manifest unless it is damaged, does not fit this build or the built-in art is as new; deletes every pack left unused, but keeps newer partial ones
func _mount_saved_pack() -> void:
	var saved_manifest: Dictionary = _read_manifest(SAVED_MANIFEST)
	var saved_pack: String = ""
	if not saved_manifest.is_empty() and saved_manifest.godot_version == _get_godot_version() and saved_manifest.art_version > _active_art_version:
		saved_pack = SAVED_PACK_FORMAT % saved_manifest.art_version

	for user_file: String in DirAccess.get_files_at("user://"):
		if user_file.match(SAVED_PACK_PATTERN) and user_file != saved_pack.get_file():
			_remove_file("user://" + user_file)
		elif user_file.match(PARTIAL_PACK_PATTERN) and user_file.to_int() <= _active_art_version:
			_remove_file("user://" + user_file)

	if saved_pack.is_empty() or not FileAccess.file_exists(saved_pack):
		_remove_file(SAVED_MANIFEST)
		return

	#the sizes were checked at download, only a store update since then can have changed the built-in textures
	var is_app_updated: bool = saved_manifest.get("app_version") != _get_app_version()
	if FileAccess.get_sha256(saved_pack) != saved_manifest.pack_sha256 or (is_app_updated and not _has_matching_sizes(saved_manifest.textures)):
		push_warning("ArtManager._mount_saved_pack: %s is damaged or does not fit this build, deleted" % saved_pack)
		_remove_file(saved_pack)
		_remove_file(SAVED_MANIFEST)
		return
	if is_app_updated:
		_save_manifest(saved_manifest)

	if not ProjectSettings.load_resource_pack(saved_pack, true):
		push_warning("ArtManager._mount_saved_pack: cannot mount %s" % saved_pack)
		_remove_file(SAVED_MANIFEST)
		return
	_active_art_version = saved_manifest.art_version

#deletes every partial pack except the one of the given art version
func _remove_partial_packs(kept_art_version: int) -> void:
	for user_file: String in DirAccess.get_files_at("user://"):
		if user_file.match(PARTIAL_PACK_PATTERN) and user_file != (PARTIAL_PACK_FORMAT % kept_art_version).get_file():
			_remove_file("user://" + user_file)

#replaces the listed textures already in memory, in place, so everything showing them changes; the others load from the pack once needed;
#one per frame, as the player may already be in a game
func _reload_textures(replaced_textures: Array) -> void:
	for replaced_texture: Dictionary in replaced_textures:
		if ResourceLoader.has_cached(replaced_texture.path):
			ResourceLoader.load(replaced_texture.path, "", ResourceLoader.CACHE_MODE_REPLACE)
			await get_tree().process_frame

#checks whether every listed texture exists in this build with the same dimensions
func _has_matching_sizes(replaced_textures: Array) -> bool:
	for replaced_texture: Dictionary in replaced_textures:
		if not _has_matching_size(replaced_texture):
			return false
	return true

#checks whether the listed texture exists in this build with the same dimensions
func _has_matching_size(replaced_texture: Dictionary) -> bool:
	if not ResourceLoader.exists(replaced_texture.path, "Texture2D"):
		return false
	var current_texture: Texture2D = load(replaced_texture.path) as Texture2D
	return current_texture != null and current_texture.get_size() == Vector2(replaced_texture.width, replaced_texture.height)

#checks whether every listed texture lies in the theme's art folder
func _is_theme_manifest(theme_manifest: Dictionary, theme_number: int) -> bool:
	for listed_texture: Dictionary in theme_manifest.textures:
		if not listed_texture.path.begins_with(THEMED_ART_FORMAT % theme_number) or not _is_plain_path(listed_texture.path):
			return false
	return not theme_manifest.textures.is_empty()

#checks whether the path names its file directly, without "..", so a listed file can never land outside its folder
func _is_plain_path(resource_path: String) -> bool:
	return not ".." in resource_path and resource_path.simplify_path() == resource_path

#checks whether every listed themed texture has the dimensions of the default texture it stands for, as themes are not in the build
func _has_matching_theme_sizes(themed_textures: Array, theme_number: int) -> bool:
	for themed_texture: Dictionary in themed_textures:
		var default_path: String = ART_DIRECTORY + themed_texture.path.trim_prefix(THEMED_ART_FORMAT % theme_number)
		if not _has_matching_size({"path": default_path, "width": themed_texture.width, "height": themed_texture.height}):
			return false
	return true

#checks whether the theme pack holds the import settings and the imported file of every listed texture and nothing else, so it can never replace scripts or scenes;
#the build has no import settings of themed textures, so they come with the pack, each pointing to one imported texture
func _has_only_theme_textures(pack_path: String, listed_textures: Array) -> bool:
	var pack_reader: ZIPReader = ZIPReader.new()
	if pack_reader.open(pack_path) != OK:
		return false

	var expected_files: PackedStringArray = []
	for listed_texture: Dictionary in listed_textures:
		var settings_file: String = listed_texture.path.trim_prefix("res://") + ".import"
		var import_settings: ConfigFile = ConfigFile.new()
		if not pack_reader.file_exists(settings_file) or import_settings.parse(pack_reader.read_file(settings_file).get_string_from_utf8()) != OK:
			pack_reader.close()
			return false
		var imported_path: String = import_settings.get_value("remap", "path", "")
		if import_settings.get_value("remap", "type", "") != "CompressedTexture2D" or not imported_path.begins_with(IMPORTED_DIRECTORY) or imported_path.get_extension() != "ctex" or not _is_plain_path(imported_path):
			pack_reader.close()
			return false
		expected_files.append(settings_file)
		expected_files.append(imported_path.trim_prefix("res://"))

	var packed_files: PackedStringArray = []
	for packed_path: String in pack_reader.get_files():
		#ZIPPacker also lists the folder the files are in
		if not packed_path.ends_with("/"):
			packed_files.append(packed_path)
	pack_reader.close()

	expected_files.sort()
	packed_files.sort()
	return packed_files == expected_files

#checks whether the pack holds the imported file of every listed texture and nothing else, so it can never replace scripts or scenes
func _has_only_textures(pack_path: String, listed_textures: Array) -> bool:
	var expected_files: PackedStringArray = []
	for listed_texture: Dictionary in listed_textures:
		#the import settings come from this build, a pack never brings its own
		var import_settings: ConfigFile = ConfigFile.new()
		if import_settings.load(listed_texture.path + ".import") != OK:
			return false
		var imported_path: String = import_settings.get_value("remap", "path", "")
		if imported_path.get_extension() != "ctex":
			return false
		expected_files.append(imported_path.trim_prefix("res://"))

	var pack_reader: ZIPReader = ZIPReader.new()
	if pack_reader.open(pack_path) != OK:
		return false
	var packed_files: PackedStringArray = []
	for packed_path: String in pack_reader.get_files():
		#ZIPPacker also lists the folder the files are in
		if not packed_path.ends_with("/"):
			packed_files.append(packed_path)
	pack_reader.close()

	expected_files.sort()
	packed_files.sort()
	return packed_files == expected_files

#downloads what the partial pack still lacks, from the art branch unless a pack url is given; returns whether it is whole now; a broken or cancelled download keeps its part for the next one
func _download_pack(hosted_manifest: Dictionary, partial_pack: String, pack_url: String = "", is_cancellable: bool = false) -> bool:
	var pack_bytes: int = hosted_manifest.pack_bytes
	if _get_file_size(partial_pack) < pack_bytes:
		var partial_file: FileAccess = FileAccess.open(partial_pack, FileAccess.READ_WRITE if FileAccess.file_exists(partial_pack) else FileAccess.WRITE)
		if partial_file == null:
			push_warning("ArtManager._download_pack: cannot write %s (%s)" % [partial_pack, error_string(FileAccess.get_open_error())])
			return false
		partial_file.seek_end()
		if pack_url.is_empty():
			pack_url = _get_hosted_directory() + hosted_manifest.pack_name
		var is_part_usable: bool = await _receive_pack(pack_url, partial_file, pack_bytes, is_cancellable)
		var received_bytes: int = partial_file.get_position()
		partial_file.close()
		#a full storage may only show once the file is closed; its part is not kept, it would hold on to the last free space
		if not is_part_usable or _get_file_size(partial_pack) != received_bytes:
			push_warning("ArtManager._download_pack: part of the pack is unusable or cannot be written, deleted")
			_remove_file(partial_pack)
			return false

	if _get_file_size(partial_pack) < pack_bytes:
		push_warning("ArtManager._download_pack: pack download is incomplete")
		return false
	if FileAccess.get_sha256(partial_pack) != hosted_manifest.pack_sha256:
		push_warning("ArtManager._download_pack: pack is damaged, deleted")
		_remove_file(partial_pack)
		return false
	return true

#adds the missing end of the pack to the opened file until it is whole, the connection breaks, no new data arrives for Configs.ArtUpdate["pack_stall_timeout"] or a cancellable download is cancelled; returns false if what the file holds is of no use;
#HTTPRequest can not do this, as it deletes the file of a broken download
func _receive_pack(pack_url: String, partial_file: FileAccess, pack_bytes: int, is_cancellable: bool = false) -> bool:
	var host_start: int = pack_url.find("://") + 3
	var path_start: int = pack_url.find("/", host_start)
	var pack_client: HTTPClient = HTTPClient.new()
	#without a port the scheme picks it and whether the connection is encrypted
	if host_start < 3 or path_start < 0 or pack_client.connect_to_host(pack_url.left(path_start)) != OK:
		push_warning("ArtManager._receive_pack: cannot connect to %s" % pack_url)
		return true

	var is_requested: bool = false
	var is_body_checked: bool = false
	var stalled_seconds: float = 0.0
	while partial_file.get_position() < pack_bytes and stalled_seconds < Configs.ArtUpdate["pack_stall_timeout"]:
		@warning_ignore("integer_division")
		Signals.art_update_progressed.emit(partial_file.get_position() * 100 / pack_bytes)
		await get_tree().process_frame
		stalled_seconds += minf(get_process_delta_time(), STALL_FRAME_LIMIT)
		pack_client.poll()
		if is_cancellable and _is_theme_download_cancelled:
			break

		var client_status: HTTPClient.Status = pack_client.get_status()
		if client_status in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING]:
			continue
		if client_status == HTTPClient.STATUS_CONNECTED and not is_requested:
			is_requested = true
			var request_headers: PackedStringArray = []
			if partial_file.get_position() > 0:
				request_headers.append("Range: bytes=%d-" % partial_file.get_position())
			if pack_client.request(HTTPClient.METHOD_GET, pack_url.substr(path_start), request_headers) != OK:
				break
			continue
		if not pack_client.has_response():
			break

		if not is_body_checked:
			is_body_checked = true
			var response_code: int = pack_client.get_response_code()
			#the hosted pack is shorter than the part, so the part can not belong to it
			if response_code == HTTPClient.RESPONSE_REQUESTED_RANGE_NOT_SATISFIABLE:
				return false
			if response_code == HTTPClient.RESPONSE_OK:
				#the server sends the whole pack, not only its missing end
				partial_file.resize(0)
				partial_file.seek(0)
			elif response_code != HTTPClient.RESPONSE_PARTIAL_CONTENT:
				push_warning("ArtManager._receive_pack: server answered %d" % response_code)
				break
		if client_status != HTTPClient.STATUS_BODY:
			break

		for read_index: int in READS_PER_FRAME:
			#the last read ends the body
			if pack_client.get_status() != HTTPClient.STATUS_BODY:
				break
			var pack_chunk: PackedByteArray = pack_client.read_response_body_chunk()
			if pack_chunk.is_empty():
				break
			stalled_seconds = 0.0
			if not partial_file.store_buffer(pack_chunk):
				pack_client.close()
				return false

	pack_client.close()
	return true

#requests the url and returns the HTTPRequest.request_completed arguments, or an empty array if the request can not start; gives up once no new data arrives for the given seconds; a theme manifest request can be cancelled
func _download(hosted_url: String, stall_timeout: float, is_theme_manifest: bool = false) -> Array:
	var art_request: HTTPRequest = HTTPRequest.new()
	add_child(art_request)
	if is_theme_manifest:
		_theme_manifest_request = art_request

	var server_response: Array = []
	var request_error: Error = art_request.request(hosted_url)
	if request_error == OK:
		var stall_timer: Timer = Timer.new()
		stall_timer.timeout.connect(_abort_stalled_download.bind(art_request))
		art_request.add_child(stall_timer)
		stall_timer.start(stall_timeout)
		server_response = await art_request.request_completed
	else:
		push_warning("ArtManager._download: request failed to start (%s)" % error_string(request_error))

	if is_theme_manifest:
		_theme_manifest_request = null
	art_request.queue_free()
	return server_response

#ends the request as timed out if no data arrived since the last check; each request keeps its own count, as a theme download can run beside the silent check
func _abort_stalled_download(art_request: HTTPRequest) -> void:
	var downloaded_bytes: int = art_request.get_downloaded_bytes()
	if downloaded_bytes > art_request.get_meta(&"last_downloaded_bytes", 0):
		art_request.set_meta(&"last_downloaded_bytes", downloaded_bytes)
		return

	#cancel_request does not report the end of the request on its own
	art_request.cancel_request()
	art_request.request_completed.emit(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray())

#checks whether the request_completed arguments describe a whole downloaded file
func _is_download_complete(server_response: Array) -> bool:
	return not server_response.is_empty() and server_response[0] == HTTPRequest.RESULT_SUCCESS and server_response[1] == HTTPClient.RESPONSE_OK

#returns the running Godot version the way the manifest states it, e.g. 4.8.0
func _get_godot_version() -> String:
	var version_info: Dictionary = Engine.get_version_info()
	return "%d.%d.%d" % [version_info.major, version_info.minor, version_info.patch]

#returns the manifest stored at the path, or an empty dictionary if it is missing or invalid
func _read_manifest(manifest_path: String) -> Dictionary:
	if not FileAccess.file_exists(manifest_path):
		return {}
	return _parse_manifest(FileAccess.get_file_as_string(manifest_path))

#returns {art_version, godot_version, pack_name, pack_bytes, pack_sha256, textures: [{path, width, height}]}, or an empty dictionary if the text is not a valid manifest
func _parse_manifest(manifest_text: String) -> Dictionary:
	var json_parser: JSON = JSON.new()
	if json_parser.parse(manifest_text) != OK or not json_parser.data is Dictionary:
		return {}

	var parsed_manifest: Dictionary = json_parser.data
	if not parsed_manifest.get("art_version") is float or not parsed_manifest.get("textures") is Array:
		return {}
	if not parsed_manifest.get("pack_bytes") is float or parsed_manifest.pack_bytes < 1:
		return {}
	for text_field: String in ["godot_version", "pack_name", "pack_sha256"]:
		if not parsed_manifest.get(text_field) is String:
			return {}
	for listed_texture: Variant in parsed_manifest.textures:
		if not listed_texture is Dictionary or not listed_texture.get("path") is String:
			return {}
		if not listed_texture.path.begins_with(ART_DIRECTORY) or not listed_texture.get("width") is float or not listed_texture.get("height") is float:
			return {}

	parsed_manifest.art_version = int(parsed_manifest.art_version)
	parsed_manifest.pack_bytes = int(parsed_manifest.pack_bytes)
	return parsed_manifest

#returns the online folder this build takes its art from
func _get_hosted_directory() -> String:
	return TEST_ART_DIRECTORY if OS.is_debug_build() else LIVE_ART_DIRECTORY

#returns the online folder this build takes the themes' art from
func _get_hosted_themes_directory() -> String:
	return TEST_THEMES_ART_DIRECTORY if OS.is_debug_build() else LIVE_THEMES_ART_DIRECTORY

#returns this app version, e.g. 1.2.1
func _get_app_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version"))

#writes the manifest of the pack in use, to the art manifest unless a theme's is given, with the app version it was checked against, so the next start mounts it again; returns false and keeps the manifest saved before if it can not be written whole
func _save_manifest(checked_manifest: Dictionary, saved_manifest: String = SAVED_MANIFEST) -> bool:
	checked_manifest["app_version"] = _get_app_version()
	var manifest_text: String = JSON.stringify(checked_manifest)
	var unchecked_manifest: String = UNCHECKED_MANIFEST if saved_manifest == SAVED_MANIFEST else saved_manifest.get_basename() + ".tmp"
	var unchecked_manifest_file: FileAccess = FileAccess.open(unchecked_manifest, FileAccess.WRITE)
	if unchecked_manifest_file == null:
		push_warning("ArtManager._save_manifest: cannot write %s (%s)" % [unchecked_manifest, error_string(FileAccess.get_open_error())])
		return false
	unchecked_manifest_file.store_string(manifest_text)
	unchecked_manifest_file.close()

	#read back, as a full storage may only show once the file is closed
	if FileAccess.get_file_as_string(unchecked_manifest) != manifest_text or DirAccess.rename_absolute(unchecked_manifest, saved_manifest) != OK:
		push_warning("ArtManager._save_manifest: cannot save %s" % saved_manifest)
		_remove_file(unchecked_manifest)
		return false
	return true

#shows the caption over the current screen for a moment, unless the start screen button is in sight and shows it already
func _show_notice(notice_caption: String) -> void:
	var update_button: Control = get_tree().get_first_node_in_group(UPDATE_BUTTON_GROUP) as Control
	if update_button != null and update_button.is_visible_in_tree():
		return
	_show_caption(notice_caption)

#shows the caption over the current screen for a moment
func _show_caption(notice_caption: String) -> void:
	var update_notice: CanvasLayer = NOTICE_SCENE.instantiate()
	(update_notice.get_node(^"%NoticeLabel") as Label).text = notice_caption
	add_child(update_notice)
	var notice_tween: Tween = update_notice.create_tween()
	notice_tween.tween_interval(Configs.ArtUpdate["notice_duration"])
	notice_tween.tween_callback(update_notice.queue_free)

#size of the file in bytes, 0 if it does not exist
func _get_file_size(file_path: String) -> int:
	return maxi(FileAccess.get_size(file_path), 0) if FileAccess.file_exists(file_path) else 0

#deletes the file if it exists
func _remove_file(file_path: String) -> void:
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
