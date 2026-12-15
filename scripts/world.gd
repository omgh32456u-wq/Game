extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
var player: CharacterBody3D
var hud: CanvasLayer
var mission_label: Label
var time_of_day := 0.32
var mission_complete := false
var mission_stage := 0
var mission_marker: Node3D
var mission_area: Area3D
var taxi: CharacterBody3D
var driving := false
var speed_label: Label
var interaction_button: Button
var settings_panel: PanelContainer
var quality_option: OptionButton
var accelerate_button: Button
var brake_button: Button
var minimap_camera: Camera3D
var main_menu_panel: PanelContainer
const ARABIC_FONT: FontFile = preload("res://assets/NotoSansArabic.ttf")
var settings_return_to_menu := false
var mission_checkpoints: Array[Vector3] = [Vector3(-20, 0.8, -20), Vector3(18, 0.8, 18), Vector3(2.2, 0.8, 2.2)]
var mission_names: Array[String] = ["ميدان المدينة", "المسجد", "نقطة البداية"]

func _ready() -> void:
	_setup_input()
	_build_environment()
	# Put the real game menu on screen before expensive city generation starts.
	_spawn_player()
	_spawn_driveable_taxi()
	_build_hud()
	_apply_quality()
	main_menu_panel.visible = true
	get_tree().paused = true
	await get_tree().process_frame
	await _build_city_async()
	_spawn_pedestrians()
	_spawn_traffic()
	_create_mission_zone()
	_load_game()

func _process(delta: float) -> void:
	time_of_day = fposmod(time_of_day + delta * 0.00022, 1.0)
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.rotation_degrees.x = -18.0 + sin(time_of_day * TAU) * 12.0
	if is_instance_valid(mission_marker):
		mission_marker.position.y = 1.8 + sin(Time.get_ticks_msec() * 0.002) * 0.22
	if is_instance_valid(minimap_camera) and is_instance_valid(player):
		minimap_camera.position = Vector3(player.global_position.x, 120.0, player.global_position.z)
	if Input.is_action_just_pressed("interact"):
		_toggle_vehicle()
	if driving and is_instance_valid(taxi) and is_instance_valid(speed_label):
		speed_label.text = "السرعة: %d كم/س" % int(abs(taxi.speed_value) * 3.6)

func _setup_input() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_forward", KEY_UP)
	_add_key("move_back", KEY_S)
	_add_key("move_back", KEY_DOWN)
	_add_key("move_left", KEY_A)
	_add_key("move_left", KEY_LEFT)
	_add_key("move_right", KEY_D)
	_add_key("move_right", KEY_RIGHT)
	_add_key("run", KEY_SHIFT)
	_add_key("jump", KEY_SPACE)
	_add_key("interact", KEY_E)
	_add_key("accelerate", KEY_W)
	_add_key("brake", KEY_S)
	_add_key("steer_left", KEY_A)
	_add_key("steer_right", KEY_D)

func _add_key(action: String, key: Key) -> void:
	if not InputMap.has_action(action): InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#3978a8")
	sky_material.sky_horizon_color = Color("#b9d5e8")
	sky_material.ground_bottom_color = Color("#665f53")
	sky_material.ground_horizon_color = Color("#c6b99f")
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.12
	sky.sky_material = sky_material
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.77, 0.82)
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-35, -28, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	var ground := _box("Ground", Vector3(0,-0.3,0), Vector3(260,0.5,260), Color(0.78,0.72,0.58))
	add_child(ground)

