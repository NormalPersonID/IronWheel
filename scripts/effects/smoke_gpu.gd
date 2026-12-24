class_name SmokeGpu
extends RefCounted
## Zasoby jednego obszaru dymu (SmokeField) na karcie graficznej: tekstury 3D, bufory i przejścia
## shadera obliczeniowego shaders/smoke/smoke_sim.glsl.
##
## Karty graficznej wolno używać tylko w wątku renderowania. Godot może renderować w osobnym wątku,
## więc wszystkie polecenia idą przez RenderingServer.call_on_render_thread i wykonują się później.
## Dlatego:
## - polecenie trzyma ten obiekt przy życiu (jest argumentem), więc usunięcie węzła w międzyczasie
##   niczego nie psuje,
## - `ready` staje się true dopiero, gdy tekstury i ich widoki (`scalars_view`, `light_view`,
##   `occupancy_view`) istnieją.
##   Wcześniej nie wolno ich dawać materiałowi, bo Godot podstawiłby pustą teksturę 2D.

const SIM_SHADER := preload("res://shaders/smoke/smoke_sim.glsl")
const PASSES: Array[StringName] = [&"obstacles", &"curl", &"advect_velocity", &"divergence", &"jacobi",
		&"project", &"advect_scalars", &"correct_scalars", &"light", &"occupancy"]
const GROUP := Vector3i(8, 4, 8)
const MAX_EMITTERS := 160
const MAX_BOXES := 16
const EMITTER_FLOATS := 20
const BOX_FLOATS := 28
const PARAMS_BYTES := 160
## Zgrubna siatka zajętości: jedna komórka na 4 x 4 x 4 komórki symulacji.
const OCCUPANCY_BLOCK := 4

## Ustawione w wątku renderowania, czytane w głównym.
var ready := false
## Widoki tekstur dla materiału: dym (r dym, g kurz, b sadza, a ciepło) i światło (x słońce, y niebo).
var scalars_view := Texture3DRD.new()
var light_view := Texture3DRD.new()
## Zgrubna siatka: największa gęstość dymu w bloku (rysowanie przeskakuje puste bloki).
var occupancy_view := Texture3DRD.new()

var _cells: Vector3i
var _pressure_iterations: int
var _textures := {}
var _buffers := {}
var _shaders := {}
var _pipelines := {}
var _sets := {}
var _sampler: RID


static func create(cells: Vector3i, pressure_iterations: int) -> SmokeGpu:
	var gpu := SmokeGpu.new()
	gpu._cells = cells
	gpu._pressure_iterations = pressure_iterations
	RenderingServer.call_on_render_thread(SmokeGpu._build.bind(gpu))
	return gpu


## Jeden krok symulacji. Dane są już spakowane (patrz SmokeField._pack_*).
func step(params: PackedByteArray, emitters: PackedByteArray, boxes: PackedByteArray) -> void:
	RenderingServer.call_on_render_thread(SmokeGpu._step.bind(self, params, emitters, boxes))


## Zwalnia wszystko na karcie. Materiał musi już nie używać `scalars_view` i `light_view`.
func release() -> void:
	ready = false
	RenderingServer.call_on_render_thread(SmokeGpu._release.bind(self))


# --- Wątek renderowania ---

