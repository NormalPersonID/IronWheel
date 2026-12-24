class_name SoundLibrary
extends RefCounted
## Wszystkie dźwięki gry w jednym miejscu.
##
## Dźwięk o nazwie np. "strzal" gra szuka w folderze `sounds/` jako `strzal.wav` albo `strzal.ogg`
## (albo `.mp3`). Kilka wersji tego samego dźwięku: `strzal_2.wav`, `strzal_3.wav`, ... (do 8),
## gra losuje jedną przy każdym odtworzeniu. Jeśli pliku nie ma, gra sama tworzy prosty dźwięk
## zastępczy, więc wszystko działa od razu, a podmiana na prawdziwe nagranie to tylko wrzucenie pliku.
## Lista nazw i opis, jakie nagranie pasuje: sounds/README.md.
##
## Wszystkie dźwięki świata idą na szynę "Swiat". W celowniku działonowego szyna dostaje filtr
## dolnoprzepustowy (dźwięk przytłumiony, jak z wnętrza wozu), patrz `set_inside()`.

const FOLDER := "res://sounds/"
const BUS := "Swiat"
const RATE := 22050
## Prędkość dźwięku (m/s): daleki wybuch słychać później, niż go widać.
const SPEED_OF_SOUND := 343.0

## Nazwy dźwięków: zapętlone (silnik, opony, napędy wieży) i jednorazowe.
const LOOPS := ["silnik_jalowy", "silnik_praca", "opony", "wieza", "dzialo_naped", "skrzynia_wsteczny"]
const ONE_SHOTS := ["strzal", "strzal_daleko", "strzal_echo", "zawieszenie", "uderzenie", "luska", "trafienie_pancerz",
		"trafienie_ziemia", "granat_wystrzal", "granat_salwa", "granat_wybuch"]

## Inne nazwy plików, które też pasują (np. nazwy nadane przez użytkownika w FL Studio).
const ALIASES := {
	"silnik_jalowy": ["SilnikJalowy"],
	"silnik_praca": ["SilnikPraca"],
}
## Jak daleko słychać dźwięk: `unit_size` (do tej odległości w m pełna głośność, dalej cichnie)
## i poprawka głośności (dB). Głośne rzeczy (strzał, wybuchy) słychać daleko, drobne (łuska) tylko blisko.
const REACH := {
	"strzal": [15.0, 0.0], "strzal_daleko": [250.0, -6.0], "strzal_echo": [80.0, 0.0],
	"trafienie_pancerz": [30.0, 0.0], "trafienie_ziemia": [35.0, 0.0], "granat_wybuch": [25.0, 0.0],
	"granat_salwa": [18.0, 0.0], "granat_wystrzal": [15.0, 0.0], "uderzenie": [15.0, 0.0],
	"zawieszenie": [12.0, 0.0], "luska": [10.0, 0.0],
}

static var _cache := {}
static var _inside := false


## Wszystkie wersje dźwięku (z plików albo jedna zastępcza).
static func variants(sound_name: String) -> Array[AudioStream]:
	if _cache.has(sound_name):
		return _cache[sound_name]
	var found: Array[AudioStream] = []
	for file_name in [sound_name] + Array(ALIASES.get(sound_name, [])):
		for i in range(1, 9):
			var base: String = file_name if i == 1 else "%s_%d" % [file_name, i]
			for extension in [".wav", ".ogg", ".mp3"]:
				var path: String = FOLDER + base + extension
				if ResourceLoader.exists(path):
					var stream := load(path) as AudioStream
					if stream:
						if sound_name in LOOPS:
							_set_loop(stream)
						found.append(stream)
						break
	# Bez osobnego nagrania pracy silnika gra używa nagrania jałowego (wyżej i głośniej, patrz VehicleAudio).
	if found.is_empty() and sound_name == "silnik_praca" and has_file("silnik_jalowy"):
		found.append(variants("silnik_jalowy")[0])
	if found.is_empty():
		found.append(_placeholder(sound_name))
	_cache[sound_name] = found
	return found


## Jedna losowa wersja dźwięku.
static func pick(sound_name: String) -> AudioStream:
	var all := variants(sound_name)
	return all[randi() % all.size()]


