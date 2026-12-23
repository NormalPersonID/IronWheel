class_name SmokeField
extends MeshInstance3D
## Dym objętościowy: symulacja powietrza na siatce 3D na karcie graficznej (shaders/smoke/smoke_sim.glsl)
## i rysowanie promieniami (shaders/smoke/smoke_render.gdshader).
##
## Dym jest gazem w polu prędkości: wylatuje z lufy, rozpręża się, kłębi, unosi, gdy jest ciepły,
## płynie z wiatrem (węzeł Wind) i opływa wozy oraz przeszkody. Jadący wóz pcha i rozgarnia dym,
## bo jego bryła zderzeń przesuwa powietrze w siatce.
##
## Obszar (domyślnie 48 x 22 x 48 m, komórka 0,5 m) stoi w miejscu, w którym powstał dym, i znika sam,
## gdy dym się rozwieje. Kolejne strzały w pobliżu dodają dym do tego samego obszaru.
## Bez karty graficznej z RenderingDevice (np. testy bez okna) dymu nie ma, a `at()` zwraca null.

const SIM_SHADER := preload("res://shaders/smoke/smoke_sim.glsl")
const RENDER_SHADER := preload("res://shaders/smoke/smoke_render.gdshader")
const PASSES: Array[StringName] = [&"obstacles", &"curl", &"advect_velocity", &"divergence", &"jacobi",
		&"project", &"advect_scalars", &"correct_scalars", &"light"]
## Najwięcej obszarów naraz (najstarszy znika, gdy trzeba nowego).
const MAX_FIELDS := 4
const MAX_EMITTERS := 24
const MAX_BOXES := 16
const GROUP := [8, 4, 8]
const EMITTER_FLOATS := 20
const BOX_FLOATS := 28
## Gęstość optyczna dymu (na metr przy gęstości 1). Ta sama w symulacji cieni i w rysowaniu.
const EXTINCTION := 1.5

## Rozmiar komórki siatki (m). Mniejsza = dokładniej, ale wolniej.
var cell_size := 0.5
## Iteracje liczenia ciśnienia (więcej = dym lepiej opływa przeszkody).
var pressure_iterations := 24
## Wypór ciepłego gazu (m/s² na jednostkę ciepła).
var buoyancy := 4.0
## Podtrzymanie zawirowań (kłębienie się dymu).
var vorticity := 1.0
## Zanikanie (1/s): jasny dym, kurz, ciemny dym.
var smoke_fade := 0.03
var dust_fade := 0.035
var soot_fade := 0.03
## Prędkość opadania kurzu (m/s).
var dust_settling := 0.12
## Ile sekund obszar czeka po zniknięciu źródeł dymu, zanim się usunie.
var idle_lifetime := 40.0

static var _fields: Array = []
static var _noise := {}

var _cells := Vector3i.ZERO
var _corner := Vector3.ZERO
var _ground_y := 0.0
var _emitters: Array[Dictionary] = []
var _flash := {}
var _bounds := AABB()
var _idle := 0.0
var _time := 0.0
var _material: ShaderMaterial
var _scalars_texture := Texture3DRD.new()
var _light_texture := Texture3DRD.new()
var _sun: DirectionalLight3D
var _box_shape := BoxShape3D.new()
var _shape_bounds := {}

# Zasoby na karcie graficznej (tworzone i zwalniane w wątku renderowania).
var _rd: RenderingDevice
var _gpu_ready := false
var _textures := {}
var _buffers := {}
var _shaders := {}
var _pipelines := {}
var _sets := {}
var _sampler: RID


## Obszar dymu, który obejmuje `point`, albo nowy obszar o środku w `center` (poziomo) postawiony na ziemi.
## Zwraca null, gdy dymu nie da się symulować (brak RenderingDevice).
static func at(world: Node, point: Vector3, center: Vector3, size := Vector3(48, 22, 48)) -> SmokeField:
	if RenderingServer.get_rendering_device() == null or not world.is_inside_tree():
		return null
	_fields = _fields.filter(func(field) -> bool: return is_instance_valid(field) and not field.is_queued_for_deletion())
	for field in _fields:
		if field.contains(point):
			return field
	if _fields.size() >= MAX_FIELDS:
		(_fields.pop_front() as SmokeField).queue_free()
	var field := SmokeField.new()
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
## - follow (Node3D): źródło jedzie z węzłem (from/to w jego układzie).
func add_emitter(settings: Dictionary) -> void:
	var emitter := settings.duplicate()
	emitter.age = 0.0
	if emitter.has("follow"):
		var node: Node3D = emitter.follow
		emitter.local_from = node.global_transform.affine_inverse() * (emitter.from as Vector3)
		emitter.local_to = node.global_transform.affine_inverse() * (emitter.get("to", emitter.from) as Vector3)
	_emitters.append(emitter)
	while _emitters.size() > MAX_EMITTERS:
		_emitters.pop_front()
	var reach := maxf(emitter.get("radius", 1.0), maxf((emitter.get("velocity", Vector3.ZERO) as Vector3).length(),
			emitter.get("spread", 0.0)) * 0.6) + 4.0
	var from: Vector3 = (emitter.from as Vector3) - _corner
	var to: Vector3 = (emitter.get("to", emitter.from) as Vector3) - _corner
	var box := AABB(from, Vector3.ZERO).expand(to).grow(reach)
	_bounds = box if _bounds.size == Vector3.ZERO else _bounds.merge(box)
	_idle = 0.0


