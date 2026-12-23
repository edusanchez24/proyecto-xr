class_name PlugLoad
extends VRGrabbable
## Carga portátil con clavija. Se enchufa con F / clic derecho o soltándola junto a una toma.

var load_id: StringName = &"lamp"
var socket_id: StringName = &""
var light: OmniLight3D
var indicator: MeshInstance3D

func is_plugged() -> bool:
	return not socket_id.is_empty()

## Enciende luz o piloto según haya tensión en la toma.
func set_powered(powered: bool) -> void:
	if light != null:
		light.visible = powered
	if indicator != null:
		var material := indicator.material_override as StandardMaterial3D
		material.emission_enabled = powered
		material.albedo_color = Color(1.0, 0.55, 0.1) if powered else Color(0.15, 0.15, 0.16)

func get_prompt() -> String:
	return display_name + " · Grip: tomar / soltar junto a una toma para enchufar"
