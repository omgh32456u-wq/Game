extends CharacterBody3D
class_name ABKPedestrian

@export var move_speed := 1.15
var direction := Vector3.FORWARD
var change_timer := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.23
	body_mesh.height = 1.25
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.position.y = 0.78
	var cloth := StandardMaterial3D.new()
	var colors := [Color("#315b82"), Color("#8b4b32"), Color("#47734c"), Color("#b29a68"), Color("#51465f")]
	cloth.albedo_color = colors[randi() % colors.size()]
	body.material_override = cloth
	add_child(body)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.16
	head_mesh.height = 0.32
	head.mesh = head_mesh
	head.position.y = 1.53
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#b9825c")
	head.material_override = skin
	add_child(head)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.23
	capsule.height = 1.55
	shape.shape = capsule
	shape.position.y = 0.78
	add_child(shape)
	direction = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)

func _physics_process(delta: float) -> void:
	change_timer -= delta
	if change_timer <= 0.0:
		change_timer = randf_range(2.5, 6.0)
		direction = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	if not is_on_floor():
		velocity.y -= gravity * delta
	move_and_slide()
	if Vector2(velocity.x, velocity.z).length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 4.0)
