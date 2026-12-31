extends Node3D
## Synthetic directional calibration scene for the fixed room capture eye.
## Add as a child, set grid.position to the requested eye, then call build().

const RADIUS := 2.4
const MARKER_RADIUS := 0.022
const COLORS := {
	"center_minus_z": Color8(255, 48, 48),
	"east_plus_x": Color8(48, 255, 48),
	"west_minus_x": Color8(48, 96, 255),
	"seam_u_004": Color8(255, 224, 32),
	"seam_u_996": Color8(255, 48, 224),
	"north_near_pole": Color8(32, 240, 255),
	"south_near_pole": Color8(255, 128, 32),
	"horizon_u_125": Color8(176, 64, 255),
	"horizon_u_375": Color8(32, 192, 128),
	"horizon_u_625": Color8(255, 112, 176),
	"horizon_u_875": Color8(128, 224, 48),
	"upper_east": Color8(48, 144, 255),
	"upper_west": Color8(255, 176, 48),
	"lower_east": Color8(144, 255, 64),
	"lower_west": Color8(64, 208, 240),
}

static func fiducials() -> Array[Dictionary]:
	# Image convention: u=1-lon/TAU; v=0.5-lat/PI.
	# This gives +X at u=.75, -X at .25, -Z at .5, +Z at the wrap.
	return [
		{"id":"center_minus_z", "u":0.5, "v":0.5},
		{"id":"east_plus_x", "u":0.75, "v":0.5},
		{"id":"west_minus_x", "u":0.25, "v":0.5},
		{"id":"seam_u_004", "u":0.004, "v":0.5},
		{"id":"seam_u_996", "u":0.996, "v":0.5},
		{"id":"north_near_pole", "u":0.5, "v":0.006},
		{"id":"south_near_pole", "u":0.5, "v":0.994},
		{"id":"horizon_u_125", "u":0.125, "v":0.5},
		{"id":"horizon_u_375", "u":0.375, "v":0.5},
		{"id":"horizon_u_625", "u":0.625, "v":0.5},
		{"id":"horizon_u_875", "u":0.875, "v":0.5},
		{"id":"upper_east", "u":0.75, "v":0.375},
		{"id":"upper_west", "u":0.25, "v":0.375},
		{"id":"lower_east", "u":0.75, "v":0.625},
		{"id":"lower_west", "u":0.25, "v":0.625},
	]

func build() -> void:
	for child in get_children(): child.queue_free()
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	black.no_depth_test = false
	var shell := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 40.0
	shell.mesh = cube
	shell.material_override = black
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.name = "black_background"
	add_child(shell)
	for record in fiducials():
		var marker := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = MARKER_RADIUS
		sphere.height = MARKER_RADIUS * 2.0
		sphere.radial_segments = 12
		sphere.rings = 8
		marker.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = COLORS[record.id]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		marker.material_override = mat
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.position = direction_for_uv(float(record.u), float(record.v)) * RADIUS
		marker.name = "fiducial_" + str(record.id)
		marker.set_meta("panorama_id", str(record.id))
		marker.set_meta("expected_uv", Vector2(record.u, record.v))
		add_child(marker)

func direction_for_uv(u: float, v: float) -> Vector3:
	var lon := fposmod(1.0 - u, 1.0) * TAU
	var lat := (0.5 - v) * PI
	var planar := cos(lat)
	return Vector3(sin(lon) * planar, sin(lat), cos(lon) * planar).normalized()