func _build_city_async() -> void:
	var osm_city := Node3D.new()
	osm_city.name = "OSMCity"
	osm_city.set_script(load("res://scripts/osm_city.gd"))
	add_child(osm_city)
	var city_built: bool = await osm_city.call("build_from_file", "res://data/abu_kabir_osm.geojson")
	if city_built:
		var osm_points: Array = osm_city.call("get_mission_points")
		var osm_names: Array = osm_city.call("get_mission_names")
		if osm_points.size() >= 3:
			mission_checkpoints = [osm_points[0], osm_points[1], osm_points[2]]
		if osm_names.size() >= 3:
			mission_names = [str(osm_names[0]), str(osm_names[1]), str(osm_names[2])]
		return
	osm_city.queue_free()
	# Offline fallback only when the packaged OpenStreetMap extract is unavailable.
	var road_mat := Color(0.19,0.20,0.21)
	for z in range(-100, 101, 24):
		_add_box("Street", Vector3(0,0.01,z), Vector3(260,0.08,8), road_mat)
		for x in range(-120, 121, 12):
			_add_box("LaneMark", Vector3(x,0.065,z), Vector3(5,0.025,0.16), Color(0.92,0.82,0.48))
	for x in range(-96, 97, 24):
		_add_box("Street", Vector3(x,0.02,0), Vector3(8,0.09,260), road_mat)
		for z in range(-120, 121, 12):
			_add_box("LaneMark", Vector3(x,0.075,z), Vector3(0.16,0.025,5), Color(0.92,0.82,0.48))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261215
	var palette := [Color(0.83,0.72,0.58),Color(0.91,0.84,0.70),Color(0.72,0.65,0.54),Color(0.86,0.78,0.65)]
	for x in range(-108,109,12):
		for z in range(-108,109,12):
			if abs(x) < 8 or abs(z) < 8: continue
			var h := rng.randf_range(5.0,15.0)
			var w := rng.randf_range(6.0,9.0)
			_add_box("EgyptianBuilding", Vector3(x,h/2,z), Vector3(w,h,w), palette[rng.randi_range(0,palette.size()-1)])
			_add_box("Roof", Vector3(x,h+0.18,z), Vector3(w+0.2,0.35,w+0.2), Color(0.57,0.48,0.38))
	# Landmark mosque with dome and minaret.
	_add_box("Mosque", Vector3(18,4,18), Vector3(15,8,13), Color(0.88,0.83,0.68))
	_add_cylinder("MosqueDome", Vector3(18,9,18), 4.2, 2.5, Color(0.23,0.48,0.43))
	_add_box("Minaret", Vector3(25,10,16), Vector3(2.2,20,2.2), Color(0.91,0.86,0.74))
	_add_cylinder("MinaretCap", Vector3(25,20.5,16), 1.4, 2.0, Color(0.23,0.48,0.43))
	# Street-side shopfronts.
	for i in range(5):
		var x := -30.0 + i * 13.0
		_add_box("Shop", Vector3(x,2.0,13), Vector3(9,4,5), Color(0.77,0.58,0.35))
		_add_box("ShopAwning", Vector3(x,3.5,10.25), Vector3(9.4,0.45,0.45), [Color(0.72,0.16,0.12),Color(0.12,0.36,0.62),Color(0.16,0.48,0.28)][i%3])
	# Park / small green square.
	_add_box("PublicSquare", Vector3(-20,0.04,-20), Vector3(20,0.12,18), Color(0.25,0.43,0.24))
	for i in range(12):
		var p := Vector3(-28 + (i%4)*5,0,-26 + int(i/4)*5)
		_add_tree(p)


func _spawn_pedestrians() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42026
	for i in range(18):
		var pedestrian := CharacterBody3D.new()
		pedestrian.set_script(load("res://scripts/npc.gd"))
		pedestrian.name = "Pedestrian_%02d" % i
		var side := -1.0 if i % 2 == 0 else 1.0
		var lane_z := rng.randf_range(-92.0, 92.0)
		var lane_x := rng.randf_range(-92.0, 92.0)
		if i % 4 < 2:
			pedestrian.position = Vector3(side * 5.7, 0.05, lane_z)
		else:
			pedestrian.position = Vector3(lane_x, 0.05, side * 5.7)
		add_child(pedestrian)