func _setup(world: Node, center: Vector3, size: Vector3) -> void:
	name = "SmokeField"
	_cells = Vector3i((size / cell_size).ceil())
	_cells.y = int(ceil(_cells.y / float(GROUP[1]))) * GROUP[1]
	_ground_y = _ground_height(world, center)
	var extent := Vector3(_cells) * cell_size
	_corner = Vector3(center.x - extent.x * 0.5, _ground_y - 1.0, center.z - extent.z * 0.5)
	_sun = _find_sun(world)

	var box := BoxMesh.new()
	box.size = extent
	mesh = box
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	_material = ShaderMaterial.new()
	_material.shader = RENDER_SHADER
	# Rysowany przed innymi przezroczystymi efektami, więc ogień, iskry i smuga są widoczne w dymie.
	_material.render_priority = -1
	_material.set_shader_parameter(&"scalars", _scalars_texture)
	_material.set_shader_parameter(&"light", _light_texture)
	_material.set_shader_parameter(&"billow_noise", _detail_noise(true))
	_material.set_shader_parameter(&"wisp_noise", _detail_noise(false))
	_material.set_shader_parameter(&"domain_size", extent)
	_material.set_shader_parameter(&"extinction", EXTINCTION)
	material_override = _material
	world.add_child(self)
	global_position = _corner + extent * 0.5
	_rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_gpu_create)


func _exit_tree() -> void:
	_fields.erase(self)
	_scalars_texture.texture_rd_rid = RID()
	_light_texture.texture_rd_rid = RID()
	if _rd:
		var rids: Array[RID] = []
		rids.append_array(_textures.values())
		rids.append_array(_buffers.values())
		rids.append_array(_shaders.values())
		rids.append(_sampler)
		_rd = null
		RenderingServer.call_on_render_thread(SmokeField._gpu_free.bind(rids, RenderingServer.get_rendering_device()))


func _process(delta: float) -> void:
	if not _gpu_ready:
		return
	if _scalars_texture.texture_rd_rid != _textures.scalars_a:
		_scalars_texture.texture_rd_rid = _textures.scalars_a
		_light_texture.texture_rd_rid = _textures.light
	var dt := minf(delta, 1.0 / 30.0)
	_time += dt
	var emitter_data := _pack_emitters(dt)
	if emitter_data.is_empty():
		_idle += dt
		if _idle > idle_lifetime:
			queue_free()
			return
	var box_data := _pack_obstacles()
	var params := _pack_params(dt, int(emitter_data.size() / (EMITTER_FLOATS * 4.0)), int(box_data.size() / (BOX_FLOATS * 4.0)))
	RenderingServer.call_on_render_thread(_gpu_step.bind(params, emitter_data, box_data))
	_update_material(dt)
	visible = true


func _update_material(dt: float) -> void:
	var extent := Vector3(_cells) * cell_size
	var wind := Wind.velocity()
	_bounds = _bounds.grow((5.0 + wind.length()) * dt).intersection(AABB(Vector3.ZERO, extent))
	_material.set_shader_parameter(&"bounds_min", _bounds.position)
	_material.set_shader_parameter(&"bounds_max", _bounds.end)
	if is_instance_valid(_sun):
		_material.set_shader_parameter(&"sun_direction", _sun.global_basis.z.normalized())
		_material.set_shader_parameter(&"sun_color", _sun.light_color)
		_material.set_shader_parameter(&"sun_energy", _sun.light_energy)
	var flash_color := Color.BLACK
	if not _flash.is_empty():
		_flash.time -= dt
		var strength := clampf(_flash.time / _flash.duration, 0.0, 1.0)
		flash_color = _flash.color * strength * strength
		_material.set_shader_parameter(&"flash_position", Vector4(_flash.position.x, _flash.position.y,
				_flash.position.z, _flash.range))
		if _flash.time <= 0.0:
			_flash = {}
	_material.set_shader_parameter(&"flash_color", Vector3(flash_color.r, flash_color.g, flash_color.b))


