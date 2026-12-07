extends Node
## Interactive 60 FPS Butter-Smooth 3D-to-Pixel Anti-Shimmer Lab (Godot 4.7.2)
## Controls:
##   1 = Switch 1: Sub-Pixel Smoothed Texel-Snap Camera
##   2 = Switch 2: 4-Tap RGSS + 4x MSAA + Smooth-Banded Cel Ramp
##   3 = Switch 3: Temporal-Stable Depth/Normal 1px Outlines
##   Space = Trigger 360-degree continuous barrel roll

const NATIVE_W := 384
const NATIVE_H := 216

var color_vp: SubViewport
var nd_vp: SubViewport
var cam_color: Camera3D
var cam_nd: Camera3D
var ship_color: Node3D
var ship_nd: Node3D
var flame_o_c: Node3D
var flame_c_c: Node3D
var flame_o_n: Node3D
var flame_c_n: Node3D
var sparks_c: Array[MeshInstance3D] = []
var sparks_n: Array[MeshInstance3D] = []
var rings_c: Array[MeshInstance3D] = []
var rings_n: Array[MeshInstance3D] = []

var jet_mats: Array[ShaderMaterial] = []
var mat_post: ShaderMaterial
var mat_nd_override: ShaderMaterial
var hud_label: Label

var sw1_smooth_snap := true
var sw2_rgss_cel := true
var sw3_stable_outline := true
var elapsed := 0.0
var roll_timer := 0.0


func _load_img_tex(path: String, gen_mipmaps: bool = false) -> ImageTexture:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if gen_mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		return Node3D.new()
	return doc.generate_scene(state) as Node3D


func _find_by_name(node: Node, target: String) -> Node3D:
	if node.name == target and node is Node3D:
		return node as Node3D
	for c in node.get_children():
		var h := _find_by_name(c, target)
		if h != null:
			return h
	return null


func _apply_jet_materials(
	node: Node, is_nd: bool, sh_tri: Shader, sh_cel: Shader,
	t_top: Texture2D, t_bot: Texture2D, t_side: Texture2D,
	t_top_raw: Texture2D, t_bot_raw: Texture2D, t_side_raw: Texture2D
) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if is_nd:
			mi.material_override = mat_nd_override
		else:
			if mi.name == "MainHull" or mi.name == "TailFins":
				var m := ShaderMaterial.new()
				m.shader = sh_tri
				m.set_shader_parameter("top_tex", t_top)
				m.set_shader_parameter("bottom_tex", t_bot)
				m.set_shader_parameter("side_tex", t_side)
				m.set_shader_parameter("top_tex_raw", t_top_raw)
				m.set_shader_parameter("bottom_tex_raw", t_bot_raw)
				m.set_shader_parameter("side_tex_raw", t_side_raw)
				m.set_shader_parameter("is_tail_fin", mi.name == "TailFins")
				mi.material_override = m
				jet_mats.append(m)
			elif mi.name == "AfterburnerOuter":
				var mf := ShaderMaterial.new()
				mf.shader = sh_cel
				mf.set_shader_parameter("base_color", Color(1.0, 0.44, 0.12))
				mf.set_shader_parameter("emission_color", Color(1.0, 0.46, 0.10))
				mf.set_shader_parameter("emission_energy", 2.4)
				mi.material_override = mf
			elif mi.name == "AfterburnerCore":
				var mc := ShaderMaterial.new()
				mc.shader = sh_cel
				mc.set_shader_parameter("base_color", Color(1.0, 0.96, 0.78))
				mc.set_shader_parameter("emission_color", Color(1.0, 0.95, 0.72))
				mc.set_shader_parameter("emission_energy", 3.6)
				mi.material_override = mc
	for c in node.get_children():
		_apply_jet_materials(c, is_nd, sh_tri, sh_cel, t_top, t_bot, t_side, t_top_raw, t_bot_raw, t_side_raw)