func _spawn_traffic() -> void:
	var car_script = load("res://scripts/traffic_car.gd")
	var paints := [Color("#b83d32"), Color("#e0d5bd"), Color("#315d7b"), Color("#d2a33c"), Color("#4c5550"), Color("#eeeeea")]
	for i in range(12):
		var car = car_script.new()
		car.name = "Traffic_%02d" % i
		car.speed = 4.0 + float(i % 4) * 0.8
		car.paint = paints[i % paints.size()]
		if i % 2 == 0:
			car.travel_axis = Vector3.RIGHT if i % 4 == 0 else Vector3.LEFT
			car.position = Vector3(-112.0 + float(i) * 18.0, 0.0, float((i % 5) - 2) * 24.0 + 1.7)
			car.rotation.y = PI / 2.0 if car.travel_axis.x > 0.0 else -PI / 2.0
		else:
			car.travel_axis = Vector3.BACK if i % 4 == 1 else Vector3.FORWARD
			car.position = Vector3(float((i % 5) - 2) * 24.0 - 1.7, 0.0, -112.0 + float(i) * 18.0)
			car.rotation.y = 0.0 if car.travel_axis.z < 0.0 else PI
		add_child(car)

func _create_mission_zone() -> void:
	mission_area = Area3D.new()
	mission_area.name = "MissionCheckpoint"
	mission_area.position = mission_checkpoints[0]
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 5.5
	collision.shape = sphere
	mission_area.add_child(collision)
	mission_area.body_entered.connect(_on_mission_area_entered)
	add_child(mission_area)
	mission_marker = Node3D.new()
	mission_marker.name = "MissionMarker"
	mission_marker.position = mission_checkpoints[0] + Vector3(0, 1.0, 0)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.05
	torus.outer_radius = 1.3
	ring.mesh = torus
	var marker_material := StandardMaterial3D.new()
	marker_material.albedo_color = Color("#f4c542")
	marker_material.emission_enabled = true
	marker_material.emission = Color("#d99b16")
	ring.material_override = marker_material
	mission_marker.add_child(ring)
	add_child(mission_marker)

func _on_mission_area_entered(body: Node3D) -> void:
	if (body != player and not (driving and body == taxi)) or mission_complete:
		return
	mission_stage += 1
	if mission_stage >= mission_checkpoints.size():
		mission_complete = true
		mission_label.text = "مبروك! أنهيت جولة أبو كبير — المهمة اكتملت"
		if is_instance_valid(mission_marker):
			mission_marker.queue_free()
			mission_marker = null
		return
	mission_area.position = mission_checkpoints[mission_stage]
	if is_instance_valid(mission_marker):
		mission_marker.position = mission_checkpoints[mission_stage] + Vector3(0, 1.0, 0)
	mission_label.text = "وصلت إلى: %s  |  الوجهة التالية: %s" % [mission_names[mission_stage - 1], mission_names[mission_stage]]

func _add_tree(p: Vector3) -> void:
	_add_cylinder("TreeTrunk", p+Vector3(0,1.2,0), 0.22, 2.4, Color(0.34,0.22,0.12))
	var crown := SphereMesh.new()
	crown.radius = 1.25
	crown.height = 2.5
	var n := MeshInstance3D.new()
	n.mesh = crown
	n.position = p+Vector3(0,3,0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.18,0.39,0.19)
	n.material_override = m
	add_child(n)

func _add_box(n: String, p: Vector3, s: Vector3, c: Color) -> void:
	var node := _box(n,p,s,c)
	add_child(node)
	var body := StaticBody3D.new()
	body.position = p
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = s
	col.shape = shape
	body.add_child(col)
	add_child(body)

