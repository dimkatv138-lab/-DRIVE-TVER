extends Node3D

# DRIVE TVER — мобильный 3D-прототип городского вождения.
const CAR_SPEED_MAX := 34.0
const SPEED_LIMIT := 50.0
var speed := 0.0
var fines := 0
var money := 5000
var traffic_light_state := 0 # 0 зелёный, 1 жёлтый, 2 красный
var light_timer := 0.0
var car: Node3D
var camera: Camera3D
var hud: Label
var light_label: Label
var notice_label: Label
var traffic_cars: Array[Node3D] = []
var fined_this_red := false
var steering := 0.0
var gas_pressed := false
var brake_pressed := false
var left_pressed := false
var right_pressed := false
var speeding_timer := 0.0
var collision_cooldown := 0.0
var lamps: Array[MeshInstance3D] = []
var notice_timer := 0.0

func _ready() -> void:
    _build_world()
    _build_car()
    _build_ui()
    _spawn_traffic()
    _set_signal_lamps()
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

    # Условная городская застройка вдоль улицы.
    for i in range(22):
        var z := -float(i) * 11.0
        var h := 7.0 + float((i * 7) % 8)
        var w := 5.0 + float(i % 3)
        var c := Color(0.72, 0.67, 0.56) if i % 2 == 0 else Color(0.63, 0.69, 0.73)
        _box("Building", Vector3(-11.0, h / 2.0, z), Vector3(w, h, 7.0), c)
        _box("Building", Vector3(11.0, h / 2.0, z - 5.0), Vector3(w, h + 2.0, 7.0), c)

    _box("CrossRoad", Vector3(0, 0.015, -65), Vector3(18, 0.03, 14), Color(0.16, 0.17, 0.18))
    _box("StopLine", Vector3(0, 0.06, -57), Vector3(11.5, 0.035, 0.35), Color.WHITE)
    _make_traffic_light()
    _box("SpeedSignPole", Vector3(-6.0, 1.7, -34), Vector3(0.12, 3.4, 0.12), Color(0.2, 0.2, 0.2))
    _box("SpeedSign", Vector3(-6.0, 3.0, -34), Vector3(0.9, 0.9, 0.12), Color.WHITE)

func _make_traffic_light() -> void:
    _box("SignalPole", Vector3(7.0, 3.0, -59), Vector3(0.18, 6.0, 0.18), Color(0.12, 0.12, 0.12))
    _box("SignalHousing", Vector3(7.0, 5.6, -59), Vector3(0.8, 2.1, 0.55), Color(0.08, 0.08, 0.08))
    lamps.append(_sphere("GreenLamp", Vector3(7.0, 6.25, -58.68), 0.22, Color(0.08, 0.22, 0.08)))
    lamps.append(_sphere("YellowLamp", Vector3(7.0, 5.6, -58.68), 0.22, Color(0.22, 0.18, 0.04)))
    lamps.append(_sphere("RedLamp", Vector3(7.0, 4.95, -58.68), 0.22, Color(0.22, 0.04, 0.04)))

func _set_signal_lamps() -> void:
    var colors := [Color(0.1, 1.0, 0.18), Color(1.0, 0.78, 0.05), Color(1.0, 0.08, 0.05)]
    for i in range(lamps.size()):
        var mat := StandardMaterial3D.new()
        mat.albedo_color = colors[i] if i == traffic_light_state else colors[i] * 0.18
        mat.emission_enabled = i == traffic_light_state
        mat.emission = colors[i] if i == traffic_light_state else Color.BLACK
        mat.emission_energy_multiplier = 1.5
        lamps[i].material_override = mat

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
    hud.add_theme_color_override("font_shadow_color", Color.BLACK)
    hud.add_theme_constant_override("shadow_offset_x", 2)
    hud.add_theme_constant_override("shadow_offset_y", 2)
    layer.add_child(hud)

    light_label = Label.new()
    light_label.position = Vector2(22, 112)
    light_label.add_theme_font_size_override("font_size", 24)
    light_label.add_theme_color_override("font_color", Color.WHITE)
    layer.add_child(light_label)

    notice_label = Label.new()
    notice_label.position = Vector2(22, 165)
    notice_label.add_theme_font_size_override("font_size", 22)
    notice_label.add_theme_color_override("font_color", Color.YELLOW)
    layer.add_child(notice_label)

    _add_hold_button(layer, "◀", Vector2(28, 545), Vector2(105, 105), "left")
    _add_hold_button(layer, "▶", Vector2(145, 545), Vector2(105, 105), "right")
    _add_hold_button(layer, "ГАЗ", Vector2(1080, 520), Vector2(150, 90), "gas")
    _add_hold_button(layer, "ТОРМОЗ", Vector2(1080, 620), Vector2(150, 75), "brake")