## Czy dźwięk pochodzi z pliku (a nie jest zastępczy).
static func has_file(sound_name: String) -> bool:
	return not variants(sound_name)[0].has_meta(&"placeholder")


## Jednorazowy dźwięk w świecie. Daleki dźwięk przychodzi z opóźnieniem (prędkość dźwięku).
static func play_at(world: Node, sound_name: String, position: Vector3, volume_db := 0.0, pitch := 1.0,
		max_distance := 1500.0) -> AudioStreamPlayer3D:
	if world == null or not world.is_inside_tree():
		return null
	ensure_bus()
	var player := AudioStreamPlayer3D.new()
	player.stream = pick(sound_name)
	player.bus = BUS
	player.volume_db = volume_db
	player.pitch_scale = pitch * randf_range(0.96, 1.04)
	player.max_distance = max_distance
	var reach: Array = REACH.get(sound_name, [12.0, 0.0])
	player.unit_size = reach[0]
	player.volume_db += reach[1]
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	world.add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	var delay := 0.0
	var camera := world.get_viewport().get_camera_3d()
	if camera:
		delay = camera.global_position.distance_to(position) / SPEED_OF_SOUND
	if delay > 0.03:
		world.get_tree().create_timer(delay).timeout.connect(func() -> void:
			if is_instance_valid(player):
				player.play())
	else:
		player.play()
	return player


## Szyna "Swiat" z filtrem do przytłumienia (tworzona w kodzie, jeśli jej nie ma).
static func ensure_bus() -> int:
	var index := AudioServer.get_bus_index(BUS)
	if index >= 0:
		return index
	AudioServer.add_bus()
	index = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, BUS)
	AudioServer.set_bus_send(index, &"Master")
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = 900.0
	filter.resonance = 0.4
	AudioServer.add_bus_effect(index, filter)
	AudioServer.set_bus_effect_enabled(index, 0, _inside)
	return index


## Dźwięk z wnętrza wozu (celownik działonowego): przytłumiony i trochę cichszy.
static func set_inside(on: bool) -> void:
	_inside = on
	var index := ensure_bus()
	AudioServer.set_bus_effect_enabled(index, 0, on)
	AudioServer.set_bus_volume_db(index, -3.0 if on else 0.0)


static func is_inside() -> bool:
	return _inside


