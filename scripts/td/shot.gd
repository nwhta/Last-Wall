# shot.gd
# СНАРЯД: тяжёлое ядро, которое летит к цели ПО ДУГЕ (баллистика).
# ИЗМЕНЕНО: раньше летел по прямой и быстро («лазер»). Теперь — стимпанк:
#   медленно, по параболе, тёмный чугун, за ним дымный след, при падении — тяжёлый удар.
#
# КАК СЧИТАЕТСЯ ДУГА (без сложной физики, но выглядит как настоящая баллистика):
#   s — доля пути от 0 (вылет) до 1 (попадание), растёт со временем.
#   Позиция = точка на прямой «старт → цель» (lerp по s) + подъём вверх.
#   Подъём = 4 · h · s · (1 - s) — это парабола: 0 в начале, максимум h посередине, 0 в конце.
#   Цель двигается → каждый кадр берём её текущую позицию, дуга плавно «доворачивает» к ней.
extends MeshInstance3D

const Effects = preload("res://scripts/td/effects.gd")

var target: Node3D
var damage: float = 10.0
var speed: float = 10.0         # ИЗМЕНЕНО: горизонтальная скорость, м/с (медленно — снаряд тяжёлый)
var color: Color = Color(0.2, 0.2, 0.22)
var radius: float = 0.15
var world: Node3D
var arc_factor: float = 0.22    # ИЗМЕНЕНО: высота дуги = arc_factor × расстояние (выше = «навесом»)

# Свойства от карт
var source := ""            # кто стрелял: "gun" — важно для «Проводимости»
var explosive := false      # «Разрывное ядро»
var incendiary := false     # «Зажигательная смесь»
var knockback := false      # мортира «Knockback»
var shrapnel := false       # мортира «Shrapnel»
var fragments := false      # ИЗМЕНЕНО (21:23): пушка «Осколки» — ядро раскалывается на 4 куска
var piercing := false       # ИЗМЕНЕНО: пулемёт «Piercing Rounds» — пуля задевает врага позади
var target_point = null     # ИЗМЕНЕНО: ручной выстрел — падает в ТОЧКУ (target = null)
# ИЗМЕНЕНО (18.12.2026): СПЛЭШ ядра пушки. 0 = без сплэша (пули, дробь).
#   Цель получает полный урон, все остальные в радиусе — damage × splash_mult.
#   Выстрел в точку (пальцем): цели нет → все в радиусе получают полный урон.
var splash_radius := 0.0
var splash_mult := 0.4
# ИЗМЕНЕНО: ТРАССЕР — пуля/дробина рисуется светящейся «чёрточкой» вдоль полёта, чтобы её было видно
var tracer := false
var incendiary_bullet := false
var miss := false
var is_bomb := false         # ИЗМЕНЕНО (21:20): ядро гарпии — при падении на башню маленький взрыв            # ИЗМЕНЕНО: снаряд-промах (летит в точку рядом с целью)
var flak_radius := 0.0       # ИЗМЕНЕНО: зенитный снаряд — разрыв в воздухе, бьёт летающих в этом радиусе   # ИЗМЕНЕНО: пулемёт «Incendiary Belt» — эта пуля поджигает врага
var tracer_length := 0.6
# ИЗМЕНЕНО 29.12.2026 (Никита: «плевуны плюются шариками — никуда не годится; пусть слизью, которая тянется»):
#   acid = true — КИСЛОТНЫЙ ПЛЕВОК: полупрозрачная вытянутая струя (как трассер, но толще и длиннее), по пути роняет
#   капли, при попадании — кислотная клякса. Летит не всегда точно (промах выбирает Effects.acid_spit).
var acid := false
var _drip_t := 0.0
# ИЗМЕНЕНО 24.12, 20:30 (Никита: «ядро пушки изменить на пулю, на снаряд; летит по траектории, но в 2 раза быстрее»):
#   shell = true — вместо чугунного шара АРТИЛЛЕРИЙСКИЙ СНАРЯД: латунная гильза-корпус с тёмным носом,
#   летит носом вперёд (поворачиваем по направлению полёта), за ним — светящийся трассер-хвост.
var shell := false

var _start: Vector3
var _last_target_pos: Vector3
var _flight_time := 1.0     # сколько секунд лететь (считается из расстояния и скорости)
var _arc_height := 1.0
var _t := 0.0
var _smoke_timer := 0.0


func _ready() -> void:
	if tracer:
		# Тонкий длинный брусок вдоль оси Z. look_at поворачивает -Z по направлению полёта.
		var streak := BoxMesh.new()
		streak.size = Vector3(radius, radius, tracer_length)
		mesh = streak
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # светится сам, тень не нужна
		glow.albedo_color = color
		if acid:                                   # слизь полупрозрачная, а не светящаяся чёрточка
			glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glow.albedo_color = Color(color, 0.75)
			streak.size = Vector3(radius, radius * 0.7, tracer_length)
		material_override = glow
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	mesh = sphere
	# ИЗМЕНЕНО: обычный (освещаемый) металл — выглядит тяжёлым, а не «светящимся лазером»
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.6
	material.roughness = 0.5
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON  # тень от ядра на земле — видна дуга


