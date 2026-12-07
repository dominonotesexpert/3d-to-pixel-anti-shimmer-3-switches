extends Node
## Interactive Razor-Sharp 60 FPS 3D-to-Pixel Starfighter Lab (Godot 4.7.2)
## Controls:
##   1 = Switch 1: 1:1 Texel-Matched Grid (640x360) + Sub-Pixel Camera Snap
##   2 = Switch 2: Pure NEAREST (Zero MSAA/Mipmap Blur) + Crisp 3-Band Cel Light
##   3 = Switch 3: Binary 1px Hull-Only Silhouette Contour (Plasma Exhaust Excluded!)
##   4 = Compare Bad 8FPS Angle-Snap (feel why angle-stepping tutorials stutter!)
##   Space = Trigger 360-degree continuous barrel roll

const NATIVE_W := 640
const NATIVE_H := 360

var color_vp: SubViewport
var nd_vp: SubViewport
var fx_vp: SubViewport
var cam_color: Camera3D
var cam_nd: Camera3D
var cam_fx: Camera3D
var ship_color: Node3D
var ship_nd: Node3D
var fx_root: Node3D
var flame_meshes: Array[MeshInstance3D] = []
var flame_mats: Array[ShaderMaterial] = []
var jet_mats: Array[ShaderMaterial] = []
var mat_post: ShaderMaterial
var mat_nd: ShaderMaterial
var hud_label: Label

var sw1_grid_snap := true
var sw2_pure_nearest := true
var sw3_hull_outline := true
var bad_8fps := false
var elapsed := 0.0
var roll_timer := 0.0


func _load_tex(path: String, gen_mip: bool) -> ImageTexture:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if gen_mip:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(path), state)
	return doc.generate_scene(state) as Node3D