static func _build(gpu: SmokeGpu) -> void:
	var rd := RenderingServer.get_rendering_device()
	for pass_name in PASSES:
		var shader := rd.shader_create_from_spirv(SIM_SHADER.get_spirv(pass_name))
		gpu._shaders[pass_name] = shader
		gpu._pipelines[pass_name] = rd.compute_pipeline_create(shader)
	for texture_name in [&"velocity_a", &"velocity_b", &"scalars_a", &"scalars_b", &"scalars_c", &"curl",
			&"obstacles", &"light"]:
		gpu._textures[texture_name] = gpu._make_texture(rd, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for texture_name in [&"pressure_a", &"pressure_b", &"divergence"]:
		gpu._textures[texture_name] = gpu._make_texture(rd, RenderingDevice.DATA_FORMAT_R32_SFLOAT)
	gpu._textures.occupancy = gpu._make_texture(rd, RenderingDevice.DATA_FORMAT_R32_SFLOAT, gpu._occupancy_cells())
	for texture: RID in gpu._textures.values():
		rd.texture_clear(texture, Color(0, 0, 0, 0), 0, 1, 0, 1)
	gpu._buffers.params = rd.uniform_buffer_create(PARAMS_BYTES)
	gpu._buffers.emitters = rd.storage_buffer_create(MAX_EMITTERS * EMITTER_FLOATS * 4)
	gpu._buffers.boxes = rd.storage_buffer_create(MAX_BOXES * BOX_FLOATS * 4)
	var sampler_state := RDSamplerState.new()
	sampler_state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler_state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler_state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	sampler_state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	sampler_state.repeat_w = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	gpu._sampler = rd.sampler_create(sampler_state)
	gpu._build_sets(rd)
	# Jesteśmy w wątku renderowania, więc widoki powstają od razu (nie czekają na kolejkę).
	gpu.scalars_view.texture_rd_rid = gpu._textures.scalars_a
	gpu.light_view.texture_rd_rid = gpu._textures.light
	gpu.occupancy_view.texture_rd_rid = gpu._textures.occupancy
	gpu.ready = true


func _build_sets(rd: RenderingDevice) -> void:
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
	_sets.occupancy = _uniform_set(rd, &"occupancy", [[3, "image", t.scalars_a], [4, "image", t.occupancy]])


func _occupancy_cells() -> Vector3i:
	# Dzielenie całkowite jest tu zamierzone (zaokrąglenie w górę do pełnych bloków).
	@warning_ignore("integer_division")
	return (_cells + Vector3i.ONE * (OCCUPANCY_BLOCK - 1)) / OCCUPANCY_BLOCK


func _make_texture(rd: RenderingDevice, data_format: RenderingDevice.DataFormat, size := Vector3i.ZERO) -> RID:
	if size == Vector3i.ZERO:
		size = _cells
	var texture_format := RDTextureFormat.new()
	texture_format.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	texture_format.width = size.x
	texture_format.height = size.y
	texture_format.depth = size.z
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


static func _step(gpu: SmokeGpu, params: PackedByteArray, emitters: PackedByteArray, boxes: PackedByteArray) -> void:
	if gpu._textures.is_empty():
		return
	var rd := RenderingServer.get_rendering_device()
	rd.buffer_update(gpu._buffers.params, 0, params.size(), params)
	if not emitters.is_empty():
		rd.buffer_update(gpu._buffers.emitters, 0, emitters.size(), emitters)
	if not boxes.is_empty():
		rd.buffer_update(gpu._buffers.boxes, 0, boxes.size(), boxes)
	var groups := _groups(gpu._cells)
	var steps: Array = [[&"obstacles", &"obstacles"], [&"curl", &"curl"], [&"advect_velocity", &"advect_velocity"],
			[&"divergence", &"divergence"]]
	for _i in int(gpu._pressure_iterations * 0.5):
		steps.append([&"jacobi", &"jacobi_ab"])
		steps.append([&"jacobi", &"jacobi_ba"])
	steps.append_array([[&"project", &"project"], [&"advect_scalars", &"advect_scalars"],
			[&"correct_scalars", &"correct_scalars"], [&"light", &"light"]])
	steps.append([&"occupancy", &"occupancy", _groups(gpu._occupancy_cells())])
	var list := rd.compute_list_begin()
	for pass_step: Array in steps:
		var pass_groups: Vector3i = pass_step[2] if pass_step.size() > 2 else groups
		rd.compute_list_bind_compute_pipeline(list, gpu._pipelines[pass_step[0]])
		rd.compute_list_bind_uniform_set(list, gpu._sets[pass_step[1]], 0)
		rd.compute_list_dispatch(list, pass_groups.x, pass_groups.y, pass_groups.z)
		rd.compute_list_add_barrier(list)
	rd.compute_list_end()


static func _groups(cells: Vector3i) -> Vector3i:
	return Vector3i(ceili(cells.x / float(GROUP.x)), ceili(cells.y / float(GROUP.y)), ceili(cells.z / float(GROUP.z)))


static func _release(gpu: SmokeGpu) -> void:
	# Najpierw widoki tekstur (używa ich renderowanie), potem same tekstury. Zestawy uniformów
	# i potoki znikają same razem z teksturami, buforami i shaderami, od których zależą.
	gpu.scalars_view.texture_rd_rid = RID()
	gpu.light_view.texture_rd_rid = RID()
	gpu.occupancy_view.texture_rd_rid = RID()
	var rd := RenderingServer.get_rendering_device()
	var rids: Array[RID] = []
	rids.append_array(gpu._textures.values())
	rids.append_array(gpu._buffers.values())
	rids.append_array(gpu._shaders.values())
	rids.append(gpu._sampler)
	for rid in rids:
		if rid.is_valid():
			rd.free_rid(rid)
	gpu._textures.clear()
	gpu._buffers.clear()
	gpu._shaders.clear()
	gpu._pipelines.clear()
	gpu._sets.clear()
	gpu._sampler = RID()
