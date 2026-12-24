class_name SmokeField
extends MeshInstance3D
## Dym objętościowy: symulacja powietrza na siatce 3D na karcie graficznej (shaders/smoke/smoke_sim.glsl)
## i rysowanie promieniami (shaders/smoke/smoke_render.gdshader).
##
## Dym jest gazem w polu prędkości: wylatuje z lufy, rozpręża się, kłębi, unosi, gdy jest ciepły,
## płynie z wiatrem (węzeł Wind) i opływa wozy oraz przeszkody. Jadący wóz pcha i rozgarnia dym,
## bo jego bryła zderzeń przesuwa powietrze w siatce.
##
## Obszar (domyślnie ok. 34 x 17 x 34 m, komórka 0,35 m) powstaje tam, gdzie pojawia się dym, i płynie z wiatrem
## razem z dymem (przesuwa się o całe komórki), więc dym nie dochodzi do jego ściany. Źródła dymu,
## które jeszcze działają (np. dymiąca lufa), zostają w obszarze. Gdy dym się rozwieje, obszar
## łagodnie znika. Kolejne strzały w pobliżu dodają dym do tego samego obszaru.
## Zasłona dymna z granatów (`screen = true`) ma osobne obszary: większe (ok. 80 x 20 x 80 m, komórka 0,55 m),
## dym trzyma się w nich kilka minut i zasłania także termowizję. Dym z działa trafia zawsze do zwykłych obszarów.
## Bez karty graficznej z RenderingDevice (np. testy bez okna) dymu nie ma, a `at()` zwraca null.
## Zasobami na karcie graficznej zajmuje się SmokeGpu (scripts/effects/smoke_gpu.gd).

const RENDER_SHADER := preload("res://shaders/smoke/smoke_render.gdshader")
## Najwięcej obszarów naraz (najstarszy łagodnie znika, gdy trzeba nowego).
const MAX_FIELDS := 6
## Najwięcej obszarów zasłony dymnej naraz (osobno od zwykłych).
const MAX_SCREEN_FIELDS := 3
## Wielkość obszaru zasłony dymnej (m) i jego komórka.
const SCREEN_SIZE := Vector3(80, 20, 80)
const SCREEN_CELL := 0.55
## Odległość (m), na jaką działające źródło dymu musi zostać od ściany, gdy obszar płynie z wiatrem.
const EMITTER_MARGIN := 6.0
## Jak długo (s) znika obszar, który nie jest już potrzebny.
const RETIRE_TIME := 5.0
## Wysokość siatki musi być wielokrotnością grupy roboczej shadera.
const GROUP_HEIGHT := 4
## Gęstość optyczna dymu (na metr przy gęstości 1). Ta sama w symulacji cieni i w rysowaniu.
const EXTINCTION := 1.5

## Rozmiar komórki siatki (m). Mniejsza = dokładniej, ale wolniej.
var cell_size := 0.35
## Iteracje liczenia ciśnienia (więcej = dym lepiej opływa przeszkody).
var pressure_iterations := 24
## Wypór ciepłego gazu (m/s² na jednostkę ciepła).
var buoyancy := 2.5
## Podtrzymanie zawirowań (kłębienie się dymu).
var vorticity := 1.2
## Nieregularne zawirowania z szumu (m/s²) i ich wielkość (1/m, 0,3 = kłęby po ok. 3 m).
var turbulence := 8.0
var turbulence_scale := 0.22
## Mieszanie dymu z powietrzem (m²/s): chmura rośnie i rzednie.
var mixing := 0.15
## Zanikanie (1/s): jasny dym, kurz, ciemny dym.
var smoke_fade := 0.035
var dust_fade := 0.05
var soot_fade := 0.04
## Jak szybko stygnie bardzo gorący gaz (świecący ogień w chmurze gaśnie w ok. 0,1 s).
var cooling := 14.0
## Szerokość pasa przy ścianach obszaru (m), w którym dym zanika (nierówno, z szumem).
var wall_fade := 4.0
## Prędkość opadania kurzu (m/s) i jak bardzo kurz ciągnie powietrze w dół.
var dust_settling := 0.12
var dust_weight := 0.3
## Ile sekund obszar czeka po zniknięciu źródeł dymu, zanim zacznie znikać.
var idle_lifetime := 30.0
## Obszar zasłony dymnej (granaty): dym zasłania termowizję i trzyma się dłużej.
var screen := false

