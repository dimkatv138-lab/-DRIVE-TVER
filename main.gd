extends Node3D

# DRIVE TVER — небольшой 3D-прототип вождения по городу.
const ROAD_LENGTH := 260.0
const CAR_SPEED_MAX := 34.0
var speed := 0.0
var fines := 0
var money := 5000
var traffic_light_state := 0 # 0 зелёный, 1 жёлтый, 2 красный
var light_timer := 0.0
var car: Node3D
var camera: Camera3D
var hud: Label
var light_label: Label
var traffic_cars: Array[Node3D] = []
var previous_z := 0.0
var fined_this_red := false
var steering := 0.0

func _ready() -> void:
    _build_world()
    _build_car()
    _build_ui()
    _spawn_traffic()
    _update_hud()

func _build_world() -> void:
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.72, 0.78, 0.88)
    env.ambient_light_energy = 0.8
    world_env.environment = env
    add_child(world_env)

    _box("Ground", Vector3(0, -0.35, -100), Vector3(90, 0.5, 300), Color(0.25, 0.48, 0.25))
    _box("Road", Vector3(0, -0.04, -100), Vector3(12, 0.12, 300), Color(0.13, 0.14, 0.16))
    for x in [-3.0, 3.0]:
        _box("Sidewalk", Vector3(x * 2.6, 0.08, -100), Vector3(3.5, 0.25, 300), Color(0.55, 0.55, 0.52))
    for z in range(-245, 20, 12):
        _box("LaneMark", Vector3(0, 0.035, float(z)), Vector3(0.16, 0.025, 5.0), Color(0.92, 0.9, 0.72))

    # Простые городские дома по обеим сторонам дороги.
    for i in range(22):
        var z := -float(i) * 11.0
        var h := 7.0 + float((i * 7) % 8)
        var w := 5.0 + float(i % 3)
        var c := Color(0.72, 0.67, 0.56) if i % 2 == 0 else Color(0.63, 0.69, 0.73)
        _box("Building", Vector3(-11.0, h / 2.0, z), Vector3(w, h, 7.0), c)
        _box("Building", Vector3(11.0, h / 2.0, z - 5.0), Vector3(w, h + 2.0, 7.0), c)

    # Перекрёсток и стоп-линия.
    _box("CrossRoad", Vector3(0, 0.015, -65), Vector3(18, 0.03, 14), Color(0.16, 0.17, 0.18))
    _box("StopLine", Vector3(0, 0.06, -57), Vector3(11.5, 0.035, 0.35), Color.WHITE)
    _make_traffic_light()

func _make_traffic_light() -> void:
    _box("SignalPole", Vector3(7.0, 3.0, -59), Vector3(0.18, 6.0, 0.18), Color(0.12, 0.12, 0.12))
    _box("SignalHousing", Vector3(7.0, 5.6, -59), Vector3(0.8, 2.1, 0.55), Color(0.08, 0.08, 0.08))
    _sphere("GreenLamp", Vector3(7.0, 6.25, -58.68), 0.22, Color.GREEN)
    _sphere("YellowLamp", Vector3(7.0, 5.6, -58.68), 0.22, Color.YELLOW)
    _sphere("RedLamp", Vector3(7.0, 4.95, -58.68), 0.22, Color.RED)

func _build_car() -> void:
    car = Node3D.new()
    car.position = Vector3(0, 0.2, 5)
    add_child(car)
    _box_child(car, "CarBody", Vector3(0, 0.65, 0), Vector3(1.9, 0.75, 4.0), Color(0.08, 0.32, 0.82))
    _box_child(car, "Cabin", Vector3(0, 1.25, -0.25), Vector3(1.5, 0.7, 1.9), Color(0.12, 0.18, 0.22))
    for x in [-0.98, 0.98]:
        for z in [-1.25, 1.25]:
            _cylinder_child(car, Vector3(x, 0.38, z), 0.38, 0.22, Color(0.035, 0.035, 0.04))
    camera = Camera3D.new()
    camera.position = Vector3(0, 5.2, 9.5)
    camera.rotation_degrees = Vector3(-20, 0, 0)
    car.add_child(camera)
    camera.current = true