func _setup_ship_mats(node: Node, is_nd: bool, sh_tri: Shader, t_s: Array, t_b: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.name == "AfterburnerOuter" or mi.name == "AfterburnerCore":
			mi.visible = false
		elif is_nd:
			if mi.name == "TailFins":
				var mnd := ShaderMaterial.new()
				mnd.shader = mat_nd.shader
				mnd.set_shader_parameter("side_tex_sharp", t_s[2])
				mnd.set_shader_parameter("is_tail_fin", true)
				mi.material_override = mnd
			else:
				mi.material_override = mat_nd
		elif mi.name == "MainHull" or mi.name == "TailFins":
			var m := ShaderMaterial.new()
			m.shader = sh_tri
			m.set_shader_parameter("top_tex_sharp", t_s[0])
			m.set_shader_parameter("bottom_tex_sharp", t_s[1])
			m.set_shader_parameter("side_tex_sharp", t_s[2])
			m.set_shader_parameter("top_tex_blur", t_b[0])
			m.set_shader_parameter("bottom_tex_blur", t_b[1])
			m.set_shader_parameter("side_tex_blur", t_b[2])
			m.set_shader_parameter("is_tail_fin", mi.name == "TailFins")
			mi.material_override = m
			jet_mats.append(m)
	for c in node.get_children():
		_setup_ship_mats(c, is_nd, sh_tri, t_s, t_b)


func _build_clean_thrusters(parent: Node3D) -> void:
	var sh_plasma := load("res://shaders/thruster_plasma.gdshader") as Shader
	var specs := [
		[0.23, 0.015, 1.75, 2.86, 0.92],
		[0.14, 0.010, 1.05, 2.84, 1.15],
	]
	for side in [-0.66, 0.66]:
		for s in specs:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.bottom_radius = s[0]
			cm.top_radius = s[1]
			cm.height = s[2]
			cm.radial_segments = 12
			cm.cap_top = false
			cm.cap_bottom = false
			mi.mesh = cm
			mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			mi.position = Vector3(side, 0.0, s[3] + s[2] * 0.5)
			var mat := ShaderMaterial.new()
			mat.shader = sh_plasma
			mat.set_shader_parameter("jet_len", s[2])
			mat.set_shader_parameter("intensity", s[4])
			mi.material_override = mat
			parent.add_child(mi)
			flame_meshes.append(mi)
			flame_mats.append(mat)


func _build_vp(size_i: Vector2i, transp: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size_i
	vp.own_world_3d = true
	vp.transparent_bg = transp
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	add_child(vp)
	return vp


func _setup_env_cam(vp: SubViewport, is_lit: bool) -> Camera3D:
	var w := Node3D.new()
	vp.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	if is_lit:
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.68, 0.74, 0.90)
		e.ambient_light_energy = 0.55
	env.environment = e
	w.add_child(env)
	if is_lit:
		var key := DirectionalLight3D.new()
		key.light_color = Color(1.0, 0.96, 0.88)
		key.light_energy = 1.25
		key.rotation_degrees = Vector3(-38.0, 36.0, 0.0)
		w.add_child(key)
		var rim := DirectionalLight3D.new()
		rim.light_color = Color(0.38, 0.74, 1.0)
		rim.light_energy = 0.65
		rim.rotation_degrees = Vector3(22.0, -145.0, 0.0)
		w.add_child(rim)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.6
	cam.near = 0.5
	cam.far = 45.0
	w.add_child(cam)
	cam.current = true
	return cam


func _ready() -> void:
	var sh_tri := load("res://shaders/starfighter_triplanar.gdshader") as Shader
	var sh_nd := load("res://shaders/normal_depth_encode.gdshader") as Shader
	var sh_post := load("res://shaders/pixel_post_composite.gdshader") as Shader

	var t_s := [_load_tex("res://assets/jet_top_tex.png", false), _load_tex("res://assets/jet_bottom_tex.png", false), _load_tex("res://assets/jet_side_tex.png", false)]
	var t_b := [_load_tex("res://assets/jet_top_tex.png", true), _load_tex("res://assets/jet_bottom_tex.png", true), _load_tex("res://assets/jet_side_tex.png", true)]

	mat_nd = ShaderMaterial.new()
	mat_nd.shader = sh_nd

	color_vp = _build_vp(Vector2i(NATIVE_W, NATIVE_H), true)
	nd_vp = _build_vp(Vector2i(NATIVE_W, NATIVE_H), true)
	fx_vp = _build_vp(Vector2i(NATIVE_W, NATIVE_H), true)

	cam_color = _setup_env_cam(color_vp, true)
	cam_nd = _setup_env_cam(nd_vp, false)
	cam_fx = _setup_env_cam(fx_vp, false)

	ship_color = _load_glb("res://assets/starfighter_sculpted.glb")
	_setup_ship_mats(ship_color, false, sh_tri, t_s, t_b)
	cam_color.get_parent().add_child(ship_color)

	ship_nd = _load_glb("res://assets/starfighter_sculpted.glb")
	_setup_ship_mats(ship_nd, true, sh_tri, t_s, t_b)
	cam_nd.get_parent().add_child(ship_nd)

	var ship_fx_occ := _load_glb("res://assets/starfighter_sculpted.glb")
	var occ_mat := StandardMaterial3D.new()
	occ_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	occ_mat.albedo_color = Color(0, 0, 0, 1)
	var q := [ship_fx_occ]
	while not q.is_empty():
		var n: Node = q.pop_back()
		if n is MeshInstance3D:
			if n.name == "AfterburnerOuter" or n.name == "AfterburnerCore":
				n.visible = false
			else:
				n.material_override = occ_mat
		for c in n.get_children():
			q.append(c)
	fx_root = Node3D.new()
	fx_root.add_child(ship_fx_occ)
	_build_clean_thrusters(fx_root)
	cam_fx.get_parent().add_child(fx_root)

	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	mat_post = ShaderMaterial.new()
	mat_post.shader = sh_post
	mat_post.set_shader_parameter("color_tex", color_vp.get_texture())
	mat_post.set_shader_parameter("norm_depth_tex", nd_vp.get_texture())
	mat_post.set_shader_parameter("fx_tex", fx_vp.get_texture())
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
		KEY_1: sw1_grid_snap = not sw1_grid_snap
		KEY_2: sw2_pure_nearest = not sw2_pure_nearest
		KEY_3: sw3_hull_outline = not sw3_hull_outline
		KEY_4: bad_8fps = not bad_8fps
		KEY_SPACE: roll_timer = 3.2
	_apply_switches()


func _apply_switches() -> void:
	color_vp.msaa_3d = Viewport.MSAA_DISABLED if sw2_pure_nearest else Viewport.MSAA_4X
	for m in jet_mats:
		m.set_shader_parameter("use_sharp_pixel", sw2_pure_nearest)
		m.set_shader_parameter("use_cel_ramp", sw2_pure_nearest)
	mat_post.set_shader_parameter("coarse_before_mode", not sw1_grid_snap)
	mat_post.set_shader_parameter("enable_outlines", sw3_hull_outline)
	hud_label.text = "[1] 1:1 Grid+CamSnap:%s  [2] Pure NEAREST (0 Blur):%s  [3] 1px Hull Edge:%s  [4] Bad 8FPS:%s  [Space] Roll" % [
		"ON" if sw1_grid_snap else "OFF",
		"ON" if sw2_pure_nearest else "BLUR",
		"ON" if sw3_hull_outline else "OFF",
		"ON" if bad_8fps else "OFF",
	]


func _process(delta: float) -> void:
	elapsed += delta
	var t := elapsed
	var cam_dir := Vector3(0.58, 0.56, 0.59).normalized()
	var raw_cam_pos := Vector3(sin(t * 1.25) * 0.52, cos(t * 0.95) * 0.24, 0.0) + cam_dir * 16.0
	var cam_basis := Transform3D().looking_at(-cam_dir, Vector3.UP).basis
	var final_cam_pos := raw_cam_pos
	var sub_uv := Vector2.ZERO

	if sw1_grid_snap:
		var texel_world: float = cam_color.size / float(NATIVE_H)
		var px: float = raw_cam_pos.dot(cam_basis.x)
		var py: float = raw_cam_pos.dot(cam_basis.y)
		var pz: float = raw_cam_pos.dot(cam_basis.z)
		var sx: float = roundf(px / texel_world) * texel_world
		var sy: float = roundf(py / texel_world) * texel_world
		final_cam_pos = cam_basis.x * sx + cam_basis.y * sy + cam_basis.z * pz
		sub_uv = Vector2((px - sx) / texel_world / float(NATIVE_W), -(py - sy) / texel_world / float(NATIVE_H))

	var cxf := Transform3D(cam_basis, final_cam_pos)
	cam_color.global_transform = cxf
	cam_nd.global_transform = cxf
	cam_fx.global_transform = cxf
	mat_post.set_shader_parameter("subpixel_shift_uv", sub_uv)
	mat_post.set_shader_parameter("time_sec", t)

	var cycle_t: float = fmod(t, 5.0)
	var u: float = clampf((cycle_t - 1.2) / 3.2, 0.0, 1.0)
	if roll_timer > 0.0:
		roll_timer = maxf(0.0, roll_timer - delta)
		u = 1.0 - (roll_timer / 3.2)
	var eased: float = u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
	var roll: float = eased * TAU + 0.20 * sin(t * 2.2)
	var yaw: float = 0.20 * sin(t * 1.1) - 0.12
	var pitch: float = 0.12 * sin(t * 1.6) + 0.06
	if bad_8fps:
		var step_a := TAU / 24.0
		roll = roundf(roll / step_a) * step_a
		yaw = roundf(yaw / step_a) * step_a
		pitch = roundf(pitch / step_a) * step_a

	var ship_pos := Vector3(sin(t * 1.3) * 0.24, cos(t * 1.8) * 0.14, 0.0)
	var ship_rot := Basis.from_euler(Vector3(pitch, yaw, roll))
	ship_color.position = ship_pos; ship_color.basis = ship_rot
	ship_nd.position = ship_pos; ship_nd.basis = ship_rot
	fx_root.position = ship_pos; fx_root.basis = ship_rot

	var pulse: float = 0.90 + 0.16 * sin(t * 42.0)
	for i in range(flame_meshes.size()):
		flame_meshes[i].scale = Vector3(1.0, pulse, 1.0)
		flame_mats[i].set_shader_parameter("time_sec", t)