static var _fields: Array = []
static var _noise := {}

var _cells := Vector3i.ZERO
var _corner := Vector3.ZERO
var _ground_y := 0.0
var _emitters: Array[Dictionary] = []
var _flash := {}
var _drift := Vector3.ZERO
## Jak daleko wiatr przesunął powietrze od powstania obszaru (plus losowy początek). Drobne kłęby
## z szumu płyną dokładnie tak, a nie TIME * wiatr (to przy zmiennym wietrze rozpędzało szum).
var _noise_drift := Vector3(randf(), randf(), randf()) * 200.0
var _shift := Vector3i.ZERO
var _seed := randf() * 100.0
var _retire := -1.0
var _idle := 0.0
var _time := 0.0
var _material: ShaderMaterial
var _sun: DirectionalLight3D
var _box_shape := BoxShape3D.new()
var _shape_bounds := {}
var _gpu: SmokeGpu
var _textures_bound := false


## Obszar dymu, który obejmuje `point`, albo nowy obszar o środku w `center` (poziomo) postawiony na ziemi.
## Zwraca null, gdy dymu nie da się symulować (brak RenderingDevice).
## `for_screen = true`: obszar zasłony dymnej z granatów (patrz opis klasy), `size` jest wtedy pomijany.
## Gdy obszarów jest już najwięcej, łagodnie znika ten, w którym najmniej się dzieje (bez źródeł dymu,
## najdłużej bezczynny), a nie po prostu najstarszy, więc świeży dym nie znika nagle.
static func at(world: Node, point: Vector3, center: Vector3, size := Vector3(33, 16, 33), for_screen := false) -> SmokeField:
	if RenderingServer.get_rendering_device() == null or not world.is_inside_tree():
		return null
	_fields = _fields.filter(func(other) -> bool: return is_instance_valid(other) and not other.is_queued_for_deletion())
	var active := _fields.filter(func(other) -> bool: return other._retire < 0.0 and other.screen == for_screen)
	for other in active:
		if other.contains(point):
			return other
	# Zwykły dym (strzał, kurz) w zasłonie dymnej trafia do jej obszaru: dwa nachodzące na siebie obszary
	# rysowałyby się jeden na drugim i dym z lufy prześwitywałby przez zasłonę.
	if not for_screen:
		for other in _fields:
			if other._retire < 0.0 and other.screen and other.contains(point, 3.0):
				return other
	if active.size() >= (MAX_SCREEN_FIELDS if for_screen else MAX_FIELDS):
		var quietest: SmokeField = active[0]
		for other: SmokeField in active:
			if other._quietness() > quietest._quietness():
				quietest = other
		quietest._start_retiring()
	var field := SmokeField.new()
	if for_screen:
		field._make_screen()
		size = SCREEN_SIZE
	field._setup(world, center, size)
	_fields.append(field)
	return field


## Błysk światła (np. wystrzał): rozświetla dym w każdym obszarze w pobliżu.
static func flash_all(point: Vector3, color: Color, energy: float, light_range: float, duration: float) -> void:
	for field in _fields:
		if is_instance_valid(field) and field.contains(point, -light_range * 2.0):
			field._flash = {position = point, color = color * energy, range = light_range,
					time = duration, duration = duration}


## Czy punkt jest w obszarze, z zapasem `margin` od ścian (ujemny zapas = także trochę poza obszarem).
func contains(point: Vector3, margin := 7.0) -> bool:
	var local := point - _corner
	var size := Vector3(_cells) * cell_size
	return local.x > margin and local.z > margin and local.x < size.x - margin and local.z < size.z - margin \
			and local.y > -2.0 and local.y < size.y - margin * 0.5