func _spawn_traffic() -> void:
    var colors := [Color(0.8, 0.15, 0.12), Color(0.85, 0.75, 0.12), Color(0.15, 0.55, 0.25), Color(0.7, 0.7, 0.72)]
    for i in range(9):
        var other := Node3D.new()
        other.position = Vector3(-2.0 if i % 2 == 0 else 2.0, 0.15, -18.0 - float(i) * 24.0)
        add_child(other)
        _box_child(other, "TrafficCar", Vector3(0, 0.6, 0), Vector3(1.7, 0.7, 3.6), colors[i % colors.size()])
        traffic_cars.append(other)

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    hud = Label.new()
    hud.position = Vector2(22, 18)
    hud.add_theme_font_size_override("font_size", 25)
    hud.add_theme_color_override("font_color", Color.WHITE)
    layer.add_child(hud)
    light_label = Label.new()
    light_label.position = Vector2(22, 112)
    light_label.add_theme_font_size_override("font_size", 24)
    light_label.add_theme_color_override("font_color", Color.WHITE)
    layer.add_child(light_label)
    var help := Label.new()
    help.text = "Управление: W/↑ — газ   S/↓ — тормоз   A/D или ←/→ — руль"
    help.position = Vector2(22, 665)
    help.add_theme_font_size_override("font_size", 17)
    help.add_theme_color_override("font_color", Color.WHITE)
    layer.add_child(help)

func _physics_process(delta: float) -> void:
    _read_controls(delta)
    light_timer += delta
    if light_timer >= 8.0:
        light_timer = 0.0
        traffic_light_state = (traffic_light_state + 1) % 3
        fined_this_red = false
    var old_z := car.position.z
    car.position.z -= speed * delta
    car.position.x = clampf(car.position.x + steering * 5.0 * delta, -4.2, 4.2)
    car.rotation.y = lerpf(car.rotation.y, -steering * 0.12, delta * 5.0)

    # Штраф за пересечение стоп-линии на красный сигнал.
    if traffic_light_state == 2 and not fined_this_red and old_z > -57.0 and car.position.z <= -57.0:
        fines += 1
        money -= 1000
        fined_this_red = true
        _update_hud()

    # Движение встречных/попутных машин по простому циклу.
    for other in traffic_cars:
        other.position.z += (5.0 + speed * 0.18) * delta
        if other.position.z > car.position.z + 35.0:
            other.position.z = car.position.z - 190.0 - randf() * 40.0
        if other.position.distance_to(car.position) < 2.3:
            speed = minf(speed, 0.0)
    _update_hud()

func _read_controls(delta: float) -> void:
    var accelerating := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
    var braking := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
    steering = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
    if accelerating:
        speed = minf(speed + 12.0 * delta, CAR_SPEED_MAX)
    elif braking:
        speed = maxf(speed - 24.0 * delta, 0.0)
    else:
        speed = move_toward(speed, 0.0, 3.0 * delta)

func _update_hud() -> void:
    if hud == null:
        return
    hud.text = "DRIVE TVER\nСкорость: %d км/ч\nБаланс: %d ₽   Штрафы: %d" % [roundi(speed * 3.6), money, fines]
    var states := ["ЗЕЛЁНЫЙ", "ЖЁЛТЫЙ", "КРАСНЫЙ"]
    light_label.text = "Светофор: " + states[traffic_light_state]

func _box(n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.name = n
    body.position = pos
    var mesh := MeshInstance3D.new()
    var shape := BoxMesh.new()
    shape.size = size
    mesh.mesh = shape
    mesh.material_override = _material(color)
    body.add_child(mesh)
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    collision.shape = box
    body.add_child(collision)
    add_child(body)

func _box_child(parent: Node3D, n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    var mesh := MeshInstance3D.new()
    mesh.name = n
    mesh.position = pos
    var shape := BoxMesh.new()
    shape.size = size
    mesh.mesh = shape
    mesh.material_override = _material(color)
    parent.add_child(mesh)

func _sphere(n: String, pos: Vector3, radius: float, color: Color) -> void:
    var mesh := MeshInstance3D.new()
    mesh.name = n
    mesh.position = pos
    var shape := SphereMesh.new()
    shape.radius = radius
    shape.height = radius * 2.0
    mesh.mesh = shape
    mesh.material_override = _material(color)
    add_child(mesh)

func _cylinder_child(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color) -> void:
    var mesh := MeshInstance3D.new()
    mesh.position = pos
    var shape := CylinderMesh.new()
    shape.top_radius = radius
    shape.bottom_radius = radius
    shape.height = height
    mesh.mesh = shape
    mesh.rotation_degrees.z = 90
    mesh.material_override = _material(color)
    parent.add_child(mesh)

func _material(color: Color) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    return mat