func _build_exhaust_fx(parent: Node3D, is_nd: bool, sh_cel: Shader) -> Dictionary:
	var sp: Array[MeshInstance3D] = []
	var rg: Array[MeshInstance3D] = []
	var mat_sp: Material
	var mat_rg: Material
	if is_nd:
		mat_sp = mat_nd_override
		mat_rg = mat_nd_override
	else:
		var m1 := ShaderMaterial.new()
		m1.shader = sh_cel
		m1.set_shader_parameter("base_color", Color(1.0, 0.85, 0.36))
		m1.set_shader_parameter("emission_color", Color(1.0, 0.62, 0.16))
		m1.set_shader_parameter("emission_energy", 2.4)
		mat_sp = m1
		var m2 := ShaderMaterial.new()
		m2.shader = sh_cel
		m2.set_shader_parameter("base_color", Color(0.35, 0.92, 1.0))
		m2.set_shader_parameter("emission_color", Color(0.28, 0.88, 1.0))
		m2.set_shader_parameter("emission_energy", 2.6)
		mat_rg = m2

	for i in range(18):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.18, 0.18, 0.42)
		mi.mesh = bm
		mi.material_override = mat_sp
		parent.add_child(mi)
		sp.append(mi)
	for i in range(6):
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.16
		tm.outer_radius = 0.24
		tm.rings = 8
		tm.ring_segments = 6
		mi.mesh = tm
		mi.material_override = mat_rg
		parent.add_child(mi)
		rg.append(mi)
	return {"sparks": sp, "rings": rg}


func _build_world(
	vp: SubViewport, is_nd: bool, sh_tri: Shader, sh_cel: Shader,
	t_top: Texture2D, t_bot: Texture2D, t_side: Texture2D,
	t_top_raw: Texture2D, t_bot_raw: Texture2D, t_side_raw: Texture2D
) -> Dictionary:
	var w3d := Node3D.new()
	vp.add_child(w3d)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0) if is_nd else Color(0.12, 0.12, 0.22, 1.0)
	if not is_nd:
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.56, 0.46, 0.68)
		e.ambient_light_energy = 0.85
	env.environment = e
	w3d.add_child(env)

	if not is_nd:
		var key := DirectionalLight3D.new()
		key.light_color = Color(1.0, 0.90, 0.72)
		key.light_energy = 1.45
		key.rotation_degrees = Vector3(-35.0, 32.0, 0.0)
		w3d.add_child(key)
		var rim := DirectionalLight3D.new()
		rim.light_color = Color(0.42, 0.76, 1.0)
		rim.light_energy = 0.62
		rim.rotation_degrees = Vector3(24.0, -145.0, 0.0)
		w3d.add_child(rim)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.2
	cam.near = 0.5
	cam.far = 45.0
	w3d.add_child(cam)
	cam.current = true

	var ship := _load_glb("res://assets/starfighter_sculpted.glb")
	_apply_jet_materials(ship, is_nd, sh_tri, sh_cel, t_top, t_bot, t_side, t_top_raw, t_bot_raw, t_side_raw)
	w3d.add_child(ship)
	var fx := _build_exhaust_fx(w3d, is_nd, sh_cel)
	return {
		"cam": cam, "ship": ship,
		"flame_o": _find_by_name(ship, "AfterburnerOuter"),
		"flame_c": _find_by_name(ship, "AfterburnerCore"),
		"sparks": fx["sparks"], "rings": fx["rings"],
	}