## Źródło dymu: odcinek `from`-`to` o promieniu `radius`, który przez `duration` s dodaje dym i nadaje prędkość.
## Klucze `settings`:
## - from, to (Vector3, świat), radius (m), duration (s),
## - velocity (m/s), spread (prędkość od osi odcinka na boki), push (0..1, jak mocno narzuca prędkość),
## - smoke, dust, soot, heat (ile na sekundę), flat (1 = rozchodzi się tylko poziomo, np. podmuch po ziemi),
## - jitter (losowe zawirowania, m/s), expand (rozprężanie gazu, 1/s), fade_out (źródło słabnie do końca),
## - seed (dowolna liczba): inny układ kłębów w tym źródle (podaj losową, żeby każdy strzał był inny),
## - delay (s): źródło zaczyna działać dopiero po tym czasie,
## - follow (Node3D): źródło jedzie z węzłem (from/to w jego układzie, `velocity` obraca się razem z nim).
##   Gdy węzeł wyjedzie z obszaru (np. wóz jedzie z dymiącą lufą), źródło przechodzi do obszaru, w którym jest.
func add_emitter(settings: Dictionary) -> void:
	var emitter := settings.duplicate()
	emitter.age = -float(settings.get("delay", 0.0))
	if emitter.has("follow"):
		var node: Node3D = emitter.follow
		var to_local := node.global_transform.affine_inverse()
		emitter.local_from = to_local * (emitter.from as Vector3)
		emitter.local_to = to_local * (emitter.get("to", emitter.from) as Vector3)
		emitter.local_velocity = to_local.basis * (emitter.get("velocity", Vector3.ZERO) as Vector3)
	_add_prepared(emitter)


func _add_prepared(emitter: Dictionary) -> void:
	_emitters.append(emitter)
	# Za dużo źródeł: wypada to, któremu zostało najmniej czasu (jego dymu prawie już nie przybywa),
	# a nie najstarsze (to mogłoby być np. dymiące długo miejsce trafienia).
	while _emitters.size() > SmokeGpu.MAX_EMITTERS:
		var weakest := 0
		var least := INF
		for i in _emitters.size():
			var left: float = float(_emitters[i].get("duration", 0.1)) - float(_emitters[i].age)
			if left < least:
				least = left
				weakest = i
		_emitters.remove_at(weakest)
	_idle = 0.0


## Ustawienia zasłony dymnej: dym z czerwonego fosforu rzednie wolno (zasłona trzyma się kilka minut),
## a obszar czeka dłużej, zanim zniknie.
func _make_screen() -> void:
	screen = true
	cell_size = SCREEN_CELL
	pressure_iterations = 20
	# Zasłonę podtrzymują dymiące kawałki fosforu na ziemi, więc dym, który odpłynął z wiatrem, może rzednąć.
	smoke_fade = 0.03
	mixing = 0.2
	vorticity = 2.0
	turbulence = 10.0
	turbulence_scale = 0.3
	wall_fade = 16.0
	idle_lifetime = 120.0


func _setup(world: Node, center: Vector3, size: Vector3) -> void:
	name = "SmokeField"
	# Wymiary siatki są wielokrotnością bloku zajętości (i grupy roboczej w pionie, też 4).
	var block := float(maxi(SmokeGpu.OCCUPANCY_BLOCK, GROUP_HEIGHT))
	_cells = Vector3i((size / cell_size / block).ceil() * block)
	_ground_y = _ground_height(world, center)
	var extent := Vector3(_cells) * cell_size
	_corner = Vector3(center.x - extent.x * 0.5, _ground_y - 1.0, center.z - extent.z * 0.5)
	_sun = _find_sun(world)

	var box := BoxMesh.new()
	box.size = extent
	mesh = box
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Obszar skacze o całe komórki razem z danymi na karcie: wygładzanie ruchu rozjechałoby jedno z drugim.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_material = ShaderMaterial.new()
	_material.shader = RENDER_SHADER
	# Rysowany przed innymi przezroczystymi efektami, więc ogień, iskry i smuga są widoczne w dymie.
	_material.render_priority = -1
	_material.set_shader_parameter(&"billow_noise", _detail_noise(true))
	_material.set_shader_parameter(&"wisp_noise", _detail_noise(false))
	_material.set_shader_parameter(&"domain_size", extent)
	_material.set_shader_parameter(&"extinction", EXTINCTION)
	_material.set_shader_parameter(&"occupancy_block", cell_size * SmokeGpu.OCCUPANCY_BLOCK)
	_material.set_shader_parameter(&"thermal_block", 1.0 if screen else 0.0)
	if screen:
		# Większa komórka: dłuższy krok promienia wystarcza, a obszar jest większy.
		_material.set_shader_parameter(&"step_length", 0.3)
		_material.set_shader_parameter(&"wall_soft", 14.0)
		_material.set_shader_parameter(&"detail_strength", 1.0)
		_material.set_shader_parameter(&"smoke_albedo", Vector3(0.8, 0.79, 0.77))
	material_override = _material
	# Obszar stoi w świecie, nawet gdy dodano go jako dziecko ruchomego węzła (np. wieży).
	top_level = true
	world.add_child(self)
	global_position = _corner + extent * 0.5
	_gpu = SmokeGpu.create(_cells, pressure_iterations)


