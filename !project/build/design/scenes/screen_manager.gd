##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Start screen, screen manager
#maintainer      : Nemanja, Zeljko
#version         : 1.1
#===============================================================================
extends Node

#broadcast vars
var current_scene: Node = null

#private vars
var _suspended_scene: Node = null
#paths still to be requested, then the ones loading in the background
var _queued_paths: Array[String] = []
var _loading_paths: Array[String] = []
#game resources by path, loaded in the background or kept after a round, in memory for load() calls until the start screen opens
var _loaded_resources: Dictionary[String, Resource] = {}
#paths that could not be loaded in the background
var _failed_paths: Array[String] = []

func _ready():
	var root: Window = get_tree().get_root()
	current_scene = root.get_child(root.get_child_count() - 1)
	set_process(false)

#requests one queued path per frame, so web, which loads without threads, still draws in between; collects the loaded ones
func _process(_delta: float) -> void:
	if not _queued_paths.is_empty():
		_request_resource(_queued_paths.pop_front())
	for loading_path: String in _loading_paths.duplicate():
		_collect_resource(loading_path)
	set_process(is_loading())

#starts loading the scene and the art shown in it in the background
func load_in_background(scene_path: String, art_paths: Array[String]) -> void:
	_loaded_resources.clear()
	_failed_paths.clear()
	_queued_paths.assign([scene_path] + art_paths)
	set_process(true)

#keeps the art already in memory, so the next round does not load it anew
func keep_loaded_art(art_paths: Array[String]) -> void:
	for art_path: String in art_paths:
		var cached_art: Resource = ResourceLoader.get_cached_ref(art_path)
		if cached_art != null:
			_loaded_resources[art_path] = cached_art

#checks whether anything is still loading in the background
func is_loading() -> bool:
	return not _queued_paths.is_empty() or not _loading_paths.is_empty()

#returns the paths that could not be loaded in the background
func get_failed_paths() -> Array[String]:
	return _failed_paths

#switches to the scene; suspends the scene instead of freeing
func switch_scene(path, is_switch_transient: bool = false):
	_deferred_goto_scene.call_deferred(path, is_switch_transient)

#brings back the kept scene when path matches it, otherwise loads path; then keeps or frees the scene left
func _deferred_goto_scene(path, is_switch_transient: bool):
	var departing_scene: Node = current_scene
	if path == Globals.Scenes[Globals.Scene.Start]["path"]:
		_loaded_resources.clear()

	if _suspended_scene and _suspended_scene.scene_file_path == path:
		current_scene = _suspended_scene
		_suspended_scene = null
		_set_scene_suspended(current_scene, false)
	else:
		if _suspended_scene:
			_suspended_scene.free()
			_suspended_scene = null
		# Load the new scene.
		var scene_resource: PackedScene = ResourceLoader.load(path) as PackedScene
		#its nodes do not hold the scene resource, so it is kept here for the next round
		if path == Globals.Scenes[Globals.Scene.Game]["path"]:
			_loaded_resources[path] = scene_resource
		# Instance the new scene.
		current_scene = scene_resource.instantiate()
		# Add it to the active scene, as child of root.
		get_tree().get_root().add_child(current_scene)

	if is_switch_transient:
		_suspended_scene = departing_scene
		_set_scene_suspended(departing_scene, true)
	else:
		# It is now safe to remove the departing scene
		departing_scene.free()

	# Optionally, to make it compatible with the SceneTree.change_scene() API.
	get_tree().set_current_scene(current_scene)
	Signals.scene_switched.emit(current_scene)

#starts loading one path on a background thread
func _request_resource(resource_path: String) -> void:
	if ResourceLoader.load_threaded_request(resource_path) == OK:
		_loading_paths.append(resource_path)
	else:
		_failed_paths.append(resource_path)

#keeps the resource once it is loaded, or lists its path as failed; does nothing while it is still loading
func _collect_resource(resource_path: String) -> void:
	var load_status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(resource_path)
	if load_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return

	_loading_paths.erase(resource_path)
	if load_status == ResourceLoader.THREAD_LOAD_LOADED:
		_loaded_resources[resource_path] = ResourceLoader.load_threaded_get(resource_path)
	else:
		_failed_paths.append(resource_path)

#hides the scene and stops its processing, input, tweens, animations and sound, or brings them all back
func _set_scene_suspended(target_scene: Node, is_suspended: bool) -> void:
	target_scene.process_mode = Node.PROCESS_MODE_DISABLED if is_suspended else Node.PROCESS_MODE_INHERIT
	if target_scene is CanvasItem:
		target_scene.visible = not is_suspended