func _pack_params(dt: float, emitter_count: int, box_count: int) -> PackedByteArray:
	var wind := Wind.velocity()
	var sun_direction := _sun.global_basis.z.normalized() if is_instance_valid(_sun) else Vector3(0.3, 0.8, 0.5).normalized()
	var bytes := PackedInt32Array([_cells.x, _cells.y, _cells.z, emitter_count, box_count, 0, 0, 0]).to_byte_array()
	bytes.append_array(PackedFloat32Array([
		_corner.x, _corner.y, _corner.z, cell_size,
		wind.x, wind.y, wind.z, dt,
		sun_direction.x, sun_direction.y, sun_direction.z, _ground_y,
		buoyancy, vorticity, smoke_fade, 10.0,
		dust_settling, 0.35, dust_fade, EXTINCTION,
		soot_fade, _time, 3.0, 0.12,
	]).to_byte_array())
	return bytes


func _pack_emitters(dt: float) -> PackedByteArray:
	var data := PackedFloat32Array()
	var alive: Array[Dictionary] = []
	for emitter in _emitters:
		var duration: float = emitter.get("duration", 0.1)
		if emitter.age >= duration:
			continue
		var from: Vector3 = emitter.from
		var to: Vector3 = emitter.get("to", from)
		if emitter.has("follow"):
			if not is_instance_valid(emitter.follow):
				continue
			var node: Node3D = emitter.follow
			from = node.global_transform * (emitter.local_from as Vector3)
			to = node.global_transform * (emitter.local_to as Vector3)
		# Krótkie źródła działają przynajmniej przez jeden krok, a dym nie zależy od liczby klatek.
		var share := minf(dt, duration - emitter.age) / dt
		var strength: float = share * (1.0 - emitter.age / duration if emitter.get("fade_out", false) else 1.0)
		emitter.age += dt
		alive.append(emitter)
		var velocity: Vector3 = emitter.get("velocity", Vector3.ZERO)
		data.append_array([from.x, from.y, from.z, emitter.get("radius", 1.0)])
		data.append_array([to.x, to.y, to.z, emitter.get("push", 0.0) * share])
		data.append_array([velocity.x, velocity.y, velocity.z, emitter.get("spread", 0.0)])
		data.append_array([emitter.get("smoke", 0.0) * strength, emitter.get("dust", 0.0) * strength,
				emitter.get("soot", 0.0) * strength, emitter.get("heat", 0.0) * strength])
		data.append_array([emitter.get("flat", 0.0), emitter.get("jitter", 0.0), emitter.get("expand", 0.0) * share, 0.0])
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
	for box in boxes.slice(0, MAX_BOXES):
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


# --- Wątek renderowania ---

