extends Node3D
## Cursed Technique XR: Quest 3 mixed reality (Godot 4.3, OpenXR, hand tracking, passthrough)

const RED := Color(1.0, 0.15, 0.2)
const BLUE := Color(0.25, 0.55, 1.0)
const PURPLE := Color(0.75, 0.35, 1.0)
const WHITE := Color(1.0, 1.0, 1.0)
const GREEN := Color(0.45, 1.0, 0.7)
const FLASHC := Color(0.95, 0.08, 0.15)
const CURSEC := Color(0.5, 0.15, 0.7)
const GREY := Color(0.7, 0.7, 0.7)
const ICE := Color(0.62, 0.85, 1.0)

class Hand:
	var side: String = "left"
	var tracker_path: StringName = &"/user/hand_tracker/left"
	var ctrl: XRController3D
	var tracked: bool = false
	var was_tracked: bool = false
	var is_hand: bool = false
	var pos: Vector3 = Vector3.ZERO
	var prev: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var dir: Vector3 = Vector3(0, 0, -1)
	var normal: Vector3 = Vector3.UP
	var tip: Vector3 = Vector3.ZERO
	var red_pos: Vector3 = Vector3.ZERO
	var blue_pos: Vector3 = Vector3.ZERO
	var pose: String = "none"
	var raw: String = "none"
	var raw_t: float = 0.0
	var last_pose: String = "none"
	var red_charge: float = 0.0
	var red_cd: float = 0.0
	var blue: float = 0.0
	var blue_hold: float = 0.0
	var heal_t: float = 0.0
	var punch_cd: float = 0.0
	var pull: bool = false
	var red_orb: Node3D
	var blue_orb: Node3D

var xr: XRInterface
var origin: XROrigin3D
var cam: XRCamera3D
var hands: Array = []
var curses: Array = []
var projs: Array = []
var sounds: Dictionary = {}
var players: Array = []
var player_i: int = 0

var hud: Label3D
var toast_l: Label3D
var tut: Label3D
var void_sphere: MeshInstance3D
var void_mat: ShaderMaterial
var purple_orb: Node3D
var p_red: Node3D
var p_blue: Node3D

var hp: float = 100.0
var ce: float = 100.0
var score: int = 0
var kills: int = 0
var wave: int = 0
var queue: int = 0
var spawn_t: float = 0.0
var next_wave: float = 3.0
var game_t: float = 0.0
var combo: int = 0
var combo_t: float = 0.0
var slow_t: float = 0.0
var over: bool = false
var over_t: float = 0.0
var tutorial: bool = true
var tut_placed: bool = false
var tut_start: float = 0.0
var toast_t: float = 0.0
var hurt_t: float = 0.0
var hud_t: float = 0.0
var fx_t: float = 0.0

var dom_active: bool = false
var dom_t: float = 0.0
var dom_hold: float = 0.0
const DOM_DUR := 8.0

var purple_state: String = "idle"
var purple_t: float = 0.0
var purple_lost: float = 0.0
var purple_cd: float = 0.0
var purple_warned: bool = false

var head: Vector3 = Vector3(0, 1.6, 0)
var fwd: Vector3 = Vector3(0, 0, -1)
var flat_fwd: Vector3 = Vector3(0, 0, -1)

