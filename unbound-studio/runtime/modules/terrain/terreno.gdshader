shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

// Terreno de Unbound Studio: tres capas PBR (hierba, tierra, roca) mezcladas por
// los pesos de vértice COLOR. Jerba y tierra se proyectan desde arriba; la roca se
// proyecta en los tres planos para que no se estire en las pendientes.

uniform sampler2D tex_hierba : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_tierra : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_roca : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tinte_hierba = vec3(1.0);
uniform vec3 tinte_tierra = vec3(1.0);
uniform vec3 tinte_roca = vec3(1.0);
uniform float escala_uv = 0.22;

varying vec3 pos_mundo;
varying vec3 normal_mundo;
varying vec3 pesos;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	pesos = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(normal_mundo);
	vec3 p = pos_mundo * escala_uv;
	vec3 w = max(pesos, vec3(0.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 suelo = texture(tex_hierba, p.xz).rgb * tinte_hierba * w.x
		+ texture(tex_tierra, p.xz).rgb * tinte_tierra * w.y;
	vec3 r = pow(abs(n), vec3(4.0));
	r /= max(r.x + r.y + r.z, 0.0001);
	vec3 roca = texture(tex_roca, p.zy).rgb * r.x
		+ texture(tex_roca, p.xz).rgb * r.y
		+ texture(tex_roca, p.xy).rgb * r.z;
	ALBEDO = suelo + roca * tinte_roca * w.z;
	ROUGHNESS = 0.96;
	SPECULAR = 0.12;
}
