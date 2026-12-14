shader_type canvas_item;
// Province map over Ollie's painted HD world map. Same as map.gdshader minus the seven
// ground-tile textures: iPhone browsers allow only 16 textures per shader, and Godot
// needs some of those itself.
#include "res://shaders/map_body.gdshaderinc"
