// building.gdshader — ИЗМЕНЕНО 29.12.2026, 19:10 (новый файл; Никита: «должны быть шейдеры и материалы зданий — здания никакие»).
// МАТЕРИАЛ ЗДАНИЙ. Что он добавляет к обычной картинке:
//   1) КАРТА НОРМАЛЕЙ (tools/make_normals.py) — свет цепляется за доски, швы, заклёпки: плоские стены становятся рельефными;
//   2) ЗАТЕНЕНИЕ ЩЕЛЕЙ (AO) — углубления темнее в тени;
//   3) ГРЯЗЬ У ЗЕМЛИ — нижние ~0.8 м здания темнее и «пыльнее» (дождь и ноги забрызгали низ стен) — здание «стоит» на земле,
//      а не парит над ней;
//   4) КРЫШИ ЧУТЬ СВЕТЛЕЕ — то, что смотрит в небо, выгорело на солнце: сверху камеры крыши легко отличить от стен;
//   5) МАТОВОСТЬ — без пластикового блика (roughness высокая), лёгкий металлический отблеск только на светлых местах.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float normal_strength = 1.3;
uniform float grime_height = 0.8;        // метров от земли (в мире) — до куда доходит грязь
uniform vec3 tint = vec3(0.92);          // общий множитель цвета (как было в матовом материале)
uniform float ground_y = 0.0;            // высота земли в мире
// ИЗМЕНЕНО 29.12.2026 23:30: насыщенность и СВЕТ В ОКНАХ
uniform float saturation = 1.0;          // 1 — как на картинке, больше — сочнее
uniform sampler2D glow_tex : hint_default_black, filter_linear_mipmap, repeat_disable;  // где окна: белое — светится
uniform vec3 glow_color : source_color = vec3(1.0, 0.72, 0.36);                          // тёплая лампочка
uniform float glow_k = 1.0;              // сила света этого здания
uniform float glow_power = 0.0;          // 0 днём … 1 ночью (castle.gd меняет вместе с временем суток)

varying float world_y;
varying float up_facing;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	up_facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;    // 1 — смотрит в небо (крыша), 0 — стена
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	vec3 col = c.rgb * tint;
	col = max(mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, saturation), vec3(0.0));   // дальше от серого — сочнее
	// грязь у земли: плавно от 0 (на высоте grime_height) до 1 (у самой земли)
	float g = 1.0 - smoothstep(0.0, grime_height, world_y - ground_y);
	col = mix(col, col * vec3(0.62, 0.56, 0.5), g * 0.55);
	// выгоревшие крыши
	col *= 1.0 + 0.12 * smoothstep(0.6, 0.95, up_facing);
	ALBEDO = col;
	// ИЗМЕНЕНО 19:45: прозрачные места листа (вокруг мачт, перил, антенн) вырезаются — деталь «ажурная», а не коробка
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = texture(ao_tex, UV).r;
	AO_LIGHT_AFFECT = 0.35;                            // щели темнее и на солнце, не только в тени
	// окно светится: ровный свет лампы + рисунок окна (решётка и рама остаются видны)
	float lum = dot(c.rgb, vec3(0.333));
	EMISSION = glow_color * texture(glow_tex, UV).r * glow_power * glow_k * (0.25 + lum * 3.0);
	ROUGHNESS = 0.88;
	// металлический отблеск только у светлых (оцинкованных, крашеных) мест — ржавчина и бетон матовые
	SPECULAR = 0.15 + 0.25 * smoothstep(0.55, 0.8, dot(c.rgb, vec3(0.333)));
}
