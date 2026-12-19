shader_type canvas_item;
//white circle with a bold red 3 cut into 3x3 tiles, and a progress ring around it; art_update_button.gd slides the tiles

const int GRID = 3;

//the 3 from the font of the start screen texts, white on transparent
uniform sampler2D numeral_mask : filter_linear_mipmap, repeat_disable;
uniform vec4 disc_color : source_color = vec4(1.0);
uniform vec4 numeral_color : source_color = vec4(0.496, 0.0, 0.0, 1.0);
uniform vec4 seam_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float seam_opacity : hint_range(0.0, 1.0) = 0.22;
//seam thickness in tile widths
uniform float seam_width = 0.02;
//ring thickness and the gap to the circle, in button widths
uniform float ring_width = 0.1075;
uniform float ring_gap = 0.0061;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
//tile shown in each cell, row by row
uniform int cell_tiles[9];
//row or column on the move, and how many tiles it has moved
uniform bool is_column_sliding = false;
uniform int slide_line = 0;
uniform float slide_offset = 0.0;

void fragment() {
	float pixel = fwidth(UV.x);
	vec2 centered = UV - 0.5;
	float center_distance = length(centered);
	float disc_radius = 0.5 - ring_width - ring_gap - pixel;

	//the square around the circle, 0 to 1
	vec2 board = clamp(centered / (2.0 * disc_radius) + 0.5, 0.0, 0.99999);
	int slide_axis = is_column_sliding ? 1 : 0;
	ivec2 resting_cell = ivec2(board * float(GRID));
	if (resting_cell[1 - slide_axis] == slide_line) {
		//a tile pushed out on one side comes back on the other
		board[slide_axis] = min(fract(board[slide_axis] - slide_offset / float(GRID)), 0.99999);
	}
	ivec2 cell = ivec2(board * float(GRID));
	vec2 tile_point = fract(board * float(GRID));
	int tile = cell_tiles[cell.y * GRID + cell.x];
	vec2 picture = (vec2(float(tile % GRID), float(tile / GRID)) + tile_point) / float(GRID);

	//smoothness is taken from the uncut circle, so the tile edges leave no lines
	vec2 board_point = centered / (2.0 * disc_radius);
	float numeral = textureGrad(numeral_mask, picture, dFdx(board_point), dFdy(board_point)).a;
	vec3 face = mix(disc_color.rgb, numeral_color.rgb, numeral);
	vec2 edge_distances = min(tile_point, 1.0 - tile_point);
	float tile_pixel = pixel / disc_radius * 0.5 * float(GRID);
	float seam = 1.0 - smoothstep(seam_width * 0.5, seam_width * 0.5 + tile_pixel, min(edge_distances.x, edge_distances.y));
	face = mix(face, seam_color.rgb, seam * seam_opacity);
	float disc = 1.0 - smoothstep(disc_radius - pixel * 0.5, disc_radius + pixel * 0.5, center_distance);

	//the ring starts at 12 o'clock and runs clockwise
	float ring_radius = 0.5 - ring_width * 0.5 - pixel;
	float ring = 1.0 - smoothstep(ring_width * 0.5 - pixel * 0.5, ring_width * 0.5 + pixel * 0.5, abs(center_distance - ring_radius));
	float turn = fract(atan(centered.x, -centered.y) / TAU + 1.0);
	ring *= step(turn, progress) * step(0.0001, progress);

	COLOR = vec4(mix(numeral_color.rgb, face, disc), max(disc, ring));
}
