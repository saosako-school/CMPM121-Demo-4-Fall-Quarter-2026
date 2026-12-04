## Engine adapter: keeps the clock, passes keys to the Session, and draws what it holds.
## It never decides rules: those live in core/session.gd.
extends Node3D

const GRID := Vector2i(48, 48)  # your call: bigger grids make the dragon feel finer
const CAMERA_OFFSET := Vector3(0, 11, 7.5)  # above and behind the head
const SHAKE_DURATION := 0.45
const DIRECTIONS := {
	"ui_up": Vector2i.UP,
	"ui_down": Vector2i.DOWN,
	"ui_left": Vector2i.LEFT,
	"ui_right": Vector2i.RIGHT,
}
var levels: Array = Level.level_layouts()
var level_inputs = {
	"level1_switch": levels[0], "level2_switch": levels[1], "level3_switch": levels[2]
}
var level_number = 1
var current_level = levels[0]
var stage: Stage
var session := Session.new(levels[0])
var meshes := {}  # kit piece name -> Mesh, shared by everything that shows it (Flyweight)
var segments: Array[MeshInstance3D] = []
var camera := Camera3D.new()
var bottle := MeshInstance3D.new()
var canvas := CanvasLayer.new()
var score_label := Label.new()
var crash_label := Label.new()
var menu_label := Label.new()
var crash_particles := CPUParticles3D.new()
var crash_sfx := AudioStreamPlayer.new()
var score_sfx := AudioStreamPlayer.new()
var level_select_sfx := AudioStreamPlayer.new()
var _clock := 0.0
var _shake_time := 0.0
var _was_over := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 42
	meshes = Stage.load_kit()
	bottle.mesh = meshes["bottle"]
	add_child(bottle)
	add_child(canvas)
	_add_input_events()
	_build_hud()
	_build_fx()
	_build_stage()
	_draw_dragon()
	_draw_bottle()
	_sync_ui()


## Input arrives as events, so even a tap shorter than one frame is never missed.
func _unhandled_input(event: InputEvent) -> void:
	var level_num = 0
	if session.state == Session.State.OVER:
		if event.is_action_pressed("ui_accept"):
			_restart(current_level)
			level_select_sfx.play()
		for action in level_inputs:
			level_num += 1
			if event.is_action_pressed(action):
				current_level = level_inputs[action]
				level_number = level_num
				_restart(current_level)
				level_select_sfx.play()
				break
	elif session.state == Session.State.WAITING:
		for action in level_inputs:
			level_num += 1
			if event.is_action_pressed(action):
				current_level = level_inputs[action]
				level_number = level_num
				_restart(current_level)
				level_select_sfx.play()
				return
	var was_waiting := session.state == Session.State.WAITING
	for action in DIRECTIONS:
		if event.is_action_pressed(action):
			session.steer(DIRECTIONS[action])
			if was_waiting and session.state == Session.State.PLAYING:
				_clock = session.tick_interval()
			break


func _process(delta: float) -> void:
	if session.state == Session.State.PLAYING:
		_clock += delta
		while session.state == Session.State.PLAYING:
			var interval := session.tick_interval()
			if _clock < interval:
				break
			_clock -= interval
			var old_score = session.score
			session.tick()
			if session.score != old_score:
				score_sfx.play()
			_draw_dragon()
			_draw_bottle()
	else:
		_clock = 0.0

	if session.state == Session.State.OVER and not _was_over:
		_trigger_crash()
	_was_over = session.state == Session.State.OVER
	_sync_ui()
	_follow(delta)


## Sky, light, and tiles live in app/stage.gd; the camera follows the head.
func _build_stage() -> void:
	if stage:
		remove_child(stage)
		stage.queue_free()
	stage = Stage.new(session.board.tiles, meshes)
	add_child(stage)
	if camera.get_parent() == null:
		add_child(camera)
	camera.position = _center(session.dragon.body[0]) + CAMERA_OFFSET


func _build_hud() -> void:
	score_label.position = Vector2(20, 16)
	score_label.add_theme_font_size_override("font_size", 48)
	score_label.add_theme_color_override("font_color", Color("#fff6d1"))
	score_label.add_theme_color_override("font_outline_color", Color("#070b18"))
	score_label.add_theme_constant_override("outline_size", 6)
	canvas.add_child(score_label)

	crash_label.anchor_left = 0.5
	crash_label.anchor_right = 0.5
	crash_label.anchor_top = 0.5
	crash_label.anchor_bottom = 0.5
	crash_label.offset_left = -240
	crash_label.offset_right = 240
	crash_label.offset_top = -50
	crash_label.offset_bottom = 50
	crash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crash_label.add_theme_font_size_override("font_size", 28)
	crash_label.add_theme_color_override("font_color", Color("#fff6d1"))
	crash_label.add_theme_color_override("font_outline_color", Color("#070b18"))
	crash_label.add_theme_constant_override("outline_size", 7)
	crash_label.visible = false
	canvas.add_child(crash_label)

	menu_label.position = Vector2(780, 20)
	menu_label.add_theme_font_size_override("font_size", 24)
	menu_label.add_theme_color_override("font_color", Color("#fff6d1"))
	menu_label.add_theme_color_override("font_outline_color", Color("#070b18"))
	menu_label.text = (
		"Currently playing Level %d.\nPress 1, 2, or 3 to select a level" % level_number
	)
	canvas.add_child(menu_label)


