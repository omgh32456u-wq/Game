extends CharacterBody3D
class_name ABKPlayer

@export var walk_speed := 5.2
@export var run_speed := 8.5
@export var jump_velocity := 5.0
@export var acceleration := 18.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var running := false
var joystick_vector := Vector2.ZERO
var camera_pivot: Node3D
var touch_look_sensitivity := 0.004

func _ready() -> void:
	_build_body()
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0, 1.55, 0)
	add_child(camera_pivot)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 2.0, 6.2)
	camera.rotation_degrees.x = -12
	camera.current = true
	camera_pivot.add_child(camera)

func _build_body() -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.34
	capsule.height = 1.72
	var mesh := MeshInstance3D.new()
	mesh.mesh = capsule
	mesh.position.y = 0.86
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.32, 0.62)
	mesh.material_override = mat
	add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.72
	collision.shape = shape
	collision.position.y = 0.86
	add_child(collision)

func _physics_process(delta: float) -> void:
	var keyboard := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction_input := keyboard if keyboard.length() > 0.1 else joystick_vector
	var basis := camera_pivot.global_transform.basis
	# Input.get_vector returns a negative Y value for forward.
	var direction := basis.x * direction_input.x + basis.z * direction_input.y
	direction.y = 0.0
	direction = direction.normalized()
	var speed := run_speed if running or Input.is_action_pressed("run") else walk_speed
	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
	move_and_slide()
	if direction.length() > 0.12:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 10.0)

func set_move_vector(value: Vector2) -> void:
	joystick_vector = value.limit_length(1.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		camera_pivot.rotation.y -= event.relative.x * touch_look_sensitivity
		camera_pivot.rotation.x = clamp(camera_pivot.rotation.x - event.relative.y * touch_look_sensitivity, deg_to_rad(-32.0), deg_to_rad(24.0))
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_pivot.rotation.y -= event.relative.x * 0.004
		camera_pivot.rotation.x = clamp(camera_pivot.rotation.x - event.relative.y * 0.004, deg_to_rad(-32.0), deg_to_rad(24.0))