func _exit_tree() -> void:
	_fields.erase(self)
	# Materiał przestaje używać tekstur, zanim karta graficzna je zwolni.
	visible = false
	_material.set_shader_parameter(&"scalars", null)
	_material.set_shader_parameter(&"light", null)
	_material.set_shader_parameter(&"occupancy", null)
	material_override = null
	if _gpu:
		_gpu.release()
		_gpu = null


func _process(delta: float) -> void:
	if _gpu == null or not _gpu.ready:
		return
	if not _textures_bound:
		_material.set_shader_parameter(&"scalars", _gpu.scalars_view)
		_material.set_shader_parameter(&"light", _gpu.light_view)
		_material.set_shader_parameter(&"occupancy", _gpu.occupancy_view)
		_textures_bound = true
	var dt := minf(delta, 1.0 / 30.0)
	if dt <= 0.0:
		# Gra zatrzymana (np. Engine.time_scale = 0): dym stoi, ale dalej jest rysowany.
		_update_material(0.0)
		return
	_time += dt
	if _retire >= 0.0:
		_retire += dt
		_material.set_shader_parameter(&"fade", 1.0 - _retire / RETIRE_TIME)
		if _retire >= RETIRE_TIME:
			queue_free()
			return
	var emitter_data := _pack_emitters(dt)
	if emitter_data.is_empty():
		_idle += dt
		if _idle > idle_lifetime and _retire < 0.0:
			_start_retiring()
	_follow_wind(dt)
	var box_data := _pack_obstacles()
	var params := _pack_params(dt, int(emitter_data.size() / (SmokeGpu.EMITTER_FLOATS * 4.0)),
			int(box_data.size() / (SmokeGpu.BOX_FLOATS * 4.0)))
	_gpu.step(params, emitter_data, box_data)
	_update_material(dt)
	visible = true


## Jak mało dzieje się w obszarze: bezczynny długo = dużo, z działającymi źródłami = mało (najmłodsze najmniej).
func _quietness() -> float:
	if _emitters.is_empty():
		return 1000.0 + _idle
	return _time - 100.0 * _emitters.size()


## Obszar przestaje przyjmować dym i łagodnie znika.
func _start_retiring() -> void:
	_retire = 0.0
	_emitters.clear()


## Obszar płynie z wiatrem (poziomo, o całe komórki), ale nie zostawia za sobą działających źródeł dymu.
func _follow_wind(dt: float) -> void:
	var wind := Wind.velocity()
	_noise_drift += wind * dt
	_drift += Vector3(wind.x, 0.0, wind.z) * dt
	_shift = Vector3i.ZERO
	for axis in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		var cells := int(_drift[axis] / cell_size)
		if cells == 0:
			continue
		if _keeps_emitters(axis, cells):
			_shift[axis] = cells
			_drift[axis] -= cells * cell_size
		else:
			_drift[axis] = clampf(_drift[axis], -cell_size, cell_size)
	if _shift != Vector3i.ZERO:
		_corner += Vector3(_shift) * cell_size
		global_position = _corner + Vector3(_cells) * cell_size * 0.5


## Czy po przesunięciu o `cells` komórek wzdłuż osi żadne działające źródło nie zbliży się do ściany
## bardziej niż na EMITTER_MARGIN (źródło, które już jest bliżej, nie może się jeszcze bardziej oddalić).
func _keeps_emitters(axis: int, cells: int) -> bool:
	var size := _cells[axis] * cell_size
	for emitter in _emitters:
		for key in ["from", "to"]:
			var point: Vector3 = emitter.get(key, emitter.from)
			if emitter.has("follow") and is_instance_valid(emitter.follow):
				point = (emitter.follow as Node3D).global_transform * (emitter["local_" + key] as Vector3)
			var before := point[axis] - _corner[axis]
			var after := before - cells * cell_size
			var gap_before := minf(before, size - before)
			var gap_after := minf(after, size - after)
			if gap_after < EMITTER_MARGIN and gap_after < gap_before:
				return false
	return true


