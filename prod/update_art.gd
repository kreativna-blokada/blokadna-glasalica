##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Packs changed textures into !project/update_art/ as an art update for released games:
#                  godot --headless --path . -s prod/update_art.gd -- '<texture path>'...
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
extends SceneTree

const ART_DIRECTORY: String = "res://!project/art/"
const PACK_DIRECTORY: String = "res://!project/update_art/"
const ART_MANIFEST: String = PACK_DIRECTORY + "art_manifest.json"

#packs the textures given on the command line and exits, with 1 if anything is wrong
func _initialize() -> void:
	if not _is_previous_manifest_valid():
		printerr("%s is not a valid manifest, restore it from git" % ART_MANIFEST)
		quit(1)
		return

	quit(0 if _pack_textures(_collect_texture_paths()) else 1)

#checks that the manifest of the previous pack lists its textures; without a previous pack there is nothing to check
func _is_previous_manifest_valid() -> bool:
	if not FileAccess.file_exists(ART_MANIFEST):
		return true

	var previous_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(ART_MANIFEST))
	return previous_manifest is Dictionary and previous_manifest.get("textures") is Array

#returns the textures of the previous pack plus the given ones, as players may have skipped the previous update
func _collect_texture_paths() -> PackedStringArray:
	var texture_paths: PackedStringArray = []
	if FileAccess.file_exists(ART_MANIFEST):
		for packed_texture: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(ART_MANIFEST)).textures:
			if FileAccess.file_exists(packed_texture.path):
				texture_paths.append(packed_texture.path)
			else:
				print("%s no longer exists, left out" % packed_texture.path)

	for given_path: String in OS.get_cmdline_user_args():
		var texture_path: String = given_path if given_path.begins_with("res://") else "res://" + given_path.trim_prefix("./")
		if not texture_paths.has(texture_path):
			texture_paths.append(texture_path)
	texture_paths.sort()
	return texture_paths

#writes the pack and its manifest; returns whether both were written
func _pack_textures(texture_paths: PackedStringArray) -> bool:
	if texture_paths.is_empty():
		printerr("No textures given")
		return false

	var art_version: int = int(Time.get_unix_time_from_system())
	var pack_path: String = PACK_DIRECTORY + "art_pack_%d.zip" % art_version
	var listed_textures: Array[Dictionary] = []
	var packed_files: PackedStringArray = []
	for texture_path: String in texture_paths:
		var imported_path: String = _find_imported_texture(texture_path)
		if imported_path.is_empty():
			return false
		var texture_size: Vector2i = (load(texture_path) as Texture2D).get_size()
		listed_textures.append({"path": texture_path, "width": texture_size.x, "height": texture_size.y})
		packed_files.append(imported_path)

	DirAccess.make_dir_recursive_absolute(PACK_DIRECTORY)
	var art_packer: ZIPPacker = ZIPPacker.new()
	#the imported textures are compressed already
	art_packer.compression_level = ZIPPacker.COMPRESSION_NONE
	var pack_error: Error = art_packer.open(pack_path)
	for packed_file: String in packed_files:
		if pack_error == OK:
			pack_error = art_packer.start_file(packed_file.trim_prefix("res://"))
		if pack_error == OK:
			pack_error = art_packer.write_file(FileAccess.get_file_as_bytes(packed_file))
		if pack_error == OK:
			pack_error = art_packer.close_file()
	if pack_error == OK:
		pack_error = art_packer.close()
	if pack_error != OK:
		printerr("Cannot write %s (%s)" % [pack_path, error_string(pack_error)])
		return false

	var version_info: Dictionary = Engine.get_version_info()
	var manifest_file: FileAccess = FileAccess.open(ART_MANIFEST, FileAccess.WRITE)
	if manifest_file == null:
		printerr("Cannot write %s (%s)" % [ART_MANIFEST, error_string(FileAccess.get_open_error())])
		return false
	manifest_file.store_string(JSON.stringify({
		"art_version": art_version,
		"godot_version": "%d.%d.%d" % [version_info.major, version_info.minor, version_info.patch],
		"pack_name": pack_path.get_file(),
		"pack_bytes": FileAccess.get_size(pack_path),
		"pack_sha256": FileAccess.get_sha256(pack_path),
		"textures": listed_textures,
	}, "\t", false) + "\n")

	print("Packed %d textures, version %d -> %s (commit it with art_manifest.json to develop, then publish it as README.md Section 4 says)" % [listed_textures.size(), art_version, pack_path])
	return true

#returns the imported file of the texture, or "" if it is no art texture or was not imported since its last change
func _find_imported_texture(texture_path: String) -> String:
	var import_settings: ConfigFile = ConfigFile.new()
	if not texture_path.begins_with(ART_DIRECTORY) or import_settings.load(texture_path + ".import") != OK:
		printerr("%s is not a texture under %s" % [texture_path, ART_DIRECTORY])
		return ""

	var imported_path: String = import_settings.get_value("remap", "path", "")
	if import_settings.get_value("remap", "type", "") != "CompressedTexture2D" or not FileAccess.file_exists(imported_path):
		printerr("%s has no single imported texture" % texture_path)
		return ""

	var import_checksums: ConfigFile = ConfigFile.new()
	import_checksums.load(imported_path.get_basename() + ".md5")
	if import_checksums.get_value("", "source_md5", "") != FileAccess.get_md5(texture_path):
		printerr("%s changed since its last import, run: godot --headless --import ." % texture_path)
		return ""
	return imported_path