func _gpu_create() -> void:
	var rd := RenderingServer.get_rendering_device()
	for pass_name in PASSES:
		var shader := rd.shader_create_from_spirv(SIM_SHADER.get_spirv(pass_name))
		_shaders[pass_name] = shader
		_pipelines[pass_name] = rd.compute_pipeline_create(shader)
	for texture_name in [&"velocity_a", &"velocity_b", &"scalars_a", &"scalars_b", &"scalars_c", &"curl",
			&"obstacles", &"light"]:
		_textures[texture_name] = _make_texture(rd, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for texture_name in [&"pressure_a", &"pressure_b", &"divergence"]:
		_textures[texture_name] = _make_texture(rd, RenderingDevice.DATA_FORMAT_R32_SFLOAT)
	for texture: RID in _textures.values():
		rd.texture_clear(texture, Color(0, 0, 0, 0), 0, 1, 0, 1)
	_buffers.params = rd.uniform_buffer_create(128)
	_buffers.emitters = rd.storage_buffer_create(MAX_EMITTERS * EMITTER_FLOATS * 4)
	_buffers.boxes = rd.storage_buffer_create(MAX_BOXES * BOX_FLOATS * 4)
	var sampler_state := RDSamplerState.new()
	sampler_state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler_state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler_state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	sampler_state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	sampler_state.repeat_w = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_sampler = rd.sampler_create(sampler_state)

	var t := _textures
	_sets.obstacles = _uniform_set(rd, &"obstacles", [[2, _buffers.boxes], [3, "image", t.obstacles]])
	_sets.curl = _uniform_set(rd, &"curl", [[3, "sampler", t.velocity_a], [4, "image", t.curl]])
	_sets.advect_velocity = _uniform_set(rd, &"advect_velocity", [[1, _buffers.emitters],
			[3, "sampler", t.velocity_a], [4, "sampler", t.curl], [5, "sampler", t.scalars_a],
			[6, "image", t.obstacles], [7, "image", t.velocity_b]])
	_sets.divergence = _uniform_set(rd, &"divergence", [[1, _buffers.emitters], [3, "sampler", t.velocity_b],
			[4, "image", t.obstacles], [5, "image", t.divergence]])
	_sets.jacobi_ab = _uniform_set(rd, &"jacobi", [[3, "image", t.pressure_a], [4, "image", t.pressure_b],
			[5, "image", t.divergence], [6, "image", t.obstacles]])
	_sets.jacobi_ba = _uniform_set(rd, &"jacobi", [[3, "image", t.pressure_b], [4, "image", t.pressure_a],
			[5, "image", t.divergence], [6, "image", t.obstacles]])
	_sets.project = _uniform_set(rd, &"project", [[3, "sampler", t.velocity_b], [4, "image", t.pressure_a],
			[5, "image", t.obstacles], [6, "image", t.velocity_a]])
	_sets.advect_scalars = _uniform_set(rd, &"advect_scalars", [[3, "sampler", t.scalars_a],
			[4, "sampler", t.velocity_a], [5, "image", t.scalars_b]])
	_sets.correct_scalars = _uniform_set(rd, &"correct_scalars", [[1, _buffers.emitters],
			[3, "sampler", t.scalars_a], [4, "sampler", t.scalars_b], [5, "sampler", t.velocity_a],
			[6, "image", t.obstacles], [7, "image", t.scalars_c]])
	_sets.light = _uniform_set(rd, &"light", [[3, "sampler", t.scalars_c], [4, "image", t.scalars_a],
			[5, "image", t.light]])
	_gpu_ready = true


func _make_texture(rd: RenderingDevice, data_format: RenderingDevice.DataFormat) -> RID:
	var texture_format := RDTextureFormat.new()
	texture_format.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	texture_format.width = _cells.x
	texture_format.height = _cells.y
	texture_format.depth = _cells.z
	texture_format.format = data_format
	texture_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT \
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	return rd.texture_create(texture_format, RDTextureView.new())


## `bindings`: [nr, bufor] albo [nr, "image"/"sampler", tekstura]. Wiązanie 0 to zawsze parametry.
func _uniform_set(rd: RenderingDevice, pass_name: StringName, bindings: Array) -> RID:
	var uniforms: Array[RDUniform] = []
	var params := RDUniform.new()
	params.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	params.binding = 0
	params.add_id(_buffers.params)
	uniforms.append(params)
	for binding: Array in bindings:
		var uniform := RDUniform.new()
		uniform.binding = binding[0]
		if binding.size() == 2:
			uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			uniform.add_id(binding[1])
		elif binding[1] == "sampler":
			uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			uniform.add_id(_sampler)
			uniform.add_id(binding[2])
		else:
			uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			uniform.add_id(binding[2])
		uniforms.append(uniform)
	return rd.uniform_set_create(uniforms, _shaders[pass_name], 0)


func _gpu_step(params: PackedByteArray, emitters: PackedByteArray, boxes: PackedByteArray) -> void:
	var rd := RenderingServer.get_rendering_device()
	rd.buffer_update(_buffers.params, 0, params.size(), params)
	if not emitters.is_empty():
		rd.buffer_update(_buffers.emitters, 0, emitters.size(), emitters)
	if not boxes.is_empty():
		rd.buffer_update(_buffers.boxes, 0, boxes.size(), boxes)
	var groups := Vector3i(ceili(_cells.x / float(GROUP[0])), ceili(_cells.y / float(GROUP[1])), ceili(_cells.z / float(GROUP[2])))
	var list := rd.compute_list_begin()
	var steps: Array = [[&"obstacles", &"obstacles"], [&"curl", &"curl"], [&"advect_velocity", &"advect_velocity"],
			[&"divergence", &"divergence"]]
	for _i in int(pressure_iterations * 0.5):
		steps.append([&"jacobi", &"jacobi_ab"])
		steps.append([&"jacobi", &"jacobi_ba"])
	steps.append_array([[&"project", &"project"], [&"advect_scalars", &"advect_scalars"],
			[&"correct_scalars", &"correct_scalars"], [&"light", &"light"]])
	for step: Array in steps:
		rd.compute_list_bind_compute_pipeline(list, _pipelines[step[0]])
		rd.compute_list_bind_uniform_set(list, _sets[step[1]], 0)
		rd.compute_list_dispatch(list, groups.x, groups.y, groups.z)
		rd.compute_list_add_barrier(list)
	rd.compute_list_end()


static func _gpu_free(rids: Array[RID], rd: RenderingDevice) -> void:
	for rid in rids:
		if rid.is_valid():
			rd.free_rid(rid)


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
