##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Chosen theme holder; swaps the art of every node entering the tree for the chosen theme's copy
#                  theme 6 is the default and keeps the art and dialogues at their default paths
#                  only the texture a node enters the tree with is swapped; art loaded in code goes through get_themed_path()
#                  store builds hold no themed art: ArtManager mounts a theme's downloaded pack
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
extends Node

#index in Literals.THEME_CAPTIONS of the default theme, СТУДЕНТ, theme 6
const DEFAULT_THEME_INDEX: int = 5
#the UI folder has no themed copies; art under the themes folder is already themed
const UI_ART_DIRECTORY: String = "res://!project/art/UI/"
const THEMES_ART_DIRECTORY: String = "res://!project/art/themes/"
#filled with the theme number, 1-9
const THEMED_ART_FORMAT: String = "res://!project/art/themes/theme-%d/"
#device file holding the chosen theme
const THEME_RECORD: String = "user://theme.cfg"

#private vars
var _theme_index: int = DEFAULT_THEME_INDEX
#default art path => chosen theme's path, and => its loaded texture, null when there is none; emptied on a theme change
var _themed_paths: Dictionary[String, String] = {}
var _themed_textures: Dictionary[String, Texture2D] = {}

#CALLBACKS
# ██████╗ █████╗ ██╗     ██╗     ██████╗  █████╗  ██████╗██╗  ██╗███████╗
#██╔════╝██╔══██╗██║     ██║     ██╔══██╗██╔══██╗██╔════╝██║ ██╔╝██╔════╝
#██║     ███████║██║     ██║     ██████╔╝███████║██║     █████╔╝ ███████╗
#██║     ██╔══██║██║     ██║     ██╔══██╗██╔══██║██║     ██╔═██╗ ╚════██║
#╚██████╗██║  ██║███████╗███████╗██████╔╝██║  ██║╚██████╗██║  ██╗███████║
# ╚═════╝╚═╝  ╚═╝╚══════╝╚══════╝╚═════╝ ╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝╚══════╝

#takes the saved theme before DialoguesManager and the start screen read it; a missing or invalid one keeps theme 6
func _init() -> void:
	var theme_record: ConfigFile = ConfigFile.new()
	if theme_record.load(THEME_RECORD) != OK: return

	var saved_theme_index: Variant = theme_record.get_value("theme", "index", DEFAULT_THEME_INDEX)
	if saved_theme_index is int and saved_theme_index >= 0 and saved_theme_index < Literals.THEME_CAPTIONS.size():
		_theme_index = saved_theme_index
	#the saved theme's pack is mounted before any art loads; without it the default art shows until the next game start downloads it
	if not is_default_theme():
		ArtManager.mount_saved_theme_art(get_theme_number())

#every scene loaded from now on shows the chosen theme's art
func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	Signals.theme_art_mounted.connect(_on_theme_art_mounted)

#signal Signals.theme_art_mounted => forgets the default art kept for the chosen theme's missing copies, its own art can load now
func _on_theme_art_mounted(theme_number: int) -> void:
	if theme_number != get_theme_number(): return

	_themed_paths.clear()
	_themed_textures.clear()

#signal SceneTree.node_added => swaps the node's default art for the chosen theme's copy
func _on_node_added(added_node: Node) -> void:
	if not "texture" in added_node: return

	var shown_texture: Texture2D = added_node.get("texture") as Texture2D
	if shown_texture == null or shown_texture.resource_path.is_empty(): return
	var themed_texture: Texture2D = _get_themed_texture(shown_texture.resource_path)
	if themed_texture != null:
		added_node.set("texture", themed_texture)

#FUNCTIONS
#███████╗██╗   ██╗███╗   ██╗ ██████╗████████╗██╗ ██████╗ ███╗   ██╗███████╗
#██╔════╝██║   ██║████╗  ██║██╔════╝╚══██╔══╝██║██╔═══██╗████╗  ██║██╔════╝
#█████╗  ██║   ██║██╔██╗ ██║██║        ██║   ██║██║   ██║██╔██╗ ██║███████╗
#██╔══╝  ██║   ██║██║╚██╗██║██║        ██║   ██║██║   ██║██║╚██╗██║╚════██║
#██║     ╚██████╔╝██║ ╚████║╚██████╗   ██║   ██║╚██████╔╝██║ ╚████║███████║
#╚═╝      ╚═════╝ ╚═╝  ╚═══╝ ╚═════╝   ╚═╝   ╚═╝ ╚═════╝ ╚═╝  ╚═══╝╚══════╝

