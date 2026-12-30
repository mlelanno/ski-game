extends CompositorEffect
## Flou de mouvement de la caméra, discret. Godot n'en fournit pas : chaque pixel est replacé là où
## il était à l'image d'avant, puis étalé le long de ce trajet. Le skieur (capsule autour de `feet`) reste net,
## l'interface est dessinée après. La longueur ne dépend pas du nombre d'images par seconde.

const SHUTTER := 1.0 / 60.0   ## à force 1, traînée du chemin parcouru en 1/60 s
const LONGEST := 0.022        ## traînée la plus longue, en part de la hauteur d'écran

const CODE := "#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform image2D target;
layout(set = 0, binding = 1) uniform sampler2D source;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(push_constant, std430) uniform Params {
	vec4 back[3];   // repère caméra actuel -> précédent
	vec4 lens;      // P00, P11, puis A et B : distance = A / (profondeur + B)
	vec4 feet;      // pieds du skieur en repère caméra ; w = force
	vec4 up;        // verticale en repère caméra ; w = longueur maximale (pixels)
	ivec2 size;
	int copy;
	int pad;
} p;

vec3 view_at(vec2 uv) {
	float far = p.lens.z / (textureLod(depth_tex, uv, 0.0).r + p.lens.w);
	return vec3((uv.x * 2.0 - 1.0) / p.lens.x, (1.0 - uv.y * 2.0) / p.lens.y, -1.0) * far;
}

bool skier(vec3 v) {
	vec3 d = v - p.feet.xyz;
	d -= p.up.xyz * clamp(dot(d, p.up.xyz), 0.2, 1.7);
	return dot(d, d) < 1.1;
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, p.size))) return;
	if (p.copy == 1) {
		imageStore(target, at, texelFetch(source, at, 0));
		return;
	}
	vec2 uv = (vec2(at) + 0.5) / vec2(p.size);
	vec3 v = view_at(uv);
	vec4 base = texelFetch(source, at, 0);
	vec3 o = vec3(dot(p.back[0], vec4(v, 1.0)), dot(p.back[1], vec4(v, 1.0)), dot(p.back[2], vec4(v, 1.0)));
	if (skier(v) || o.z > -0.05) {
		imageStore(target, at, base);
		return;
	}
	vec2 was = vec2(o.x * p.lens.x, -o.y * p.lens.y) / -o.z * 0.5 + 0.5;
	vec2 trail = (uv - was) * p.feet.w;
	float len = length(trail * vec2(p.size));
	if (len < 0.7) {
		imageStore(target, at, base);
		return;
	}
	trail *= min(1.0, p.up.w / len);
	vec4 sum = base;
	float n = 1.0;
	for (int i = 0; i < 10; i++) {
		vec2 q = uv + trail * ((float(i) + 0.5) / 10.0 - 0.5);
		if (any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0))) || skier(view_at(q))) continue;
		sum += textureLod(source, q, 0.0);
		n += 1.0;
	}
	imageStore(target, at, vec4(sum.rgb / n, base.a));
}
"

var strength := 0.0
var feet := Vector3.ZERO

var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _linear: RID
var _last := Transform3D()
var _last_time := 0


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	RenderingServer.call_on_render_thread(_compile)


func _compile() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var source := RDShaderSource.new()
	source.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	source.source_compute = CODE
	var spirv := _rd.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error("Flou de mouvement : " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipe = _rd.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = _rd.sampler_create(state)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for rid in [_shader, _linear]:   # le pipeline part avec son shader
			if rid.is_valid():
				_rd.free_rid(rid)


func _render_callback(_type: int, data: RenderData) -> void:
	var scene := data.get_render_scene_data()
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not _pipe.is_valid() or scene == null or buffers == null:
		return
	var now := scene.get_cam_transform()
	var ticks := Time.get_ticks_usec()
	var dt := (ticks - _last_time) / 1e6
	var back := _last.affine_inverse().basis * now.basis
	var move := _last.basis.inverse() * (now.origin - _last.origin)
	_last = now
	_last_time = ticks
	# Coupe de caméra, retour au départ ou reprise après une pause : rien à étaler.
	if dt > 0.2 or move.length() > 60.0 * dt + 1.0 or back.z.z < 0.9 or (move.length() < 0.001 and back.z.z > 0.9999999):
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	if not buffers.has_texture(&"flou", &"copie"):
		buffers.create_texture(&"flou", &"copie", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
			RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT,
			RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var color := buffers.get_color_layer(0)
	var copy := buffers.get_texture_slice(&"flou", &"copie", 0, 0, 1, 1)
	var depth := buffers.get_depth_layer(0)
	var proj := scene.get_cam_projection()
	# Selon la version, la projection arrive brute (z de -1 à 1) ou déjà convertie (1 au plus près, 0 au loin).
	var lens := Vector2(proj.w.z, proj.z.z) if absf(proj.z.z) < 0.5 else Vector2(-proj.w.z, -1.0 - proj.z.z) * 0.5
	var to_view := now.affine_inverse()
	var foot := to_view * feet
	var up := to_view.basis * Vector3.UP
	var params := PackedFloat32Array([
		back.x.x, back.y.x, back.z.x, move.x,
		back.x.y, back.y.y, back.z.y, move.y,
		back.x.z, back.y.z, back.z.z, move.z,
		proj.x.x, absf(proj.y.y), lens.x, lens.y,
		foot.x, foot.y, foot.z, strength * SHUTTER / maxf(dt, 0.001),
		up.x, up.y, up.z, LONGEST * size.y]).to_byte_array()
	_run(copy, color, depth, params + PackedInt32Array([size.x, size.y, 1, 0]).to_byte_array(), size)
	_run(color, copy, depth, params + PackedInt32Array([size.x, size.y, 0, 0]).to_byte_array(), size)


func _run(target: RID, source: RID, depth: RID, params: PackedByteArray, size: Vector2i) -> void:
	var out := RDUniform.new()
	out.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	out.binding = 0
	out.add_id(target)
	var uniforms: Array[RDUniform] = [out]
	for i in 2:
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		u.binding = i + 1
		u.add_id(_linear)
		u.add_id([source, depth][i])
		uniforms.append(u)
	var set_ := UniformSetCacheRD.get_cache(_shader, 0, uniforms)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipe)
	_rd.compute_list_bind_uniform_set(list, set_, 0)
	_rd.compute_list_set_push_constant(list, params, params.size())
	_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()