func _update_material(dt: float) -> void:
	_material.set_shader_parameter(&"corner", _corner)
	_material.set_shader_parameter(&"noise_drift", _noise_drift)
	if is_instance_valid(_sun):
		_material.set_shader_parameter(&"sun_direction", _sun.global_basis.z.normalized())
		_material.set_shader_parameter(&"sun_color", _sun.light_color)
		_material.set_shader_parameter(&"sun_energy", _sun.light_energy)
	var flash_color := Color.BLACK
	if not _flash.is_empty():
		_flash.time -= dt
		var strength := clampf(_flash.time / _flash.duration, 0.0, 1.0)
		flash_color = _flash.color * strength * strength * strength
		_material.set_shader_parameter(&"flash_position", Vector4(_flash.position.x, _flash.position.y,
				_flash.position.z, _flash.range))
		if _flash.time <= 0.0:
			_flash = {}
	_material.set_shader_parameter(&"flash_color", Vector3(flash_color.r, flash_color.g, flash_color.b))


func _pack_params(dt: float, emitter_count: int, box_count: int) -> PackedByteArray:
	var wind := Wind.velocity()
	var sun_direction := _sun.global_basis.z.normalized() if is_instance_valid(_sun) else Vector3(0.3, 0.8, 0.5).normalized()
	var bytes := PackedInt32Array([_cells.x, _cells.y, _cells.z, emitter_count,
			box_count, _shift.x, _shift.y, _shift.z]).to_byte_array()
	bytes.append_array(PackedFloat32Array([
		_corner.x, _corner.y, _corner.z, cell_size,
		wind.x, wind.y, wind.z, dt,
		sun_direction.x, sun_direction.y, sun_direction.z, _ground_y,
		buoyancy, vorticity, smoke_fade, cooling,
		dust_settling, 0.5, dust_fade, EXTINCTION,
		soot_fade, _time, wall_fade, 0.04,
		turbulence, turbulence_scale, _seed, dust_weight,
		mixing, _noise_drift.x, _noise_drift.y, _noise_drift.z,
	]).to_byte_array())
	return bytes


func _pack_emitters(dt: float) -> PackedByteArray:
	var data := PackedFloat32Array()
	var alive: Array[Dictionary] = []
	for emitter in _emitters:
		var duration: float = emitter.get("duration", 0.1)
		if emitter.age >= duration:
			continue
		if emitter.age < 0.0:
			emitter.age += dt
			alive.append(emitter)
			continue
		var from: Vector3 = emitter.from
		var to: Vector3 = emitter.get("to", from)
		var velocity: Vector3 = emitter.get("velocity", Vector3.ZERO)
		if emitter.has("follow"):
			if not is_instance_valid(emitter.follow):
				continue
			var node: Node3D = emitter.follow
			from = node.global_transform * (emitter.local_from as Vector3)
			to = node.global_transform * (emitter.local_to as Vector3)
			velocity = node.global_basis * (emitter.local_velocity as Vector3)
			# Węzeł wyjechał z obszaru: źródło przechodzi do obszaru, w którym teraz jest.
			if _retire < 0.0 and not contains(from, 2.0):
				var next := SmokeField.at(get_parent(), from, from, Vector3(33, 16, 33), screen)
				if next and next != self:
					next._add_prepared(emitter)
					continue
		# Krótkie źródła działają przynajmniej przez jeden krok, a dym nie zależy od liczby klatek.
		var share := minf(dt, duration - emitter.age) / dt
		var strength: float = share * (1.0 - emitter.age / duration if emitter.get("fade_out", false) else 1.0)
		emitter.age += dt
		alive.append(emitter)
		data.append_array([from.x, from.y, from.z, emitter.get("radius", 1.0)])
		data.append_array([to.x, to.y, to.z, emitter.get("push", 0.0) * share])
		data.append_array([velocity.x, velocity.y, velocity.z, emitter.get("spread", 0.0)])
		data.append_array([emitter.get("smoke", 0.0) * strength, emitter.get("dust", 0.0) * strength,
				emitter.get("soot", 0.0) * strength, emitter.get("heat", 0.0) * strength])
		data.append_array([emitter.get("flat", 0.0), emitter.get("jitter", 0.0), emitter.get("expand", 0.0) * share,
				emitter.get("seed", 0.0)])
	_emitters = alive
	return data.to_byte_array()