func _add_hold_button(layer: CanvasLayer, caption: String, pos: Vector2, button_size: Vector2, action: String) -> void:
    var b := Button.new()
    b.text = caption
    b.position = pos
    b.size = button_size
    b.add_theme_font_size_override("font_size", 25)
    b.modulate = Color(1, 1, 1, 0.88)
    layer.add_child(b)
    b.button_down.connect(func(): _set_control(action, true))
    b.button_up.connect(func(): _set_control(action, false))
    b.mouse_exited.connect(func():
        if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
            _set_control(action, false)
    )

func _set_control(action: String, pressed: bool) -> void:
    match action:
        "gas": gas_pressed = pressed
        "brake": brake_pressed = pressed
        "left": left_pressed = pressed
        "right": right_pressed = pressed

func _physics_process(delta: float) -> void:
    _read_controls(delta)
    light_timer += delta
    if light_timer >= 8.0:
        light_timer = 0.0
        traffic_light_state = (traffic_light_state + 1) % 3
        fined_this_red = false
        _set_signal_lamps()

    var old_z := car.position.z
    car.position.z -= speed * delta
    car.position.x = clampf(car.position.x + steering * 5.0 * delta, -4.2, 4.2)
    car.rotation.y = lerpf(car.rotation.y, -steering * 0.12, delta * 5.0)

    if traffic_light_state == 2 and not fined_this_red and old_z > -57.0 and car.position.z <= -57.0:
        _give_fine("Проезд на красный: штраф 1 000 ₽", 1000)
        fined_this_red = true

    for other in traffic_cars:
        other.position.z += (5.0 + speed * 0.18) * delta
        if other.position.z > car.position.z + 35.0:
            other.position.z = car.position.z - 190.0 - randf() * 40.0
        if other.position.distance_to(car.position) < 2.5 and collision_cooldown <= 0.0:
            speed = 0.0
            collision_cooldown = 2.0
            _give_fine("Столкновение: штраф 500 ₽", 500)

    collision_cooldown = maxf(0.0, collision_cooldown - delta)
    if speed * 3.6 > SPEED_LIMIT:
        speeding_timer += delta
        if speeding_timer >= 2.0:
            speeding_timer = 0.0
            _give_fine("Превышение скорости: штраф 500 ₽", 500)
    else:
        speeding_timer = 0.0

    if notice_timer > 0.0:
        notice_timer -= delta
        if notice_timer <= 0.0:
            notice_label.text = ""
    _update_hud()

func _read_controls(delta: float) -> void:
    var accelerating := gas_pressed or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
    var braking := brake_pressed or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
    steering = float(right_pressed or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(left_pressed or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
    if accelerating:
        speed = minf(speed + 12.0 * delta, CAR_SPEED_MAX)
    elif braking:
        speed = maxf(speed - 24.0 * delta, 0.0)
    else:
        speed = move_toward(speed, 0.0, 3.0 * delta)

func _give_fine(reason: String, amount: int) -> void:
    fines += 1
    money -= amount
    notice_label.text = reason
    notice_timer = 3.0

func _update_hud() -> void:
    if hud == null:
        return
    hud.text = "DRIVE TVER\nСкорость: %d км/ч\nБаланс: %d ₽   Штрафы: %d\nЛимит: %d км/ч" % [roundi(speed * 3.6), money, fines, int(SPEED_LIMIT)]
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

func _sphere(n: String, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name = n
    mesh.position = pos
    var shape := SphereMesh.new()
    shape.radius = radius
    shape.height = radius * 2.0
    mesh.mesh = shape
    mesh.material_override = _material(color)
    add_child(mesh)
    return mesh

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