func _build_fx() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.6, 0.95, 0.35)
	var cube := BoxMesh.new()
	cube.size = Vector3(0.18, 0.18, 0.18)
	cube.material = mat

	crash_particles.mesh = cube
	crash_particles.emitting = false
	crash_particles.one_shot = true
	crash_particles.explosiveness = 0.9
	crash_particles.amount = 32
	crash_particles.lifetime = 0.65
	crash_particles.direction = Vector3(0, 1, 0)
	crash_particles.spread = 75.0
	crash_particles.initial_velocity_min = 3.5
	crash_particles.initial_velocity_max = 8.0
	crash_particles.gravity = Vector3(0, -10.0, 0)
	crash_particles.color = Color("#ff8b1f")
	add_child(crash_particles)
	crash_sfx.stream = load("res://sfx/crash.wav")
	crash_sfx.volume_db = -6.0
	add_child(crash_sfx)
	score_sfx.stream = load("res://sfx/score.wav")
	score_sfx.volume_db = -12.0
	add_child(score_sfx)
	level_select_sfx.stream = load("res://sfx/level_select.wav")
	level_select_sfx.volume_db = -12.0
	add_child(level_select_sfx)


func _make_crash_wav() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.45)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / rate
		var env := exp(-t * 8.5)
		var thud := sin(TAU * (110.0 * exp(-t * 4.0)) * t) * 0.65
		var clink := sin(TAU * 1480.0 * t) * exp(-t * 18.0) * 0.3
		var noise := _rng.randf_range(-0.35, 0.35) * exp(-t * 11.0)
		var sample := clampi(int((thud + clink + noise) * env * 28000.0), -32767, 32767)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav


func _trigger_crash() -> void:
	_shake_time = SHAKE_DURATION
	crash_particles.position = _center(session.dragon.body[0]) + Vector3(0, 0.35, 0)
	crash_particles.restart()
	crash_particles.emitting = true
	crash_sfx.play()
	for i in session.dragon.body.size():
		segments[i].rotation.x = _rng.randf_range(-0.35, 0.35)
		segments[i].rotation.z = _rng.randf_range(-0.4, 0.4)


func _restart(level: PackedStringArray) -> void:
	session = Session.new(level)
	_build_stage()
	_clock = 0.0
	_shake_time = 0.0
	_was_over = false
	for segment in segments:
		segment.rotation.x = 0.0
		segment.rotation.z = 0.0
	_draw_dragon()
	_draw_bottle()
	_sync_ui()
	camera.position = _center(session.dragon.body[0]) + CAMERA_OFFSET


func _sync_ui() -> void:
	score_label.text = str(session.score)
	crash_label.visible = session.state == Session.State.OVER
	menu_label.visible = session.state != Session.State.PLAYING
	if menu_label.visible:
		menu_label.text = (
			"Currently playing Level %d.\nPress 1, 2, or 3 to select a level" % level_number
		)
	if crash_label.visible:
		crash_label.text = "Drunken Dragon: %d\nPress Space or Enter to start again" % session.score


## Ease toward the head each frame, so the camera glides while the dragon steps.
func _follow(delta: float) -> void:
	var target := _center(session.dragon.body[0]) + CAMERA_OFFSET
	camera.position = camera.position.lerp(target, 1 - exp(-3 * delta))
	var shake := Vector3.ZERO
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
		var mag := (_shake_time / SHAKE_DURATION) * 0.45
		shake = Vector3(_rng.randf_range(-mag, mag), _rng.randf_range(-mag, mag), 0.0)
	camera.look_at(camera.position - CAMERA_OFFSET + shake)


func _draw_bottle() -> void:
	bottle.position = _center(session.collectible)
	bottle.visible = session.collectible.x >= 0


func _draw_dragon() -> void:
	var body := session.dragon.body
	while segments.size() < body.size():
		var segment := MeshInstance3D.new()
		add_child(segment)
		segments.append(segment)
	var placed := Kit.layout(body)
	for i in segments.size():
		var segment := segments[i]
		segment.visible = i < body.size()
		if not segment.visible:
			continue
		var cell := body[i]
		segment.mesh = meshes[Kit.Piece.keys()[placed[i][0]].to_lower()]
		segment.position = _center(cell)
		segment.rotation.y = placed[i][1] * PI / 2


func _add_input_events():
	add_event_and_key(KEY_1, "level1_switch")
	add_event_and_key(KEY_2, "level2_switch")
	add_event_and_key(KEY_3, "level3_switch")


static func add_event_and_key(key: Key, action: String):
	InputMap.add_action(action)
	var event = InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)


func _center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0, cell.y + 0.5)
