extends ColorRect
## The fog of the Fog mutator: clear around the nut, thick further away.
##
## Drawn by a small shader over the whole field, above the rocks and below the
## floating score text. The clear radius is in canvas pixels, so it is the same
## on every screen. It fades in and out with [member strength].

const SHADER := """
shader_type canvas_item;

uniform vec2 center;
uniform vec2 rect_size;
uniform float clear_radius;
uniform float thick_radius;
uniform float strength;

void fragment() {
	float distance_to_nut = distance(UV * rect_size, center);
	float fog = smoothstep(clear_radius, thick_radius, distance_to_nut);
	COLOR = vec4(0.80, 0.84, 0.88, fog * strength);
}
"""

## How thick the fog is, from 0 (none) to 1; see [method fade].
var strength := 0.0
var _target := 0.0
var _material := ShaderMaterial.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	_material.set_shader_parameter("clear_radius", Mutators.FOG_CLEAR)
	_material.set_shader_parameter("thick_radius", Mutators.FOG_THICK)
	material = _material
	visible = false


## Fades the fog towards on or off.
func fade(on: bool) -> void:
	_target = 0.96 if on else 0.0


## Removes the fog at once.
func clear() -> void:
	_target = 0.0
	strength = 0.0
	visible = false


## Follows the nut (in canvas pixels) and covers a field of [param field].
func follow(nut: Vector2, field: Vector2, delta: float) -> void:
	strength = move_toward(strength, _target, delta * 1.2)
	visible = strength > 0.0
	if not visible:
		return
	position = Vector2.ZERO
	size = field
	_material.set_shader_parameter("rect_size", field)
	_material.set_shader_parameter("center", nut)
	_material.set_shader_parameter("strength", strength)