# ИЗМЕНЕНО: старт считаем, когда снаряд уже поставлен в мир (Effects.shot ставит позицию ПОСЛЕ add_child)
func _start_flight() -> void:
	if shell:
		_make_shell()
	_start = global_position
	if is_instance_valid(target):
		_last_target_pos = target.global_position + Vector3(0, 0.4, 0)
	elif target_point != null:
		_last_target_pos = target_point   # ИЗМЕНЕНО: ручной выстрел в точку
	else:
		_last_target_pos = _start
	# Время полёта = расстояние / скорость; высота дуги растёт с расстоянием
	var distance := Vector2(_last_target_pos.x - _start.x, _last_target_pos.z - _start.z).length()
	_flight_time = maxf(distance / speed, 0.25)
	_arc_height = maxf(distance * arc_factor, 0.8)


func _physics_process(delta: float) -> void:
	if _t == 0.0:
		_start_flight()
	# Цель жива → обновляем точку, куда летим (цель двигается!)
	if is_instance_valid(target):
		_last_target_pos = target.global_position + Vector3(0, 0.4, 0)

	_t += delta
	var s := clampf(_t / _flight_time, 0.0, 1.0)
	var flat := _start.lerp(_last_target_pos, s)          # точка на прямой
	var lift := 4.0 * _arc_height * s * (1.0 - s)          # парабола вверх
	var previous := global_position
	global_position = flat + Vector3(0, lift, 0)
	# ИЗМЕНЕНО: трассер (и снаряд пушки — ИЗМЕНЕНО 24.12, 20:30) поворачиваем «носом» по направлению движения
	if tracer or shell:
		var dir := global_position - previous
		if dir.length() > 0.001 and absf(dir.normalized().y) < 0.98:
			look_at(global_position + dir, Vector3.UP)

	if acid:                                       # капли слизи срываются с плевка и падают
		_drip_t -= delta
		if _drip_t <= 0.0:
			_drip_t = 0.05
			Effects.acid_drop(world, global_position, color)
	# ИЗМЕНЕНО: дымный след убран — квадратные частицы в центре экрана выглядели как «пиксели».
	# Ядро и так хорошо видно: тёмный шар + тень на земле.

	if s >= 1.0:
		_hit()


# ИЗМЕНЕНО 24.12, 20:30: модель снаряда. Сам узел (MeshInstance3D) «прозрачный» (mesh = null),
#   а внутри — дети, вытянутые вдоль оси −Z (это «нос»: look_at направляет −Z по полёту):
#   корпус — латунный цилиндр, нос — тёмный конус, сзади — светящийся оранжевый трассер.
#   Материалы общие для всех снарядов (static) — каждый выстрел не создаёт новые.
static var _shell_mats := {}

func _make_shell() -> void:
	mesh = null
	if _shell_mats.is_empty():
		var brass := StandardMaterial3D.new()
		brass.albedo_color = Color(0.72, 0.55, 0.25)
		brass.metallic = 0.8
		brass.roughness = 0.35
		var nose := StandardMaterial3D.new()
		nose.albedo_color = Color(0.2, 0.22, 0.2)
		nose.metallic = 0.5
		nose.roughness = 0.5
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.render_priority = 10   # ИЗМЕНЕНО 28.12.2026, 19:00: свечение снаряда поверх пятен
		glow.albedo_color = Color(1.0, 0.62, 0.2, 0.85)
		_shell_mats = {"brass": brass, "nose": nose, "glow": glow}
	var r := radius * 0.55
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = r * 4.0
	cyl.radial_segments = 8
	body.mesh = cyl
	body.material_override = _shell_mats.brass
	body.rotation.x = PI / 2                 # цилиндр стоит вдоль Y → кладём вдоль Z
	add_child(body)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0                      # конус: верх острый
	cm.bottom_radius = r
	cm.height = r * 2.2
	cm.radial_segments = 8
	cone.mesh = cm
	cone.material_override = _shell_mats.nose
	cone.rotation.x = -PI / 2                # острием вперёд (−Z)
	cone.position.z = -r * 3.1
	add_child(cone)
	var tail := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(r * 1.2, r * 1.2, r * 9.0)
	tail.mesh = tb
	tail.material_override = _shell_mats.glow
	tail.position.z = r * 6.5                # хвост позади корпуса
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tail)


