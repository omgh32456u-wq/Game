extends CharacterBody3D
class_name ABKDriveableCar

@export var acceleration := 12.0
@export var max_speed := 24.0
@export var reverse_speed := 8.0
@export var steering_rate := 1.8
var throttle := 0.0
var steering := 0.0
var speed_value := 0.0
var driving := false
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var follow_camera: Camera3D

func _ready() -> void:
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.9, 0.75, 3.8)
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.position.y = 0.72
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#d4b22f")
	paint.metallic = 0.2
	body.material_override = paint
	add_child(body)
	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.55, 0.72, 1.9)
	cabin.mesh = cabin_mesh
	cabin.position = Vector3(0, 1.38, -0.15)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("#253c4b")
	cabin.material_override = glass
	add_child(cabin)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.5, 3.8)
	collision.shape = shape
	collision.position.y = 0.75
	add_child(collision)
	collision_mask = 5
	follow_camera = Camera3D.new()
	follow_camera.position = Vector3(0, 4.5, 8.5)
	follow_camera.rotation_degrees.x = -18
	follow_camera.current = false
	add_child(follow_camera)

func _physics_process(delta: float) -> void:
	if driving:
		throttle = Input.get_action_strength("accelerate") - Input.get_action_strength("brake")
		steering = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		if Input.is_action_pressed("move_forward"): throttle = 1.0
		if Input.is_action_pressed("move_back"): throttle = -1.0
		speed_value = move_toward(speed_value, throttle * (max_speed if throttle >= 0.0 else reverse_speed), acceleration * delta)
		rotation.y -= steering * steering_rate * delta * clamp(abs(speed_value) / 8.0, 0.2, 1.0) * sign(speed_value)
	else:
		speed_value = move_toward(speed_value, 0.0, acceleration * delta)
	velocity.x = -transform.basis.z.x * speed_value
	velocity.z = -transform.basis.z.z * speed_value
	if not is_on_floor(): velocity.y -= gravity * delta
	move_and_slide()
	if driving: follow_camera.current = true

func set_driving(value: bool) -> void:
	driving = value
	follow_camera.current = value