static func _set_loop(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var bytes_per_frame := (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if wav.stereo else 1)
			wav.loop_end = int(wav.data.size() / float(bytes_per_frame))
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true


# --- Dźwięki zastępcze (proste, z kodu) ---

static func _placeholder(sound_name: String) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	match sound_name:
		"silnik_jalowy":
			samples = _engine(1.0, 30.0, 0.15)
		"silnik_praca":
			samples = _engine(1.0, 30.0, 0.45)
		"opony":
			samples = _rumble(1.0)
		"wieza":
			samples = _motor(1.0, 220.0)
		"dzialo_naped":
			samples = _motor(1.0, 330.0)
		"strzal":
			samples = _blast(1.6, 0.9, 45.0)
		"strzal_echo", "strzal_daleko":
			samples = _echo(2.5)
		"skrzynia_wsteczny":
			samples = _gear_whine(1.0)
		"zawieszenie":
			samples = _thump(0.35, 70.0, 0.25)
		"uderzenie":
			samples = _clang(0.9, [180.0, 410.0, 730.0], 0.6)
		"luska":
			samples = _clang(0.5, [1900.0, 3100.0, 4600.0], 0.15)
		"trafienie_pancerz":
			samples = _clang(1.0, [520.0, 1250.0, 2300.0], 0.9)
		"trafienie_ziemia":
			samples = _blast(0.8, 0.6, 60.0)
		"granat_wystrzal":
			samples = _thump(0.3, 110.0, 0.7)
		"granat_salwa":
			samples = _thump(0.6, 110.0, 0.7)
		"granat_wybuch":
			samples = _blast(1.0, 0.5, 80.0)
		_:
			samples = _thump(0.2, 200.0, 0.5)
	var stream := _to_wav(samples, sound_name in LOOPS)
	stream.set_meta(&"placeholder", true)
	return stream


static func _to_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream


## Pętla silnika: zapłony cylindrów (krótkie impulsy) z wysokim szumem. `roughness`: więcej szumu przy obciążeniu.
## Częstotliwość to całkowita liczba w sekundzie, więc pętla nie trzaska na złączu.
static func _engine(seconds: float, firing_hz: float, roughness: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := int(seconds * RATE)
	out.resize(count)
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		var phase := fmod(t * firing_hz, 1.0)
		var pulse := exp(-phase * 7.0) * (0.8 + 0.2 * sin(TAU * t * firing_hz * 0.5))
		low += (randf_range(-1, 1) - low) * 0.08
		out[i] = (pulse - 0.25) * 0.55 + sin(TAU * t * firing_hz * 2.0) * 0.12 + low * roughness
	return _fade_loop(out)


## Wycie przekładni (zęby prostych kół zębatych na wstecznym): czysty ton z harmonicznymi,
## lekko falujący, z odrobiną szumu. Ton to całkowita liczba w sekundzie, więc pętla jest płynna.
static func _gear_whine(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var wobble := 1.0 + 0.004 * sin(TAU * 3.0 * t)
		low += (randf_range(-1, 1) - low) * 0.2
		out[i] = (sin(TAU * 620.0 * t * wobble) * 0.45 + sin(TAU * 1240.0 * t * wobble) * 0.2
				+ sin(TAU * 1860.0 * t) * 0.08) * (0.85 + 0.15 * sin(TAU * 11.0 * t)) + low * 0.05
	return out


static func _rumble(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var low := 0.0
	for i in out.size():
		low += (randf_range(-1, 1) - low) * 0.03
		out[i] = low * 2.5
	return _fade_loop(out)


static func _motor(seconds: float, hz: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	for i in out.size():
		var t := float(i) / RATE
		out[i] = (sin(TAU * hz * t) * 0.3 + sin(TAU * hz * 2.0 * t) * 0.15 + sin(TAU * hz * 3.0 * t) * 0.08
				+ randf_range(-1, 1) * 0.04) * (0.85 + 0.15 * sin(TAU * 8.0 * t))
	return out


## Huk: mocne uderzenie szumu z niskim dudnieniem, długi zanik.
static func _blast(seconds: float, brightness: float, boom_hz: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		low += (randf_range(-1, 1) - low) * (0.05 + 0.4 * brightness * exp(-t * 30.0))
		var boom := sin(TAU * boom_hz * t * (1.0 - t * 0.3)) * exp(-t * 4.0)
		out[i] = (low * 2.2 * exp(-t * 5.0) + boom * 0.8) * minf(1.0, t * 800.0)
	return out


static func _echo(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		low += (randf_range(-1, 1) - low) * 0.02
		out[i] = low * 3.0 * smoothstep(0.0, 0.25, t) * exp(-t * 1.8)
	return out


## Głuche stuknięcie (zawieszenie, wyrzut granatu).
static func _thump(seconds: float, hz: float, click: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	for i in out.size():
		var t := float(i) / RATE
		out[i] = sin(TAU * hz * t) * exp(-t * 14.0) * 0.9 + randf_range(-1, 1) * click * exp(-t * 60.0)
	return out


## Metaliczne uderzenie: kilka tonów, które dzwonią i gasną.
static func _clang(seconds: float, tones: Array, noise: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	for i in out.size():
		var t := float(i) / RATE
		var value := randf_range(-1, 1) * noise * exp(-t * 40.0)
		for k in tones.size():
			value += sin(TAU * float(tones[k]) * t) * exp(-t * (6.0 + 3.0 * k)) * 0.3
		out[i] = value
	return out


## Pętla z szumem: krótkie przenikanie końca z początkiem, żeby nie trzaskało na złączu.
static func _fade_loop(samples: PackedFloat32Array) -> PackedFloat32Array:
	var blend := mini(int(0.05 * RATE), int(samples.size() / 4.0))
	var size := samples.size()
	for i in blend:
		var w := float(i) / blend
		samples[i] = samples[i] * w + samples[size - blend + i] * (1.0 - w)
	samples.resize(size - blend)
	return samples
