class_name SmokeVolume
extends FogVolume
## Wolumetryczna mgiełka dymu: rośnie, płynie z wiatrem, rzednie i znika.
## Łapie światło (słońce, błysk strzału), więc tuż po strzale świeci na żółto-pomarańczowo.

static var _noise: NoiseTexture3D
static var _shader: Shader = preload("res://shaders/smoke_volume.gdshader")

var _age := 0.0
var _lifetime := 6.0
var _velocity := Vector3.ZERO
var _drag := 2.0
var _start_size := Vector3.ONE
var _end_size := Vector3.ONE
var _density := 1.0
var _glow_time := 0.0
var _material: ShaderMaterial


## Tworzy kłąb mgiełki. `glow_time` = jak długo świeci żarem gazów (s).
## `along` = kierunek, w którym kłąb jest wydłużony (np. kierunek strzału).
static func spawn(world: Node, position: Vector3, velocity: Vector3, start_radius: float, end_radius: float,
		lifetime: float, density: float, albedo: Color, glow_time := 0.0, along := Vector3.ZERO) -> SmokeVolume:
	var volume := SmokeVolume.new()
	volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	volume._velocity = velocity
	volume._lifetime = lifetime
	volume._start_size = Vector3(1.0, 0.8, 1.6) * start_radius * 2.0
	volume._end_size = Vector3(1.0, 0.75, 1.4) * end_radius * 2.0
	volume._density = density
	volume._glow_time = glow_time
	volume._material = ShaderMaterial.new()
	volume._material.shader = _shader
	volume._material.set_shader_parameter(&"noise_texture", _noise_texture())
	volume._material.set_shader_parameter(&"albedo", albedo)
	volume._material.set_shader_parameter(&"noise_offset", Vector3(randf() * 10.0, randf() * 10.0, randf() * 10.0))
	volume.material = volume._material
	volume.size = volume._start_size
	world.add_child(volume)
	volume.global_position = position
	if along.length() > 0.01:
		var z := along.normalized()
		var x := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
		volume.global_basis = Basis(x, z.cross(x), z)
	volume._update(0.0)
	return volume


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	_age += delta
	var life := _age / _lifetime
	if life >= 1.0:
		queue_free()
		return
	_velocity += ((Wind.velocity() - _velocity) * _drag + Vector3.UP * 0.25) * delta
	global_position += _velocity * delta
	size = _start_size.lerp(_end_size, 1.0 - pow(1.0 - life, 2.5))
	var fade_in := clampf(_age / 0.05, 0.0, 1.0)
	_material.set_shader_parameter(&"density", _density * fade_in * pow(1.0 - life, 1.6))
	var glow := 0.0 if _glow_time <= 0.0 else clampf(1.0 - _age / _glow_time, 0.0, 1.0)
	_material.set_shader_parameter(&"emission_energy", 8.0 * glow * glow)
	_material.set_shader_parameter(&"noise_offset", _material.get_shader_parameter(&"noise_offset") + Vector3(0.0, -0.04, 0.02) * delta)


static func _noise_texture() -> NoiseTexture3D:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_octaves = 4
		noise.frequency = 0.07
		_noise = NoiseTexture3D.new()
		_noise.width = 64
		_noise.height = 64
		_noise.depth = 64
		_noise.seamless = true
		_noise.noise = noise
	return _noise