func _box(n: String, p: Vector3, s: Vector3, c: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = n
	var mesh := BoxMesh.new()
	mesh.size = s
	node.mesh = mesh
	node.position = p
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 0.92
	node.material_override = mat
	return node

func _add_cylinder(n: String, p: Vector3, radius: float, height: float, c: Color) -> void:
	var node := MeshInstance3D.new()
	node.name = n
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	node.mesh = mesh
	node.position = p
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	node.material_override = mat
	add_child(node)

func _spawn_driveable_taxi() -> void:
	taxi = CharacterBody3D.new()
	taxi.set_script(load("res://scripts/drivable_car.gd"))
	taxi.name = "PlayerTaxi"
	taxi.position = Vector3(2.2, 0.1, 2.2)
	add_child(taxi)

func _toggle_vehicle() -> void:
	if not is_instance_valid(taxi) or not is_instance_valid(player):
		return
	if not driving and player.global_position.distance_to(taxi.global_position) < 4.5:
		driving = true
		player.visible = false
		player.set_physics_process(false)
		taxi.set_driving(true)
		interaction_button.text = "ترجل"
		mission_label.text = "أنت تقود الآن — استخدم دواسات القيادة"
		if is_instance_valid(accelerate_button):
			accelerate_button.visible = true
			brake_button.visible = true
	elif driving:
		driving = false
		taxi.set_driving(false)
		player.global_position = taxi.global_position + taxi.global_transform.basis.x * 2.4
		player.visible = true
		player.set_physics_process(true)
		var player_camera := player.get_node_or_null("CameraPivot/Camera3D") as Camera3D
		if player_camera: player_camera.current = true
		interaction_button.text = "اركب"
		mission_label.text = "يمكنك استكشاف المدينة سيراً أو بالسيارة"
		if is_instance_valid(accelerate_button):
			accelerate_button.visible = false
			brake_button.visible = false

func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(PLAYER_SCRIPT)
	player.name = "Player"
	player.position = Vector3(0,1,4)
	add_child(player)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	var ui_root := Control.new()
	ui_root.name = "UIRoot"
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ui_theme := Theme.new()
	ui_theme.default_font = ARABIC_FONT
	ui_theme.default_font_size = 22
	ui_root.theme = ui_theme
	ui_root.add_child(ui_root)
	add_child(hud)
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_RTL
	panel.position = Vector2(18,18)
	panel.custom_minimum_size = Vector2(300,78)
	ui_root.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var title := Label.new()
	title.text = "أبو كبير لايف  |  ABK LIFE"
	title.add_theme_font_size_override("font_size",22)
	v.add_child(title)
	mission_label = Label.new()
	mission_label.text = "مرحباً بك! استكشف المدينة — المهمة: زور ميدان المدينة"
	v.add_child(mission_label)
	var help := Label.new()
	help.text = "WASD / الأسهم للحركة • Shift للجري • Space للقفز"
	help.position = Vector2(18,104)
	ui_root.add_child(help)
	var map_container := SubViewportContainer.new()
	map_container.position = Vector2(1010, 18)
	map_container.size = Vector2(245, 190)
	map_container.stretch = true
	ui_root.add_child(map_container)
	var map_viewport := SubViewport.new()
	map_viewport.size = Vector2i(512, 400)
	map_viewport.world_3d = get_viewport().world_3d
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	map_container.add_child(map_viewport)
	minimap_camera = Camera3D.new()
	minimap_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	minimap_camera.size = 150.0
	minimap_camera.position = Vector3(0, 120, 0)
	minimap_camera.rotation_degrees = Vector3(-90, 0, 0)
	minimap_camera.current = true
	map_viewport.add_child(minimap_camera)
	var touch := HBoxContainer.new()
	touch.position = Vector2(18,560)
	ui_root.add_child(touch)
	for pair in [["◀","move_left"],["▲","move_forward"],["▼","move_back"],["▶","move_right"]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(62,62)
		b.button_down.connect(_touch_action.bind(pair[1],true))
		b.button_up.connect(_touch_action.bind(pair[1],false))
		touch.add_child(b)
	var jump := Button.new()
	jump.text = "قفز"
	jump.position = Vector2(1100,570)
	jump.custom_minimum_size = Vector2(110,70)
	jump.pressed.connect(func(): Input.action_press("jump"); get_tree().create_timer(0.15).timeout.connect(func(): Input.action_release("jump")))
	ui_root.add_child(jump)
	interaction_button = Button.new()
	interaction_button.text = "اركب"
	interaction_button.position = Vector2(850,570)
	interaction_button.custom_minimum_size = Vector2(110,70)
	interaction_button.pressed.connect(_toggle_vehicle)
	ui_root.add_child(interaction_button)
	speed_label = Label.new()
	speed_label.position = Vector2(850,520)
	speed_label.text = ""
	ui_root.add_child(speed_label)
	accelerate_button = Button.new()
	accelerate_button.text = "بنزين"
	accelerate_button.position = Vector2(1060, 470)
	accelerate_button.custom_minimum_size = Vector2(110, 70)
	accelerate_button.button_down.connect(_touch_action.bind("accelerate", true))
	accelerate_button.button_up.connect(_touch_action.bind("accelerate", false))
	accelerate_button.visible = false
	ui_root.add_child(accelerate_button)
	brake_button = Button.new()
	brake_button.text = "فرامل / خلف"
	brake_button.position = Vector2(930, 470)
	brake_button.custom_minimum_size = Vector2(120, 70)
	brake_button.button_down.connect(_touch_action.bind("brake", true))
	brake_button.button_up.connect(_touch_action.bind("brake", false))
	brake_button.visible = false
	ui_root.add_child(brake_button)
	var run := Button.new()
	run.text = "جري"
	run.position = Vector2(980,570)
	run.custom_minimum_size = Vector2(100,70)
	run.button_down.connect(func(): player.running = true)
	run.button_up.connect(func(): player.running = false)
	ui_root.add_child(run)

	var pause_button := Button.new()
	pause_button.text = "Ⅱ"
	pause_button.position = Vector2(340, 18)
	pause_button.custom_minimum_size = Vector2(72, 70)
	pause_button.pressed.connect(func(): settings_return_to_menu = false; _toggle_settings())
	ui_root.add_child(pause_button)
	settings_panel = PanelContainer.new()
	settings_panel.layout_direction = Control.LAYOUT_DIRECTION_RTL
	settings_panel.position = Vector2(440, 190)
	settings_panel.custom_minimum_size = Vector2(400, 300)
	settings_panel.visible = false
	settings_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	ui_root.add_child(settings_panel)
	var settings_box := VBoxContainer.new()
	settings_box.add_theme_constant_override("separation", 16)
	settings_panel.add_child(settings_box)
	var settings_title := Label.new()
	settings_title.text = "إعدادات اللعبة"
	settings_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_title.add_theme_font_size_override("font_size", 26)
	settings_box.add_child(settings_title)
	var quality_label := Label.new()
	quality_label.text = "جودة الرسومات"
	settings_box.add_child(quality_label)
	quality_option = OptionButton.new()
	quality_option.add_item("منخفضة — أداء أعلى", 0)
	quality_option.add_item("متوسطة — متوازنة", 1)
	quality_option.add_item("عالية — تفاصيل أكثر", 2)
	settings_box.add_child(quality_option)
	var apply_button := Button.new()
	apply_button.text = "تطبيق الجودة"
	apply_button.pressed.connect(_apply_quality)
	settings_box.add_child(apply_button)
	var resume_button := Button.new()
	resume_button.text = "متابعة اللعب"
	resume_button.pressed.connect(_toggle_settings)
	settings_box.add_child(resume_button)
	var menu_button := Button.new()
	menu_button.text = "القائمة الرئيسية"
	menu_button.pressed.connect(_return_to_main_menu)
	settings_box.add_child(menu_button)
	main_menu_panel = PanelContainer.new()
	main_menu_panel.layout_direction = Control.LAYOUT_DIRECTION_RTL
	main_menu_panel.position = Vector2(410, 115)
	main_menu_panel.size = Vector2(460, 490)
	main_menu_panel.custom_minimum_size = Vector2(460, 490)
	main_menu_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	ui_root.add_child(main_menu_panel)
	var menu_box := VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 18)
	main_menu_panel.add_child(menu_box)
	var game_title := Label.new()
	game_title.text = "ABK LIFE\nأبو كبير لايف"
	game_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_title.add_theme_font_size_override("font_size", 34)
	menu_box.add_child(game_title)
	var menu_subtitle := Label.new()
	menu_subtitle.text = "عيش يومك في شوارع أبو كبير"
	menu_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(menu_subtitle)
	var start_button := Button.new()
	start_button.text = "ابدأ اللعبة"
	start_button.custom_minimum_size = Vector2(400, 64)
	start_button.pressed.connect(_start_game)
	menu_box.add_child(start_button)
	var continue_button := Button.new()
	continue_button.text = "متابعة"
	continue_button.custom_minimum_size = Vector2(400, 64)
	continue_button.pressed.connect(_start_game)
	menu_box.add_child(continue_button)
	var menu_settings_button := Button.new()
	menu_settings_button.text = "الإعدادات"
	menu_settings_button.custom_minimum_size = Vector2(400, 64)
	menu_settings_button.pressed.connect(_open_settings_from_menu)
	menu_box.add_child(menu_settings_button)
	var exit_button := Button.new()
	exit_button.text = "خروج"
	exit_button.custom_minimum_size = Vector2(400, 64)
	exit_button.pressed.connect(_quit_game)
	menu_box.add_child(exit_button)

	var settings := ConfigFile.new()
	if settings.load("user://settings.cfg") == OK:
		quality_option.select(int(settings.get_value("video", "quality", 1)))
	else:
		quality_option.select(1)

func _touch_action(action: String, pressed: bool) -> void:
	if pressed: Input.action_press(action)
	else: Input.action_release(action)

func _load_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://save.cfg") == OK:
		player.position = cfg.get_value("player","position",player.position)
		player.rotation = cfg.get_value("player", "rotation", player.rotation)
		if is_instance_valid(taxi):
			taxi.position = cfg.get_value("vehicle", "taxi_position", taxi.position)
			taxi.rotation = cfg.get_value("vehicle", "taxi_rotation", taxi.rotation)
		mission_stage = int(cfg.get_value("progress", "mission_stage", 0))
		mission_complete = bool(cfg.get_value("progress", "square_mission_complete", mission_stage >= 3))
		mission_stage = clampi(mission_stage, 0, 3)
		if mission_stage > 0 and mission_stage < 3:
			mission_area.position = mission_checkpoints[mission_stage]
			mission_marker.position = mission_checkpoints[mission_stage] + Vector3(0, 1.0, 0)
		mission_label.text = "الجولة مكتملة — استكشف المدينة!" if mission_complete else "تم تحميل تقدمك — أكمل جولة المدينة!"
		if mission_complete and is_instance_valid(mission_marker):
			mission_marker.queue_free()
			mission_marker = null

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_game()

func _save_game() -> void:
	if not is_instance_valid(player): return
	var cfg := ConfigFile.new()
	cfg.set_value("player","position",player.position)
	cfg.set_value("player", "rotation", player.rotation)
	if is_instance_valid(taxi):
		cfg.set_value("vehicle", "taxi_position", taxi.position)
		cfg.set_value("vehicle", "taxi_rotation", taxi.rotation)
	cfg.set_value("progress", "square_mission_complete", mission_complete)
	cfg.set_value("progress", "mission_stage", mission_stage)
	cfg.save("user://save.cfg")

func _toggle_settings() -> void:
	if not is_instance_valid(settings_panel):
		return
	settings_panel.visible = not settings_panel.visible
	if settings_panel.visible:
		get_tree().paused = true
	elif settings_return_to_menu:
		main_menu_panel.visible = true
		get_tree().paused = true
	else:
		get_tree().paused = false

func _start_game() -> void:
	main_menu_panel.visible = false
	settings_panel.visible = false
	get_tree().paused = false

func _open_settings_from_menu() -> void:
	main_menu_panel.visible = false
	settings_return_to_menu = true
	settings_panel.visible = true
	get_tree().paused = true

func _return_to_main_menu() -> void:
	_save_game()
	settings_panel.visible = false
	main_menu_panel.visible = true
	settings_return_to_menu = true
	get_tree().paused = true

func _quit_game() -> void:
	_save_game()
	get_tree().quit()

func _apply_quality() -> void:
	var quality := quality_option.get_selected_id()
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if is_instance_valid(sun):
		sun.shadow_enabled = quality >= 1
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if is_instance_valid(env) and env.environment:
		env.environment.ambient_light_energy = 0.62 if quality == 0 else (0.78 if quality == 1 else 0.95)
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", quality)
	cfg.save("user://settings.cfg")
