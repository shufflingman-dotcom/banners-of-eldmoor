shader_type canvas_item;
// Province map with the painted close-up ground tiles (used when there is no painted HD map).
// The shader itself lives in map_body.gdshaderinc, shared with map_painted.gdshader.
#define MAP_GROUND
#include "res://shaders/map_body.gdshaderinc"
