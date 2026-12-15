extends CharacterBody3D
class_name ABKTrafficCar

@export var speed := 5.0
@export var travel_axis := Vector3.RIGHT
@export var paint := Color("#b83d32")
var blocked_timer := 0.0

func _ready() -> void:
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.85, 0.72, 3.7)
	body.mesh = body_mesh
	body.position.y = 0.72
	var paint_mat := StandardMaterial3D.new()
	paint_mat.albedo_color = paint
	paint_mat.metallic = 0.18
	paint_mat.roughness = 0.42
	body.material_override = paint_mat
	add_child(body)
	var collision := CollisionShape3D.new()
	var collision_box := BoxShape3D.new()
	collision_box.size = Vector3(1.9, 1.5, 3.7)
	collision.shape = collision_box
	collision.position.y = 0.75
	add_child(collision)
	collision_layer = 4
	collision_mask = 1
	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.55, 0.68, 1.85)
	cabin.mesh = cabin_mesh
	cabin.position = Vector3(0, 1.38, -0.12)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("#263d4b")
	glass.metallic = 0.25
	glass.roughness = 0.2
	cabin.material_override = glass
	add_child(cabin)
	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color("#202326")
	for x in [-0.96, 0.96]:
		for z in [-1.18, 1.18]:
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.37
			wheel_mesh.bottom_radius = 0.37
			wheel_mesh.height = 0.2
			wheel.mesh = wheel_mesh
			wheel.rotation_degrees.z = 90
			wheel.position = Vector3(x, 0.38, z)
			wheel.material_override = wheel_mat
			add_child(wheel)

func _physics_process(delta: float) -> void:
	blocked_timer = maxf(0.0, blocked_timer - delta)
	velocity = Vector3.ZERO if blocked_timer > 0.0 else travel_axis.normalized() * speed
	move_and_slide()
	if get_slide_collision_count() > 0:
		blocked_timer = 1.1
	if position.x > 132.0: position.x = -132.0
	if position.x < -132.0: position.x = 132.0
	if position.z > 132.0: position.z = -132.0
	if position.z < -132.0: position.z = 132.0
