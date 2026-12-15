extends Node3D
class_name ABKOSMCity

const CENTER_LAT := 30.7252
const CENTER_LON := 31.6709
const METERS_PER_LAT := 111320.0
const METERS_PER_LON := 95500.0

var road_count := 0
var building_count := 0
var poi_count := 0
var mission_points: Array[Vector3] = []
var mission_names: Array[String] = []

func build_from_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("features"):
		push_warning("OSM dataset is missing or invalid; using fallback city blockout.")
		return false
	var roads := Node3D.new()
	roads.name = "OSMRoadNetwork"
	add_child(roads)
	var buildings := Node3D.new()
	buildings.name = "OSMBuildings"
	add_child(buildings)
	var landmarks := Node3D.new()
	landmarks.name = "OSMLandmarks"
	add_child(landmarks)
	var feature_index := 0
	for feature in parsed.features:
		feature_index += 1
		if feature_index % 48 == 0:
			await get_tree().process_frame
		if typeof(feature) != TYPE_DICTIONARY:
			continue
		var tags: Dictionary = feature.get("properties", {})
		var geometry: Dictionary = feature.get("geometry", {})
		var coordinates = geometry.get("coordinates", [])
		var kind := str(geometry.get("type", ""))
		if kind == "LineString" and tags.has("highway"):
			_add_road(roads, _coords_to_points(coordinates), str(tags.get("highway", "residential")), str(tags.get("name:ar", tags.get("name", ""))))
		elif kind == "Polygon" and tags.has("building") and coordinates.size() > 0:
			var outline: Array = _coords_to_points(coordinates[0])
			if outline.size() >= 4:
				_add_building(buildings, outline, tags)
				if tags.has("amenity") or tags.has("shop") or tags.has("tourism"):
					_add_way_poi(landmarks, outline, tags)
		elif kind == "Point" and (tags.has("amenity") or tags.has("shop") or tags.has("tourism")):
			var p: Array = coordinates
			_add_poi(landmarks, {"lon": p[0], "lat": p[1]}, tags)
	return road_count > 0

func _to_local(lat: float, lon: float) -> Vector3:
	return Vector3((lon - CENTER_LON) * METERS_PER_LON, 0.0, -(lat - CENTER_LAT) * METERS_PER_LAT)

func _add_road(parent: Node3D, geometry: Array, kind: String, road_name: String) -> void:
	var width := 5.5
	if kind in ["primary", "trunk", "secondary"]:
		width = 8.0
	elif kind in ["tertiary", "unclassified"]:
		width = 6.2
	elif kind in ["service", "footway", "path", "pedestrian"]:
		width = 2.2
	for i in range(geometry.size() - 1):
		var a_data: Dictionary = geometry[i]
		var b_data: Dictionary = geometry[i + 1]
		var a := _to_local(float(a_data.lat), float(a_data.lon))
		var b := _to_local(float(b_data.lat), float(b_data.lon))
		var delta := b - a
		var length := delta.length()
		if length < 0.5 or length > 250.0:
			continue
		var segment := StaticBody3D.new()
		var mesh_node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, 0.10, length)
		mesh_node.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#414448") if width > 3.0 else Color("#77736b")
		mat.roughness = 0.98
		mesh_node.material_override = mat
		segment.add_child(mesh_node)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, 0.18, length)
		collision.shape = shape
		segment.add_child(collision)
		segment.collision_layer = 2
		segment.collision_mask = 0
		segment.position = (a + b) * 0.5
		segment.position.y = 0.015
		segment.rotation.y = atan2(delta.x, delta.z)
		parent.add_child(segment)
		road_count += 1
	if not road_name.is_empty() and geometry.size() > 1:
		var mid: Dictionary = geometry[int(geometry.size() / 2)]
		var road_label := Label3D.new()
		road_label.text = road_name
		road_label.position = _to_local(float(mid.lat), float(mid.lon)) + Vector3(0, 0.35, 0)
		road_label.font_size = 26
		road_label.outline_size = 5
		parent.add_child(road_label)

func _add_building(parent: Node3D, geometry: Array, tags: Dictionary) -> void:
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for point in geometry:
		var p := _to_local(float(point.lat), float(point.lon))
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	var sx := max_x - min_x
	var sz := max_z - min_z
	if sx < 2.2 or sz < 2.2 or sx > 55.0 or sz > 55.0:
		return
	var levels := int(str(tags.get("building:levels", "3")).to_float())
	var height := clampf(float(levels) * 3.1, 3.5, 24.0)
	if tags.has("height"):
		height = clampf(str(tags.height).to_float(), 3.5, 28.0)
	var body := StaticBody3D.new()
	var mesh_node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(sx, height, sz)
	mesh_node.mesh = mesh
	var palette := [Color("#d8c8ae"), Color("#c9b99f"), Color("#e0d3bd"), Color("#b9aa93"), Color("#d2c4aa")]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = palette[abs(int(tags.get("id", building_count))) % palette.size()]
	mat.roughness = 0.94
	mesh_node.material_override = mat
	mesh_node.position.y = height * 0.5
	body.add_child(mesh_node)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(sx, height, sz)
	collision.shape = shape
	collision.position.y = height * 0.5
	body.add_child(collision)
	body.position = Vector3((min_x + max_x) * 0.5, 0.0, (min_z + max_z) * 0.5)
	parent.add_child(body)
	building_count += 1

func _add_poi(parent: Node3D, element: Dictionary, tags: Dictionary) -> void:
	var p := _to_local(float(element.get("lat", CENTER_LAT)), float(element.get("lon", CENTER_LON)))
	var marker := Node3D.new()
	marker.position = p
	if mission_points.size() < 24:
		mission_points.append(p + Vector3(0, 0.8, 0))
		mission_names.append(str(tags.get("name:ar", tags.get("name", tags.get("shop", tags.get("amenity", "مكان"))))))
	var pole := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.18
	mesh.bottom_radius = 0.18
	mesh.height = 2.4
	pole.mesh = mesh
	pole.position.y = 1.2
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#d4a62a")
	pole.material_override = material
	marker.add_child(pole)
	var label := Label3D.new()
	label.font = load("res://assets/NotoSansArabic.ttf")
	label.text = str(tags.get("name:ar", tags.get("name", tags.get("shop", tags.get("amenity", "مكان")))))
	label.position.y = 2.7
	label.font_size = 30
	label.outline_size = 6
	marker.add_child(label)
	parent.add_child(marker)
	poi_count += 1

func get_mission_points() -> Array[Vector3]:
	return mission_points.duplicate()

func get_mission_names() -> Array[String]:
	return mission_names.duplicate()

func _add_way_poi(parent: Node3D, geometry: Array, tags: Dictionary) -> void:
	var mid: Dictionary = geometry[int(geometry.size() / 2)]
	var element := {"lat": mid.lat, "lon": mid.lon}
	_add_poi(parent, element, tags)

func _coords_to_points(coords: Array) -> Array:
	var points: Array = []
	for coordinate in coords:
		if coordinate is Array and coordinate.size() >= 2:
			points.append({"lon": coordinate[0], "lat": coordinate[1]})
	return points
