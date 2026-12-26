class_name DialogPortraits

#atlas of all dialog busts in the chosen theme, loaded on the first bust asked for and again once the theme changes
static var _atlas: Texture2D

#bust of the voter variant, the cap voter standing in for a variant without one like it does for the room sprite
static func get_voter_portrait(voter_factory_index: int) -> AtlasTexture:
	var voter_entry: Dictionary = Globals.VoterFactory.get(voter_factory_index, Globals.VoterFactory[Globals.Voter.MaleCap])
	return _get_cell_texture(voter_entry["Portrait"])

#bust of the staff member at the stop, the id clerk standing in at a stop without its own bust
static func get_staff_portrait(stop_name: String) -> AtlasTexture:
	var stop_key: String = stop_name.to_snake_case()
	if not Globals.StaffPortraits.has(stop_key):
		push_warning("No staff portrait for stop %s, showing the id clerk" % stop_name)
		stop_key = "id"
	return _get_cell_texture(Globals.StaffPortraits[stop_key])

#the atlas cell as its own texture
static func _get_cell_texture(cell: Vector2i) -> AtlasTexture:
	var atlas_path: String = ThemesManager.get_themed_path(Globals.Portraits["atlas"])
	if _atlas == null or _atlas.resource_path != atlas_path:
		_atlas = load(atlas_path)
	var cell_size: Vector2 = _atlas.get_size() / Vector2(Globals.Portraits["columns"], Globals.Portraits["rows"])
	var cell_texture := AtlasTexture.new()
	cell_texture.atlas = _atlas
	cell_texture.region = Rect2(Vector2(cell) * cell_size, cell_size)
	return cell_texture
