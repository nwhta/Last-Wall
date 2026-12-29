// toy_zombie.gdshader — ИЗМЕНЕНО 27.12.2026 (новый файл; ЗАДАНИЕ 13 ChatGPT — игрушечные зомби).
// Картинка зомби из полосы шагов (4 кадра в ряд). Один материал на вид зомби и вариант ран — общий для всей толпы.
// А то, что у каждого своё, передаём «на экземпляр» (instance uniform — своё значение у каждого узла):
//   frame — какой кадр шага показать (0…3), flash — вспышка цветом при попадании, fade — растворение после смерти,
//   flip — зеркально (толпа выглядит разнообразнее).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
instance uniform float frame = 0.0;
instance uniform vec4 flash = vec4(0.0);
instance uniform float fade = 1.0;
instance uniform float flip = 0.0;

void vertex() {
	// «Лицом к камере» (billboard): берём оси камеры вместо осей узла, а размер узла сохраняем.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	float u = flip > 0.5 ? 1.0 - UV.x : UV.x;
	UV = vec2((u + floor(frame)) * 0.25, UV.y);      // 4 кадра в ряд: кадр k — это четверть картинки
}

void fragment() {
	vec4 c = texture(atlas, UV);
	if (c.a < 0.5) {
		discard;                                     // прозрачное вырезаем (без сортировки — быстро)
	}
	// растворение: «сито» по пикселям экрана — с каждым кадром дырок больше (прозрачности со смешиванием не нужно)
	float sieve = fract(sin(dot(floor(FRAGCOORD.xy * 0.5), vec2(12.9898, 78.233))) * 43758.5453);
	if (sieve > fade) {
		discard;
	}
	ALBEDO = mix(c.rgb, flash.rgb, flash.a);
	NORMAL = vec3(0.0, 0.0, 1.0);                     // картинка смотрит на нас — свет как на плоскость к камере
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
