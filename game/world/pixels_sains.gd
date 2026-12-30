extends CompositorEffect
## Filet de sécurité : un seul calcul invalide (infini, division par zéro) dans un matériau donne un point noir,
## que la lueur étale en gros halo blanc. Chaque pixel invalide reprend ici la couleur de ses voisins sains,
## avant la lueur. Les pixels sains ne sont pas réécrits.

const CODE := "#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform image2D target;
layout(push_constant, std430) uniform Params { ivec2 size; ivec2 pad; } p;

// Lu dans les bits : le compilateur a le droit de supprimer isnan().
bool sain(vec3 c) {
	uvec3 b = floatBitsToUint(c) & 0x7f800000u;
	return all(notEqual(b, uvec3(0x7f800000u))) && all(lessThan(abs(c), vec3(20000.0)));
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, p.size))) return;
	vec4 c = imageLoad(target, at);
	if (sain(c.rgb)) return;
	vec3 sum = vec3(0.0);
	float n = 0.0;
	for (int r = 1; r <= 32 && n < 1.0; r *= 2) {
		for (int i = 0; i < 8; i++) {
			ivec2 d = ivec2(round(vec2(cos(float(i) * 0.7854), sin(float(i) * 0.7854)) * float(r)));
			vec3 v = imageLoad(target, clamp(at + d, ivec2(0), p.size - 1)).rgb;
			if (sain(v)) { sum += v; n += 1.0; }
		}
	}
	imageStore(target, at, vec4(sum / max(n, 1.0), 1.0));
}
"

var _rd: RenderingDevice
var _shader: RID
var _pipe: RID


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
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
		push_error("Pixels invalides : " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipe = _rd.compute_pipeline_create(_shader)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd and _shader.is_valid():
		_rd.free_rid(_shader)   # le pipeline part avec son shader


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not _pipe.is_valid() or buffers == null:
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.binding = 0
	u.add_id(buffers.get_color_layer(0))
	var params := PackedInt32Array([size.x, size.y, 0, 0]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipe)
	_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, [u] as Array[RDUniform]), 0)
	_rd.compute_list_set_push_constant(list, params, params.size())
	_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()