#index in Literals.THEME_CAPTIONS of the chosen theme
func get_theme_index() -> int:
	return _theme_index

#number of the chosen theme, 1-9, as in the themes/theme-N folders
func get_theme_number() -> int:
	return _theme_index + 1

#checks whether the chosen theme is the default one, read from the default paths
func is_default_theme() -> bool:
	return _theme_index == DEFAULT_THEME_INDEX

#takes the theme the game starts with, kept within the themes, and saves it; a theme whose art could not be had is saved while the game plays theme 6, so the next start tries it again; emits Signals.theme_changed when the played theme differs
func choose_theme(theme_index: int, is_default_played: bool = false) -> void:
	theme_index = clampi(theme_index, 0, Literals.THEME_CAPTIONS.size() - 1)
	_save_theme(theme_index)
	var played_theme_index: int = DEFAULT_THEME_INDEX if is_default_played else theme_index
	if played_theme_index == _theme_index: return

	_theme_index = played_theme_index
	_themed_paths.clear()
	_themed_textures.clear()
	Signals.theme_changed.emit(_theme_index)

#checks whether the theme's art can be loaded: theme 6, themed art in the build, or its saved pack; mounts that pack if it is not mounted yet
func has_theme_art(theme_index: int) -> bool:
	if theme_index == DEFAULT_THEME_INDEX: return true

	var themed_portraits: String = (THEMED_ART_FORMAT % (theme_index + 1)) + Globals.Portraits["atlas"].trim_prefix(ArtManager.ART_DIRECTORY)
	return ResourceLoader.exists(themed_portraits, "Texture2D") or ArtManager.mount_saved_theme_art(theme_index + 1)

#returns the chosen theme's copy of the default art, or the given path for theme 6, the UI, themed art and art without a copy
func get_themed_path(art_path: String) -> String:
	if is_default_theme() or not art_path.begins_with(ArtManager.ART_DIRECTORY) or art_path.begins_with(UI_ART_DIRECTORY) or art_path.begins_with(THEMES_ART_DIRECTORY): return art_path
	if _themed_paths.has(art_path): return _themed_paths[art_path]

	var themed_path: String = (THEMED_ART_FORMAT % get_theme_number()) + art_path.trim_prefix(ArtManager.ART_DIRECTORY)
	_themed_paths[art_path] = themed_path if ResourceLoader.exists(themed_path, "Texture2D") else art_path
	return _themed_paths[art_path]

#returns the paths of the chosen theme's art to load ahead of the game: the portraits and, unless it is theme 6, its room; the game scene brings the default room itself
#voters are left out as all of them at once take too much memory, each one loads when it first appears
func get_game_art_paths() -> Array[String]:
	var art_paths: Array[String] = [get_themed_path(Globals.Portraits["atlas"])]
	if is_default_theme(): return art_paths

	var voter_paths: Array[String] = []
	for voter_entry: Dictionary in Globals.VoterFactory.values():
		voter_paths.append(get_themed_path(voter_entry["Texture2D"]))

	var themed_directory: String = THEMED_ART_FORMAT % get_theme_number()
	for art_file: String in ResourceLoader.list_directory(themed_directory):
		var themed_path: String = themed_directory + art_file
		if not voter_paths.has(themed_path) and ResourceLoader.exists(themed_path, "Texture2D"):
			art_paths.append(themed_path)
	return art_paths

#shows the default art in place of the themed copies that failed to load
func keep_default_art(failed_paths: Array[String]) -> void:
	for art_path: String in _themed_paths:
		if _themed_paths[art_path] in failed_paths:
			_themed_paths[art_path] = art_path

#returns the chosen theme's texture for the default art, or null when there is no copy or it fails to load
func _get_themed_texture(art_path: String) -> Texture2D:
	if _themed_textures.has(art_path): return _themed_textures[art_path]

	var themed_texture: Texture2D = null
	var themed_path: String = get_themed_path(art_path)
	if themed_path != art_path:
		themed_texture = load(themed_path) as Texture2D
		if themed_texture == null:
			push_warning("ThemesManager._get_themed_texture: cannot load %s, default art kept" % themed_path)
	_themed_textures[art_path] = themed_texture
	return themed_texture

#writes the chosen theme to the device so it is kept on the next start
func _save_theme(theme_index: int) -> void:
	var theme_record: ConfigFile = ConfigFile.new()
	theme_record.set_value("theme", "index", theme_index)
	var save_error: Error = theme_record.save(THEME_RECORD)
	if save_error != OK:
		push_warning("ThemesManager._save_theme: cannot write %s (%s)" % [THEME_RECORD, error_string(save_error)])