func _ready() -> void:
	var sh_tri := load("res://shaders/starfighter_triplanar.gdshader") as Shader
	var sh_cel := load("res://shaders/pixel_cel.gdshader") as Shader
	var sh_nd := load("res://shaders/normal_depth_encode.gdshader") as Shader
	var sh_post := load("res://shaders/pixel_post_composite.gdshader") as Shader

	var t_top := _load_img_tex("res://assets/jet_top_tex.png", true)
	var t_bot := _load_img_tex("res://assets/jet_bottom_tex.png", true)
	var t_side := _load_img_tex("res://assets/jet_side_tex.png", true)
	var t_top_raw := _load_img_tex("res://assets/jet_top_tex.png", false)
	var t_bot_raw := _load_img_tex("res://assets/jet_bottom_tex.png", false)
	var t_side_raw := _load_img_tex("res://assets/jet_side_tex.png", false)
	var t_sky := _load_img_tex("res://assets/jet_sky_480x270.png", false)

	mat_nd_override = ShaderMaterial.new()
	mat_nd_override.shader = sh_nd

	color_vp = SubViewport.new()
	color_vp.size = Vector2i(NATIVE_W, NATIVE_H)
	color_vp.own_world_3d = true
	color_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(color_vp)

	nd_vp = SubViewport.new()
	nd_vp.size = Vector2i(NATIVE_W, NATIVE_H)
	nd_vp.own_world_3d = true
	nd_vp.transparent_bg = true
	nd_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(nd_vp)

	var cw := _build_world(color_vp, false, sh_tri, sh_cel, t_top, t_bot, t_side, t_top_raw, t_bot_raw, t_side_raw)
	var nw := _build_world(nd_vp, true, sh_tri, sh_cel, t_top, t_bot, t_side, t_top_raw, t_bot_raw, t_side_raw)
	cam_color = cw["cam"]; cam_nd = nw["cam"]
	ship_color = cw["ship"]; ship_nd = nw["ship"]
	flame_o_c = cw["flame_o"]; flame_c_c = cw["flame_c"]
	flame_o_n = nw["flame_o"]; flame_c_n = nw["flame_c"]
	sparks_c = cw["sparks"]; sparks_n = nw["sparks"]
	rings_c = cw["rings"]; rings_n = nw["rings"]

	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	mat_post = ShaderMaterial.new()
	mat_post.shader = sh_post
	mat_post.set_shader_parameter("color_tex", color_vp.get_texture())
	mat_post.set_shader_parameter("norm_depth_tex", nd_vp.get_texture())
	mat_post.set_shader_parameter("sky_tex", t_sky)
	mat_post.set_shader_parameter("native_res", Vector2(NATIVE_W, NATIVE_H))
	rect.material = mat_post
	add_child(rect)

	var cl := CanvasLayer.new()
	add_child(cl)
	hud_label = Label.new()
	hud_label.position = Vector2(24, 20)
	hud_label.add_theme_font_size_override("font_size", 22)
	cl.add_child(hud_label)
	_apply_switches()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1: sw1_smooth_snap = not sw1_smooth_snap
		KEY_2: sw2_rgss_cel = not sw2_rgss_cel
		KEY_3: sw3_stable_outline = not sw3_stable_outline
		KEY_SPACE: roll_timer = 3.1
	_apply_switches()


func _apply_switches() -> void:
	color_vp.msaa_3d = Viewport.MSAA_4X if sw2_rgss_cel else Viewport.MSAA_DISABLED
	for m in jet_mats:
		m.set_shader_parameter("use_anti_shimmer", sw2_rgss_cel)
		m.set_shader_parameter("use_cel_ramp", sw2_rgss_cel)
	mat_post.set_shader_parameter("enable_outlines", sw3_stable_outline)
	hud_label.text = "[1] Smooth Texel-Snap:%s  [2] 4-Tap RGSS+4xMSAA:%s  [3] Stable 1px Edge:%s  [Space] 360 Roll" % [
		"ON" if sw1_smooth_snap else "OFF",
		"ON" if sw2_rgss_cel else "OFF",
		"ON" if sw3_stable_outline else "OFF",
	]