func _hit() -> void:
	var hit_pos := global_position
	# ИЗМЕНЕНО: ЗЕНИТНЫЙ РАЗРЫВ — чёрное облако с вспышкой; урон всем ЛЕТАЮЩИМ рядом
	if flak_radius > 0.0:
		# ИЗМЕНЕНО 25.12, 00:35: зенитка теперь строчит — у пули маленький разрыв (3 клуба дыма вместо 8), без звука на каждую
		Effects.muzzle_flash(world, hit_pos, flak_radius * 0.3, Color(1.0, 0.6, 0.2))
		Effects.puff(world, hit_pos, Vector3.UP, Color(0.2, 0.18, 0.17), 3 if tracer else 8, flak_radius * 0.3, 0.8)
		for enemy in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("enemies_leaving"):
			if enemy.get("flying") and hit_pos.distance_to(enemy.global_position + Vector3(0, 0.4, 0)) <= flak_radius:
				enemy.call("take_damage", damage, source)
		queue_free()
		return
	if acid:                                       # кислотная клякса там, куда шлёпнулся плевок
		Effects.acid_splash(world, hit_pos)
	# Звук попадания во врага (по башне звучит её собственный «дзынь» в hero.gd)
	# ИЗМЕНЕНО 24.12, 21:30: снаряд пушки при падении РВЁТСЯ — глухой взрыв с комьями земли (explosion.wav)
	if shell:
		Effects.play_sound("explosion")
	elif is_instance_valid(target) and target.is_in_group("enemies"):
		Effects.play_sound("hit")
	if is_bomb:
		Effects.explosion(world, hit_pos, 0.9)
		Effects.play_sound("tower_hit")
	if is_instance_valid(target) and target.has_method("take_damage"):
		if target.is_in_group("enemies"):
			target.call("take_damage", damage, source)  # враг: передаём, от кого урон
		else:
			target.call("take_damage", damage)          # башня: просто урон
	# ИЗМЕНЕНО: СПЛЭШ — урон всем вокруг места падения + анимация ударной волны
	if splash_radius > 0.0:
		Effects.splash(world, hit_pos, splash_radius)
		if target_point != null and not shell:
			Effects.play_sound("hit")
		# Выстрел пальцем в точку — полный урон всем в радиусе; промах автоматики — как обычный сплэш
		var splash_damage := damage if (target_point != null and not miss) else damage * splash_mult
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy == target or enemy.get("flying"):
				continue   # ИЗМЕНЕНО: взрыв на земле летающих не задевает
			var flat_dist := Vector2(enemy.global_position.x - hit_pos.x, enemy.global_position.z - hit_pos.z).length()
			if flat_dist <= splash_radius:
				enemy.call("take_damage", splash_damage, source)
	# ИЗМЕНЕНО (21:23): «ОСКОЛКИ» — ядро раскалывается: до 4 тёмных кусков летят низко и быстро
	# в 4 ближайших наземных врагов (кроме цели) в радиусе 4 м, каждый — 25% урона ядра.
	if fragments:
		var near: Array = get_tree().get_nodes_in_group("enemies").filter(
			func(e): return e != target and not e.get("flying") and hit_pos.distance_to(e.global_position) <= 4.0)
		near.sort_custom(func(a, b): return hit_pos.distance_to(a.global_position) < hit_pos.distance_to(b.global_position))
		for victim in near.slice(0, 4):
			var piece = Effects.tracer(world, hit_pos + Vector3(0, 0.3, 0), victim, damage * 0.25, Color(0.25, 0.22, 0.2), 16.0, 0.09, 0.25)
			piece.source = source
	# ИЗМЕНЕНО: «Piercing Rounds» — задеваем ближайшего врага позади (60% урона)
	if piercing and is_instance_valid(target):
		var behind = _nearest_other(hit_pos, 2.5, true)
		if behind:
			behind.call("take_damage", damage * 0.6, source)
	if incendiary_bullet and is_instance_valid(target) and target.is_in_group("enemies"):
		target.call("ignite", 2.0, 6.0)   # горит 2 сек по 6 урона в секунду
	# Мортира — отброс и шрапнель
	if knockback and is_instance_valid(target) and target.is_in_group("enemies"):
		target.call("knock_back", 1.2)
	if shrapnel:
		Effects.explosion(world, hit_pos, 0.9)
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy != target and hit_pos.distance_to(enemy.global_position) <= 0.9:
				enemy.call("take_damage", damage * 0.4, source)
	# ИЗМЕНЕНО: «Разрывное ядро» теперь усиливает сплэш (урон 80%, радиус ×1.3 — это считает hero.gd),
	# а здесь только добавляет огненный шар поверх ударной волны
	if explosive:
		Effects.explosion(world, hit_pos, splash_radius * 0.8)
	elif tracer:
		# Пуля/дробина: маленькая искра в месте попадания
		Effects.muzzle_flash(world, hit_pos, 0.12, Color(1.0, 0.7, 0.3))
	# «Зажигательная смесь» — горящая лужа. С «Разрывным» (комбо) лужа шире.
	if incendiary:
		Effects.fire_patch(world, hit_pos, damage * 0.4, maxf(splash_radius, 1.3))  # ИЗМЕНЕНО: лужа = радиус сплэша
	queue_free()


# ИЗМЕНЕНО (новая функция): ближайший к точке враг, кроме текущей цели (или null)
# allow_flying — можно ли выбрать летающего (пулемёт — да, рикошет ядра — нет)
func _nearest_other(pos: Vector3, max_dist: float, allow_flying: bool = false):
	var best = null
	var best_dist := max_dist
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == target or (enemy.get("flying") and not allow_flying):
			continue
		var d := pos.distance_to(enemy.global_position)
		if d < best_dist:
			best_dist = d
			best = enemy
	return best