const VOID_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never;
uniform float a = 0.0;
uniform float t = 0.0;
varying vec3 vp;
void vertex() { vp = VERTEX; }
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void fragment() {
	vec3 d = normalize(vp);
	vec3 g = floor(d * 70.0);
	float s = step(0.985, h(g));
	float tw = 0.5 + 0.5 * sin(t * 3.0 + h(g) * 30.0);
	vec3 col = vec3(0.01, 0.0, 0.04) + vec3(0.6, 0.7, 1.0) * s * tw * 1.6;
	float band = pow(0.5 + 0.5 * sin(d.y * 7.0 + t * 0.8 + sin(d.x * 5.0 + t * 0.6) * 1.5), 6.0);
	col += vec3(0.2, 0.3, 1.0) * band * 0.55;
	ALBEDO = col;
	ALPHA = a;
}
"""

# ---------------------------------------------------------------- setup
func _ready() -> void:
	xr = XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		var vp := get_viewport()
		vp.use_xr = true
		var modes = xr.get_supported_environment_blend_modes()
		if XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND in modes:
			xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
			vp.transparent_bg = true
		elif XRInterface.XR_ENV_BLEND_MODE_ADDITIVE in modes:
			xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ADDITIVE
			vp.transparent_bg = false

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.7, 0.9)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)

	origin = XROrigin3D.new()
	add_child(origin)
	cam = XRCamera3D.new()
	origin.add_child(cam)

	for side in ["left", "right"]:
		var h := Hand.new()
		h.side = side
		h.tracker_path = StringName("/user/hand_tracker/" + side)
		var c := XRController3D.new()
		c.tracker = StringName(side + "_hand")
		origin.add_child(c)
		h.ctrl = c
		h.red_orb = make_orb(RED, false)
		h.blue_orb = make_orb(BLUE, false)
		hands.append(h)

	purple_orb = make_orb(PURPLE, true)
	p_red = make_orb(RED, false)
	p_blue = make_orb(BLUE, false)

	void_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = VOID_SHADER
	void_mat.shader = sh
	void_mat.render_priority = -10
	void_sphere = MeshInstance3D.new()
	var vs := SphereMesh.new()
	vs.radius = 8.0
	vs.height = 16.0
	void_sphere.mesh = vs
	void_sphere.material_override = void_mat
	void_sphere.visible = false
	add_child(void_sphere)

	hud = Label3D.new()
	hud.font_size = 48
	hud.pixel_size = 0.0006
	hud.no_depth_test = true
	hud.render_priority = 100
	hud.outline_size = 10
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hud.position = Vector3(-0.3, -0.24, -0.8)
	cam.add_child(hud)

	toast_l = Label3D.new()
	toast_l.font_size = 96
	toast_l.pixel_size = 0.0009
	toast_l.no_depth_test = true
	toast_l.render_priority = 101
	toast_l.outline_size = 14
	toast_l.position = Vector3(0, 0.18, -1.4)
	toast_l.visible = false
	cam.add_child(toast_l)

	tut = Label3D.new()
	tut.font_size = 44
	tut.pixel_size = 0.0012
	tut.outline_size = 8
	tut.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	tut.text = "CURSED TECHNIQUES\n\nRED       point index finger, flick forward\nBLUE      open palm facing up\nPURPLE    Blue in one hand + Red in the other,\n          bring together, then thrust forward\nBLACK FLASH   make a fist, punch FAST\nREVERSAL  open palm toward your chest\nDOMAIN    both hands peace sign, full energy\n\nController: trigger=Red grip=Blue\ntrigger+grip=punch  B/Y=heal  A/X both=Domain"
	tut.visible = false
	add_child(tut)

	build_sounds()
	for i in 8:
		var ap := AudioStreamPlayer.new()
		add_child(ap)
		players.append(ap)

# ---------------------------------------------------------------- audio
func synth(dur: float, f0: float, f1: float, wave_type: int, noise_amt: float, vol: float) -> AudioStreamWAV:
	var rate: int = 22050
	var n: int = int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase: float = 0.0
	for i in n:
		var k: float = float(i) / float(n)
		var f: float = f0 * pow(f1 / f0, k)
		phase += TAU * f / float(rate)
		var s: float = 0.0
		if wave_type == 0:
			s = sin(phase)
		elif wave_type == 1:
			s = fposmod(phase / TAU, 1.0) * 2.0 - 1.0
		else:
			s = 1.0 if sin(phase) > 0.0 else -1.0
		s = s * (1.0 - noise_amt) + randf_range(-1.0, 1.0) * noise_amt
		s = s * vol * pow(1.0 - k, 2.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func build_sounds() -> void:
	sounds["red"] = synth(0.35, 900.0, 140.0, 1, 0.3, 0.5)
	sounds["redboom"] = synth(0.7, 140.0, 28.0, 0, 0.4, 0.9)
	sounds["blue"] = synth(0.4, 220.0, 440.0, 0, 0.0, 0.3)
	sounds["blueend"] = synth(0.5, 300.0, 40.0, 0, 0.3, 0.8)
	sounds["charge"] = synth(1.5, 120.0, 900.0, 0, 0.0, 0.4)
	sounds["ready"] = synth(0.25, 900.0, 1400.0, 0, 0.0, 0.4)
	sounds["purple"] = synth(1.8, 70.0, 22.0, 1, 0.4, 0.8)
	sounds["fizzle"] = synth(0.4, 500.0, 60.0, 1, 0.1, 0.3)
	sounds["punch"] = synth(0.15, 160.0, 60.0, 2, 0.4, 0.5)
	sounds["flash"] = synth(0.6, 65.0, 35.0, 2, 0.6, 0.9)
	sounds["heal"] = synth(0.5, 660.0, 990.0, 0, 0.0, 0.3)
	sounds["hurt"] = synth(0.3, 220.0, 50.0, 2, 0.0, 0.4)
	sounds["kill"] = synth(0.2, 400.0, 100.0, 0, 0.0, 0.3)
	sounds["domain"] = synth(2.2, 40.0, 220.0, 0, 0.3, 0.8)
	sounds["wave"] = synth(0.4, 300.0, 600.0, 0, 0.0, 0.3)

func sfx(n: String) -> void:
	if not sounds.has(n) or players.is_empty():
		return
	var p: AudioStreamPlayer = players[player_i]
	player_i = (player_i + 1) % players.size()
	p.stream = sounds[n]
	p.play()

# ---------------------------------------------------------------- visual helpers
func glow_mat(col: Color, a: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col.r, col.g, col.b, a)
	return m

func make_orb(col: Color, hollow: bool) -> Node3D:
	var root := Node3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	var core := MeshInstance3D.new()
	core.mesh = sm
	core.material_override = glow_mat(col, 1.0)
	root.add_child(core)
	var shell := MeshInstance3D.new()
	shell.mesh = sm
	shell.scale = Vector3.ONE * 1.6
	shell.material_override = glow_mat(col, 0.25)
	root.add_child(shell)
	if hollow:
		var hole := MeshInstance3D.new()
		hole.mesh = sm
		hole.scale = Vector3.ONE * 0.6
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.albedo_color = Color(0.03, 0.0, 0.06)
		hole.material_override = hm
		root.add_child(hole)
	root.visible = false
	add_child(root)
	return root

func rand_dir() -> Vector3:
	var v := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	if v.length() < 0.01:
		return Vector3.UP
	return v.normalized()

func burst(pos: Vector3, col: Color, n: int, speed: float, life: float, size: float = 0.03) -> void:
	var p := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = glow_mat(col, 1.0)
	p.mesh = sm
	p.amount = n
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3.ZERO
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.6).timeout.connect(p.queue_free)

func add_shock(pos: Vector3, col: Color, max_r: float, dur: float, black: bool = false) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	m.mesh = sm
	var mat := glow_mat(col, 0.5)
	if black:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		mat.albedo_color = Color(0, 0, 0, 0.95)
	m.material_override = mat
	m.position = pos
	m.scale = Vector3.ONE * 0.05
	add_child(m)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * max_r, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(m.queue_free)

func add_bolts(pos: Vector3, n: int, length: float) -> void:
	for k in n:
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		var p: Vector3 = pos
		var d: Vector3 = rand_dir()
		im.surface_add_vertex(p)
		for i in 7:
			d = (d + rand_dir() * 0.7).normalized()
			p += d * (length / 7.0) * randf_range(0.6, 1.4)
			im.surface_add_vertex(p)
		im.surface_end()
		var mi := MeshInstance3D.new()
		mi.mesh = im
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.05, 0.15, 1.0) if k % 2 == 1 else Color(0.0, 0.0, 0.0, 1.0)
		mi.material_override = mat
		add_child(mi)
		var tw := create_tween()
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)
		tw.tween_callback(mi.queue_free)

func toast(t: String, col: Color) -> void:
	toast_l.text = t
	toast_l.modulate = col
	toast_t = 1.8
	toast_l.visible = true

# ---------------------------------------------------------------- hands
func jp(tr: XRHandTracker, j: int) -> Vector3:
	return (origin.global_transform * tr.get_hand_joint_transform(j)).origin

func finger_ext(tr: XRHandTracker, wp: Vector3, tip_j: int, prox_j: int) -> bool:
	var dt: float = wp.distance_to(jp(tr, tip_j))
	var dp: float = wp.distance_to(jp(tr, prox_j)) + 0.00001
	return dt / dp > 1.6

func update_hand(h: Hand, rdt: float) -> void:
	h.prev = h.pos
	var raw: String = "none"
	h.tracked = false
	h.is_hand = false
	var tr = XRServer.get_tracker(h.tracker_path)
	if tr != null and tr is XRHandTracker and tr.has_tracking_data:
		h.is_hand = true
		h.tracked = true
		var wp: Vector3 = jp(tr, 1)
		var base: Vector3 = jp(tr, 12)
		h.pos = wp.lerp(base, 0.5)
		var a: Vector3 = jp(tr, 7) - wp
		var b: Vector3 = jp(tr, 22) - wp
		if h.side == "left":
			h.normal = b.cross(a).normalized()
		else:
			h.normal = a.cross(b).normalized()
		h.tip = jp(tr, 10)
		h.dir = (h.tip - jp(tr, 7)).normalized()
		var fi: bool = finger_ext(tr, wp, 10, 7)
		var fm: bool = finger_ext(tr, wp, 15, 12)
		var fr: bool = finger_ext(tr, wp, 20, 17)
		var fk: bool = finger_ext(tr, wp, 25, 22)
		if fi and not fm and not fr and not fk:
			raw = "point"
		elif fi and fm and not fr and not fk:
			raw = "peace"
		elif fi and fm and fr and fk:
			var to_head: Vector3 = (head - h.pos).normalized()
			var chest: Vector3 = head + Vector3(0, -0.35, 0)
			if h.normal.dot(to_head) > 0.5 and h.pos.distance_to(chest) < 0.55:
				raw = "self"
			elif h.normal.y > 0.5:
				raw = "palmUp"
			else:
				raw = "open"
		elif not fi and not fm and not fr and not fk:
			raw = "fist"
		h.red_pos = h.tip + h.dir * 0.07
		h.blue_pos = h.pos + h.normal * 0.12
	else:
		var c: XRController3D = h.ctrl
		if c != null and c.get_has_tracking_data():
			h.tracked = true
			h.pos = c.global_position
			h.dir = -c.global_transform.basis.z
			h.normal = Vector3.UP
			h.tip = h.pos + h.dir * 0.08
			var trg: bool = c.is_button_pressed("trigger_click")
			var sq: bool = c.is_button_pressed("grip_click")
			var ab: bool = c.is_button_pressed("ax_button")
			var bb: bool = c.is_button_pressed("by_button")
			if trg and sq:
				raw = "fist"
			elif trg:
				raw = "point"
			elif sq:
				raw = "palmUp"
			elif bb:
				raw = "self"
			elif ab:
				raw = "peace"
			h.red_pos = h.pos + h.dir * 0.12
			h.blue_pos = h.pos + Vector3(0, 0.1, 0)

	if not h.tracked:
		h.pose = "none"
		h.was_tracked = false
		return
	if raw != h.raw:
		h.raw = raw
		h.raw_t = 0.0
	else:
		h.raw_t += rdt
	if (not h.is_hand) or h.raw_t >= 0.09:
		h.pose = raw
	if h.was_tracked:
		var inst: Vector3 = (h.pos - h.prev) / maxf(rdt, 0.001)
		h.vel = h.vel.lerp(inst, 0.5)
	else:
		h.vel = Vector3.ZERO
	h.was_tracked = true

# ---------------------------------------------------------------- curses
func spawn_curse() -> void:
	var grade: int = 2 if randf() < minf(0.45, 0.07 * wave) else 4
	var r: float = 0.3 if grade == 2 else 0.2
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	body.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.05, 0.18)
	mat.roughness = 0.6
	mat.emission_enabled = true
	mat.emission = Color(0, 0, 0)
	body.material_override = mat
	root.add_child(body)
	var ec: Color = Color(1.0, 0.82, 0.25) if grade == 2 else Color(1.0, 0.2, 0.35)
	var ne: int = 3 if grade == 2 else 2
	for i in ne:
		var eye := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = r * 0.16
		es.height = r * 0.32
		es.radial_segments = 8
		es.rings = 4
		eye.mesh = es
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.albedo_color = ec
		eye.material_override = em
		eye.position = Vector3((float(i) - (ne - 1) / 2.0) * r * 0.5, r * 0.15, -r * 0.9)
		root.add_child(eye)
	var a: float = randf() * TAU
	var d: float = randf_range(3.0, 4.6)
	root.position = Vector3(head.x + cos(a) * d, maxf(0.6, head.y + randf_range(-0.8, 0.4)), head.z + sin(a) * d)
	add_child(root)
	curses.append({
		"node": root, "mat": mat, "hp": 100.0 if grade == 2 else 40.0, "r": r, "grade": grade,
		"speed": (0.4 if grade == 2 else 0.6) + wave * 0.05, "knock": Vector3.ZERO,
		"phase": randf() * TAU, "flash": 0.0, "frozen": dom_active, "dead": false
	})
	burst(root.position, CURSEC, 20, 1.2, 0.8, 0.03)

func kill_curse(c: Dictionary, how: String) -> void:
	if c["dead"]:
		return
	c["dead"] = true
	var n: Node3D = c["node"]
	var mult: int = 1
	if how == "flash":
		mult = maxi(1, combo)
	score += (250 if c["grade"] == 2 else 100) * mult
	kills += 1
	ce = minf(100.0, ce + 8.0)
	burst(n.position, CURSEC, 40, 2.4, 1.0, 0.04)
	burst(n.position, WHITE, 10, 1.5, 0.5, 0.025)
	sfx("kill")
	curses.erase(c)
	n.queue_free()

func damage_curse(c: Dictionary, dmg: float) -> void:
	if c["dead"]:
		return
	c["hp"] -= dmg
	c["flash"] = 1.0
	if c["hp"] <= 0.0:
		kill_curse(c, "dmg")

func hurt_player(d: float) -> void:
	if dom_active or over:
		return
	hp = maxf(0.0, hp - d)
	hurt_t = 1.0
	sfx("hurt")
	if hp <= 0.0:
		over = true
		over_t = 0.0
		toast("EXORCISED", FLASHC)
		for c in curses.duplicate():
			c["dead"] = true
			c["node"].queue_free()
		curses.clear()
		queue = 0

func aim(from_p: Vector3, d: Vector3) -> Vector3:
	var best_dir: Vector3 = Vector3.ZERO
	var found: bool = false
	var bd: float = 0.93
	for c in curses:
		var v: Vector3 = c["node"].position - from_p
		var l: float = v.length()
		if l < 0.01:
			continue
		v = v / l
		var dp: float = v.dot(d)
		if dp > bd:
			bd = dp
			best_dir = v
			found = true
	if found:
		return d.lerp(best_dir, 0.7).normalized()
	return d.normalized()

# ---------------------------------------------------------------- techniques
func fire_red(h: Hand) -> void:
	var d: Vector3 = aim(h.red_pos, h.dir)
	var o: Node3D = make_orb(RED, false)
	o.visible = true
	o.position = h.red_pos
	o.scale = Vector3.ONE * 0.07
	projs.append({"kind": "red", "node": o, "vel": d * 7.0, "life": 2.4})
	h.red_cd = 0.7
	h.red_charge = 0.0
	ce -= 15.0
	sfx("red")
	toast("RED", RED)
	tutorial = false

func explode_red(pos: Vector3) -> void:
	sfx("redboom")
	burst(pos, RED, 80, 5.0, 1.0, 0.045)
	burst(pos, WHITE, 20, 3.0, 0.4, 0.03)
	add_shock(pos, RED, 2.0, 0.45)
	for c in curses.duplicate():
		var v: Vector3 = c["node"].position - pos
		var d: float = v.length()
		if d < 2.0:
			var k: float = 1.0 - d / 2.0
			c["knock"] += v.normalized() * 7.0 * k
			damage_curse(c, 25.0 + 60.0 * k)

func collapse_blue(pos: Vector3) -> void:
	sfx("blueend")
	burst(pos, BLUE, 50, 3.5, 0.7, 0.04)
	add_shock(pos, BLUE, 1.1, 0.35)
	for c in curses.duplicate():
		var v: Vector3 = pos - c["node"].position
		if v.length() < 1.0:
			c["knock"] += v.normalized() * 3.0
			damage_curse(c, 45.0)

func fire_purple(mid: Vector3, away: Vector3) -> void:
	var d: Vector3 = aim(mid, away)
	var o: Node3D = make_orb(PURPLE, true)
	o.visible = true
	o.position = mid
	o.scale = Vector3.ONE * 0.38
	projs.append({"kind": "purple", "node": o, "vel": d * 4.5, "life": 5.0})
	purple_state = "idle"
	purple_cd = 1.2
	ce -= 60.0
	sfx("purple")
	burst(mid, PURPLE, 80, 3.0, 1.0, 0.05)
	add_shock(mid, PURPLE, 1.5, 0.5)
	toast("HOLLOW PURPLE", PURPLE)
	tutorial = false

func black_flash(pos: Vector3, c: Dictionary) -> void:
	combo += 1
	combo_t = 5.0
	slow_t = 0.22
	ce = minf(100.0, ce + 25.0)
	sfx("flash")
	tutorial = false
	add_shock(pos, Color(0, 0, 0), 0.55, 0.5, true)
	add_shock(pos, FLASHC, 1.0, 0.4)
	add_bolts(pos, 12, 1.0)
	burst(pos, FLASHC, 60, 4.0, 0.8, 0.04)
	var v: Vector3 = c["node"].position - pos
	if v.length() > 0.001:
		c["knock"] += v.normalized() * 6.0
	c["hp"] -= 220.0
	c["flash"] = 1.0
	toast("BLACK FLASH x" + str(combo) if combo > 1 else "BLACK FLASH", FLASHC)
	if c["hp"] <= 0.0:
		kill_curse(c, "flash")

func start_domain() -> void:
	dom_active = true
	dom_t = 0.0
	dom_hold = 0.0
	ce = 0.0
	sfx("domain")
	for c in curses:
		c["frozen"] = true
	void_sphere.visible = true
	toast("DOMAIN EXPANSION\nINFINITE VOID", ICE)
	tutorial = false

func end_domain() -> void:
	dom_active = false
	void_sphere.visible = false
	for c in curses:
		c["frozen"] = false

func update_techniques(rdt: float) -> void:
	var A: Hand = hands[0]
	var B: Hand = hands[1]
	var both: bool = A.tracked and B.tracked
	var hand_dist: float = A.pos.distance_to(B.pos) if both else 9.0
	for h in hands:
		h.red_cd -= rdt
		h.punch_cd -= rdt

	# ---- Hollow Purple
	var blue_h: Hand = null
	var red_h: Hand = null
	for h in hands:
		if not h.tracked:
			continue
		if h.pose == "palmUp":
			blue_h = h
		elif h.pose == "point":
			red_h = h
	var pair_near: bool = blue_h != null and red_h != null and blue_h.blue_pos.distance_to(red_h.red_pos) < 0.3
	var purple_near: bool = blue_h != null and red_h != null and hand_dist < 0.7
	purple_cd -= rdt
	if purple_state == "idle":
		if pair_near and purple_cd <= 0.0 and not over:
			if ce >= 60.0:
				purple_state = "charging"
				purple_t = 0.0
				purple_lost = 0.0
				sfx("charge")
			elif not purple_warned:
				toast("Not enough cursed energy", GREY)
				purple_warned = true
		if not pair_near:
			purple_warned = false
		purple_orb.visible = false
		p_red.visible = false
		p_blue.visible = false
	else:
		var mid: Vector3 = (A.pos + B.pos) * 0.5 + Vector3(0, 0.05, 0)
		var limit: float = 0.8 if purple_state == "ready" else 0.5
		var close: bool = both and hand_dist < limit
		if close:
			purple_lost = 0.0
		else:
			purple_lost += rdt
		purple_t += rdt
		if purple_lost > 0.5 or (purple_state == "ready" and purple_t > 7.0) or ce < 60.0:
			purple_state = "idle"
			purple_cd = 0.5
			sfx("fizzle")
			purple_orb.visible = false
			p_red.visible = false
			p_blue.visible = false
		else:
			if purple_state == "charging" and purple_t >= 1.5:
				purple_state = "ready"
				sfx("ready")
			if purple_state == "charging":
				var k: float = purple_t / 1.5
				var an: float = purple_t * 10.0
				var r: float = 0.2 * (1.0 - k) + 0.02
				var off := Vector3(cos(an) * r, sin(an * 2.0) * r * 0.3, sin(an) * r)
				p_red.visible = true
				p_blue.visible = true
				purple_orb.visible = k > 0.55
				p_red.position = mid + off
				p_blue.position = mid - off
				p_red.scale = Vector3.ONE * 0.03
				p_blue.scale = Vector3.ONE * 0.03
				purple_orb.position = mid
				purple_orb.scale = Vector3.ONE * (0.02 + 0.09 * k)
			else:
				p_red.visible = false
				p_blue.visible = false
				purple_orb.visible = true
				purple_orb.position = mid
				purple_orb.scale = Vector3.ONE * (0.11 + 0.012 * sin(purple_t * 20.0))
				var away: Vector3 = (mid - head).normalized()
				var mv: Vector3 = (A.vel + B.vel) * 0.5
				if mv.dot(away) > 1.1:
					purple_orb.visible = false
					fire_purple(mid, away)
	var purple_busy: bool = purple_state != "idle" or purple_near

	# ---- per hand: Red, Blue, Black Flash, Reversal
	for h in hands:
		var just_point: bool = h.pose == "point" and h.last_pose != "point"
		if h.pose == "point":
			h.red_charge = minf(1.0, h.red_charge + rdt * 2.5)
		else:
			h.red_charge = maxf(0.0, h.red_charge - rdt * 4.0)
		if h.tracked and h.red_charge > 0.02 and not purple_busy and not over:
			h.red_orb.visible = true
			h.red_orb.position = h.red_pos
			h.red_orb.scale = Vector3.ONE * (0.012 + 0.04 * h.red_charge)
			var along: float = h.vel.dot(h.dir)
			var go: bool = (h.red_charge > 0.6 and along > 1.1) if h.is_hand else just_point
			if go and h.red_cd <= 0.0 and ce >= 15.0:
				fire_red(h)
		else:
			h.red_orb.visible = false

		var blue_on: bool = h.tracked and h.pose == "palmUp" and ce > 3.0 and purple_state == "idle" and not over and not pair_near
		if blue_on:
			if h.blue < 0.05:
				sfx("blue")
			h.blue = minf(1.0, h.blue + rdt * 3.0)
			h.blue_hold += rdt
			ce -= 12.0 * rdt
		else:
			if h.blue_hold > 0.6 and not purple_busy:
				collapse_blue(h.blue_pos)
			h.blue_hold = 0.0
			h.blue = maxf(0.0, h.blue - rdt * 5.0)
		if h.blue > 0.02:
			h.blue_orb.visible = true
			h.blue_orb.position = h.blue_pos
			h.blue_orb.scale = Vector3.ONE * (0.015 + 0.045 * h.blue)
		else:
			h.blue_orb.visible = false
		h.pull = h.blue > 0.3

		if h.tracked and h.pose == "fist" and h.punch_cd <= 0.0 and not over:
			var sp: float = h.vel.length()
			if sp > 1.5:
				for c in curses.duplicate():
					if c["node"].position.distance_to(h.pos) < c["r"] + 0.28:
						h.punch_cd = 0.4
						if sp > 2.8 or (sp > 1.8 and randf() < 0.12):
							black_flash(h.pos, c)
						else:
							sfx("punch")
							burst(h.pos, WHITE, 14, 2.5, 0.35, 0.025)
							var v: Vector3 = c["node"].position - h.pos
							if v.length() > 0.001:
								c["knock"] += v.normalized() * 3.0
							damage_curse(c, 40.0)
							combo = 0
						break

		if h.tracked and h.pose == "self" and hp < 100.0 and ce > 3.0 and not over:
			h.heal_t += rdt
			if h.heal_t > 0.5:
				if h.heal_t - rdt <= 0.5:
					sfx("heal")
					toast("REVERSAL", GREEN)
				hp = minf(100.0, hp + 16.0 * rdt)
				ce -= 9.0 * rdt
				if fx_t <= 0.0:
					burst(h.pos, GREEN, 6, 0.6, 0.7, 0.02)
		else:
			h.heal_t = 0.0
		h.last_pose = h.pose

	# ---- Domain Expansion
	if dom_active:
		dom_t += rdt
		if dom_t >= DOM_DUR:
			end_domain()
	else:
		var peace: bool = both and A.pose == "peace" and B.pose == "peace" and hand_dist < 0.6 and not over
		if peace:
			dom_hold += rdt
			if dom_hold > 1.0:
				if ce >= 99.9:
					start_domain()
				else:
					toast("Need full cursed energy", GREY)
					dom_hold = -3.0
		else:
			dom_hold = 0.0

	ce = clampf(ce, 0.0, 100.0)
	if not dom_active:
		ce = minf(100.0, ce + 6.0 * rdt)

# ---------------------------------------------------------------- world
func update_world(dt: float, rdt: float) -> void:
	fx_t -= rdt
	var emit_now: bool = fx_t <= 0.0
	if emit_now:
		fx_t = 0.1

	# waves
	if not over and not dom_active and game_t > 6.0:
		if curses.is_empty() and queue == 0:
			next_wave -= rdt
			if next_wave <= 0.0:
				wave += 1
				queue = 3 + wave * 2
				spawn_t = 0.0
				next_wave = 4.0
				sfx("wave")
				toast("WAVE " + str(wave), PURPLE)
		if queue > 0 and curses.size() < 8:
			spawn_t -= rdt
			if spawn_t <= 0.0:
				spawn_curse()
				queue -= 1
				spawn_t = randf_range(0.8, 1.6)
	if over:
		over_t += rdt
		if over_t > 5.0:
			reset_game()
	if combo_t > 0.0:
		combo_t -= rdt
		if combo_t <= 0.0:
			combo = 0

	# curses
	for c in curses.duplicate():
		if c["dead"]:
			continue
		var n: Node3D = c["node"]
		c["phase"] += dt * 2.0
		c["flash"] = maxf(0.0, c["flash"] - rdt * 4.0)
		var f: float = c["flash"]
		c["mat"].emission = Color(f, f * 0.1, f * 0.15)
		c["knock"] = c["knock"] * exp(-2.5 * dt)
		if dom_active:
			damage_curse(c, 14.0 * rdt)
			if c["dead"]:
				continue
		if not c["frozen"]:
			var target: Vector3 = head + Vector3(0, -0.2 + sin(c["phase"]) * 0.25, 0)
			var to_t: Vector3 = target - n.position
			var dd: float = to_t.length()
			if dd < 0.42:
				hurt_player(15.0 if c["grade"] == 2 else 8.0)
				burst(n.position, CURSEC, 30, 2.0, 0.6, 0.04)
				c["dead"] = true
				curses.erase(c)
				n.queue_free()
				continue
			n.position += to_t / maxf(dd, 0.001) * float(c["speed"]) * dt
		n.position += c["knock"] * dt
		if n.position.y < 0.3:
			n.position.y = 0.3
		if n.position.distance_to(head) > 0.05:
			n.look_at(head, Vector3.UP)
		n.scale = Vector3.ONE * (1.0 + 0.05 * sin(float(c["phase"]) * 1.7))
		for h in hands:
			if not h.pull:
				continue
			var v: Vector3 = h.blue_pos - n.position
			var d2: float = v.length()
			if d2 < 2.0:
				c["knock"] += v / maxf(d2, 0.001) * 14.0 * dt * (1.0 - d2 / 2.0)
				if d2 < 0.4:
					damage_curse(c, 40.0 * rdt * h.blue)
			if c["dead"]:
				break

	for h in hands:
		if h.pull and emit_now:
			burst(h.blue_pos + rand_dir() * 0.3, BLUE, 4, 0.2, 0.3, 0.015)

	# projectiles
	for p in projs.duplicate():
		var n: Node3D = p["node"]
		n.position += p["vel"] * dt
		p["life"] -= dt
		var pos: Vector3 = n.position
		if p["kind"] == "red":
			if emit_now:
				burst(pos, RED, 3, 0.3, 0.4, 0.03)
			var hit: bool = p["life"] <= 0.0 or pos.y < 0.02
			for c in curses:
				if pos.distance_to(c["node"].position) < float(c["r"]) + 0.15:
					hit = true
					break
			if hit:
				explode_red(pos)
				projs.erase(p)
				n.queue_free()
		else:
			n.scale = Vector3.ONE * (0.38 + 0.03 * sin(game_t * 30.0))
			if emit_now:
				burst(pos, PURPLE, 6, 0.6, 0.8, 0.05)
			for c in curses.duplicate():
				if pos.distance_to(c["node"].position) < 1.0 + float(c["r"]):
					burst(c["node"].position, PURPLE, 30, 2.0, 0.7, 0.04)
					kill_curse(c, "purple")
			if p["life"] <= 0.0:
				burst(pos, PURPLE, 60, 4.0, 1.0, 0.05)
				projs.erase(p)
				n.queue_free()

	# domain visuals
	if dom_active:
		void_sphere.global_position = head
		void_mat.set_shader_parameter("t", dom_t)
		void_mat.set_shader_parameter("a", 0.97 * minf(1.0, minf(dom_t / 0.6, (DOM_DUR - dom_t) / 0.6)))
	hurt_t = maxf(0.0, hurt_t - rdt * 1.5)

func bar(v: float) -> String:
	var n: int = int(round(clampf(v, 0.0, 1.0) * 12.0))
	return "[" + "#".repeat(n) + "-".repeat(12 - n) + "]"

func update_ui(rdt: float) -> void:
	hud_t -= rdt
	if hud_t <= 0.0:
		hud_t = 0.1
		var t: String = "HP " + bar(hp / 100.0) + "\nCE " + bar(ce / 100.0)
		t += "\nWAVE " + str(wave) + "  KILLS " + str(kills) + "  SCORE " + str(score)
		if combo > 1:
			t += "\nBLACK FLASH x" + str(combo)
		if ce >= 99.9 and not dom_active:
			t += "\nDOMAIN READY"
		hud.text = t
		hud.modulate = Color(1.0, 0.4, 0.4) if hurt_t > 0.3 else Color(1, 1, 1)
	if toast_t > 0.0:
		toast_t -= rdt
		toast_l.modulate.a = clampf(toast_t / 0.5, 0.0, 1.0)
		if toast_t <= 0.0:
			toast_l.visible = false
	if not tut_placed and game_t > 0.5:
		tut_placed = true
		tut_start = game_t
		tut.position = Vector3(head.x, maxf(1.2, head.y - 0.1), head.z) + flat_fwd * 1.5
		tut.visible = true
	if tut.visible and (not tutorial or game_t - tut_start > 60.0):
		tut.visible = false

func reset_game() -> void:
	for c in curses.duplicate():
		c["dead"] = true
		c["node"].queue_free()
	curses.clear()
	for p in projs.duplicate():
		p["node"].queue_free()
	projs.clear()
	if dom_active:
		end_domain()
	purple_state = "idle"
	hp = 100.0
	ce = 100.0
	score = 0
	kills = 0
	wave = 0
	over = false
	over_t = 0.0
	combo = 0
	combo_t = 0.0
	slow_t = 0.0
	queue = 0
	spawn_t = 0.0
	next_wave = 3.0

# ---------------------------------------------------------------- loop
func _process(delta: float) -> void:
	var rdt: float = minf(delta, 0.05)
	game_t += rdt
	var ts: float = 1.0
	if slow_t > 0.0:
		slow_t -= rdt
		ts = 0.15
	var dt: float = rdt * ts
	head = cam.global_position
	fwd = -cam.global_transform.basis.z
	flat_fwd = Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() < 0.0001:
		flat_fwd = Vector3(0, 0, -1)
	flat_fwd = flat_fwd.normalized()
	for h in hands:
		update_hand(h, rdt)
	update_techniques(rdt)
	update_world(dt, rdt)
	update_ui(rdt)