## Bryły zderzeń w obszarze (wozy, przeszkody) jako obrócone prostopadłościany z prędkością.
func _pack_obstacles() -> PackedByteArray:
	var extent := Vector3(_cells) * cell_size
	_box_shape.size = extent
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _box_shape
	query.transform = Transform3D(Basis.IDENTITY, _corner + extent * 0.5)
	query.collide_with_areas = false
	var hits := get_world_3d().direct_space_state.intersect_shape(query, 32)
	var boxes: Array = []
	for hit in hits:
		var body := hit.collider as CollisionObject3D
		if body == null:
			continue
		var linear := Vector3.ZERO
		var angular := Vector3.ZERO
		var pivot := body.global_position
		if body is RigidBody3D:
			linear = (body as RigidBody3D).linear_velocity
			angular = (body as RigidBody3D).angular_velocity
			pivot = body.global_transform * (body as RigidBody3D).center_of_mass
		for child in body.get_children():
			var collision := child as CollisionShape3D
			if collision == null or collision.disabled or collision.shape == null:
				continue
			var local := _local_bounds(collision.shape)
			# Ziemię załatwia wysokość terenu, a drobiazgi (łuski) nie poruszają dymu.
			if local.size.x > 200.0 or local.size.z > 200.0 or local.size.length() < 0.4:
				continue
			var xform := collision.global_transform
			boxes.append({
				center = xform * local.get_center(), axes = xform.basis, half = local.size * 0.5,
				linear = linear, angular = angular, pivot = pivot,
				distance = (xform.origin - global_position).length(),
			})
	boxes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	var data := PackedFloat32Array()
	for box in boxes.slice(0, SmokeGpu.MAX_BOXES):
		var axes: Basis = box.axes
		var half: Vector3 = box.half
		var center: Vector3 = box.center
		data.append_array([center.x, center.y, center.z, 0.0])
		for axis in 3:
			var direction := axes[axis]
			var unit := direction.normalized()
			data.append_array([unit.x, unit.y, unit.z, half[axis] * direction.length()])
		for v: Vector3 in [box.linear, box.angular, box.pivot]:
			data.append_array([v.x, v.y, v.z, 0.0])
	return data.to_byte_array()


func _local_bounds(shape: Shape3D) -> AABB:
	if not _shape_bounds.has(shape):
		_shape_bounds[shape] = shape.get_debug_mesh().get_aabb()
	return _shape_bounds[shape]


# --- Pomocnicze ---

## Wysokość ziemi pod punktem: najniższa nieruchoma bryła na pionowej linii (nie dach celu ani rampa).
static func _ground_height(world: Node, center: Vector3) -> float:
	var space := world.get_viewport().find_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 30.0, center + Vector3.DOWN * 60.0)
	var excluded: Array[RID] = []
	var ground := center.y - 2.0
	for _attempt in 8:
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		if hit.collider is StaticBody3D:
			ground = hit.position.y
		excluded.append(hit.rid)
	return ground


static func _find_sun(world: Node) -> DirectionalLight3D:
	for light: DirectionalLight3D in world.get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if light.visible:
			return light
	return null


## Szum 3D do drobnych kłębów na brzegach dymu (siatka symulacji ma pół metra):
## kanał komórkowy daje okrągłe kłęby, a zwykły szum postrzępione pasma.
static func _detail_noise(billows: bool) -> NoiseTexture3D:
	var key := 1 if billows else 0
	if _noise.has(key):
		return _noise[key]
	var noise := FastNoiseLite.new()
	noise.seed = 7 + key
	if billows:
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		noise.frequency = 1.0 / 9.0
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 2
	else:
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 1.0 / 12.0
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 3
	var texture := NoiseTexture3D.new()
	texture.width = 64
	texture.height = 64
	texture.depth = 64
	texture.seamless = true
	texture.normalize = true
	texture.invert = billows
	texture.noise = noise
	_noise[key] = texture
	return texture