func _process(delta: float) -> void:
	elapsed += delta
	var t := elapsed
	var cam_dir := Vector3(0.62, 0.52, 0.58).normalized()
	var raw_cam_pos := Vector3(sin(t * 1.25) * 0.68, cos(t * 0.95) * 0.30, 0.0) + cam_dir * 16.0
	var cam_basis := Transform3D().looking_at(-cam_dir, Vector3.UP).basis
	var final_cam_pos := raw_cam_pos
	var sub_uv := Vector2.ZERO

	if sw1_smooth_snap:
		var texel_world: float = cam_color.size / float(NATIVE_H)
		var px: float = raw_cam_pos.dot(cam_basis.x)
		var py: float = raw_cam_pos.dot(cam_basis.y)
		var pz: float = raw_cam_pos.dot(cam_basis.z)
		var sx: float = roundf(px / texel_world) * texel_world
		var sy: float = roundf(py / texel_world) * texel_world
		final_cam_pos = cam_basis.x * sx + cam_basis.y * sy + cam_basis.z * pz
		sub_uv = Vector2((px - sx) / texel_world / float(NATIVE_W), -(py - sy) / texel_world / float(NATIVE_H))

	cam_color.global_transform = Transform3D(cam_basis, final_cam_pos)
	cam_nd.global_transform = Transform3D(cam_basis, final_cam_pos)
	mat_post.set_shader_parameter("subpixel_shift_uv", sub_uv)
	mat_post.set_shader_parameter("sky_scroll_uv", Vector2(sin(t * 0.628) * 0.045, cos(t * 0.628) * 0.025))

	var cycle_t: float = fmod(t, 5.0)
	var u: float = clampf((cycle_t - 1.3) / 3.1, 0.0, 1.0)
	if roll_timer > 0.0:
		roll_timer = maxf(0.0, roll_timer - delta)
		u = 1.0 - (roll_timer / 3.1)
	var eased: float = u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
	var roll: float = eased * TAU + 0.22 * sin(t * 2.2)

	var ship_pos := Vector3(sin(t * 1.3) * 0.30, cos(t * 1.8) * 0.18, 0.0)
	var ship_rot := Basis.from_euler(Vector3(0.14 * sin(t * 1.6) + 0.06, 0.22 * sin(t * 1.1) - 0.15, roll))
	ship_color.position = ship_pos; ship_color.basis = ship_rot
	ship_nd.position = ship_pos; ship_nd.basis = ship_rot

	var pulse: float = 0.88 + 0.28 * sin(t * 38.0)
	for fn in [flame_o_c, flame_o_n]:
		if fn != null: fn.scale = Vector3(1.0, 1.0, pulse)
	for fc in [flame_c_c, flame_c_n]:
		if fc != null: fc.scale = Vector3(1.0, 1.0, 0.92 + 0.24 * cos(t * 45.0))

	for i in range(sparks_c.size()):
		var ph: float = fmod(t * 2.8 + float(i) / float(sparks_c.size()), 1.0)
		var side: float = -0.64 if (i % 2 == 0) else 0.64
		var wp := ship_pos + ship_rot * Vector3(side + sin(float(i) * 4.1 + t * 9.0) * 0.14 * ph, cos(float(i) * 2.9) * 0.12 * ph, 3.6 + ph * 5.2)
		var sc: float = maxf(0.08, (1.0 - ph) * 1.1)
		sparks_c[i].position = wp; sparks_c[i].basis = ship_rot; sparks_c[i].scale = Vector3.ONE * sc
		sparks_n[i].position = wp; sparks_n[i].basis = ship_rot; sparks_n[i].scale = Vector3.ONE * sc

	for i in range(rings_c.size()):
		var ph: float = fmod(t * 3.4 + float(i) / float(rings_c.size()), 1.0)
		var side: float = -0.64 if (i % 2 == 0) else 0.64
		var wp := ship_pos + ship_rot * Vector3(side, 0.0, 3.35 + ph * 2.4)
		var rb := ship_rot * Basis(Vector3.RIGHT, PI * 0.5)
		var sc: float = 0.72 + ph * 0.65
		rings_c[i].position = wp; rings_c[i].basis = rb; rings_c[i].scale = Vector3.ONE * sc
		rings_n[i].position = wp; rings_n[i].basis = rb; rings_n[i].scale = Vector3.ONE * sc
