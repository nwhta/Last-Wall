// field.gdshader — ИЗМЕНЕНО 26.12.2026, 12:30 (новый файл): ЗЕМЛЯ ПОЛЯ БОЯ. Зачем и как — см. Maps._field в maps.gd.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask : filter_linear_mipmap, repeat_enable;
uniform float tile = 9.0;
uniform vec4 tint : source_color = vec4(1.0);
varying vec2 at;                         // место на земле в метрах

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 m = texture(mask, at / 46.0).rgb;          // крупный узор: повтор раз в 46 м
	float fine = texture(mask, at / 7.3).g;         // тот же узор мельче — рвёт ровные края пятен
	vec3 d = texture(dirt, at / tile).rgb * tint.rgb;
	vec3 g = texture(grass, at / (tile * 0.8)).rgb * vec3(0.62, 0.64, 0.5);
	float gk = smoothstep(0.35, 0.65, m.r * 0.8 + (fine - 0.5) * 0.9);
	vec3 c = mix(d, g, gk);
	float wet = smoothstep(0.45, 0.8, m.b + (fine - 0.5) * 0.6) * (1.0 - gk);
	c = mix(c, texture(mud, at / (tile * 0.85)).rgb * 0.95, wet);          // сырая глина с лужицами
	c *= mix(0.7, 1.3, clamp(m.g * 0.7 + fine * 0.3, 0.0, 1.0));       // светлые и тёмные места
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
