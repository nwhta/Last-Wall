# raid.gd — ИЗМЕНЕНО 26.12.2026, 17:20: ВЫЛАЗКА НА ЗАВОД (была пробная версия из 5 комнат).
#
# Жанр: shoot 'em up с видом сверху + выбор навыков (roguelite). Как устроена вылазка (решение Никиты):
#   3 ЭТАПА, в каждом случайно 10–15 комнат; последняя комната этапа — БОСС, на каждом этапе свой.
#   Опыт с убитых → новый уровень → один навык из трёх. Выбора оружия нет: у каждого героя своё (26.12.2026, 15:08).
#   Детали старого мира герой ИЩЕТ сам: в шкафах, ящиках, сейфах; иногда они выпадают из врагов. Боссы дают детали и жетоны.
#   Случайно каждые 5–7 комнат — медпост без врагов. Здоровье — 10 сердец.
# Кто за что отвечает: raid_room.gd — стены и пути, raid_zombie.gd — зомби, raid_hero.gd — герой, raid_skills.gd — навыки
#   и оружие, а этот файл — порядок комнат, кто в них живёт, пули, интерфейс и итоги.
extends Node3D

const Room = preload("res://scripts/raid/raid_room.gd")
const Zombie = preload("res://scripts/raid/raid_zombie.gd")
const Hero = preload("res://scripts/raid/raid_hero.gd")
const Skills = preload("res://scripts/raid/raid_skills.gd")
const SfxScript = preload("res://scripts/td/sfx.gd")
const Effects = preload("res://scripts/td/effects.gd")
const GameMenu = preload("res://scripts/ui/game_menu.gd")
const Cards = preload("res://scripts/ui/heroes_tab.gd")
const UISkin = preload("res://scripts/ui/skin.gd")
const HeartRow = preload("res://scripts/raid/heart_row.gd")
const SearchRing = preload("res://scripts/raid/search_ring.gd")
const RoundButton = preload("res://scripts/ui/round_button.gd")

const STAGES := 3
const ROOMS_MIN := 10
const ROOMS_MAX := 15
const POWER_STEP := 0.03            # каждая следующая комната: зомби на 3 % крепче (к 40-й — примерно вдвое)
# ИЗМЕНЕНО 26.12.2026, 15:08 (Никита: «враги тоже усиливаются»): СЛОЖНОСТЬ растёт и от вылазки к вылазке. Прошёл завод — сложность +1 (Profile.raid_rank):
#   у врагов +15 % здоровья, в комнатах на 8 % больше врагов. Упал — сложность прежняя. Герой тем временем растёт жетонами (+12 % урона).
const RANK_HP := 0.15
const RANK_CROWD := 0.08
const HEAL_ROOM := 5                # сколько сердец даёт медпост
const SEARCH_TIME := 0.6            # секунд рядом со шкафом, чтобы обыскать
const BOSS_TOKENS := [3, 5, 8]      # жетоны героя за каждого босса
# ИЗМЕНЕНО 26.12.2026, 13:20 (Никита: «9 боссов, чтобы менялись рандомно»): по три босса на этап, в вылазку попадает один случайный из тройки.
#   Почему по этапам, а не «любой из девяти»: сила боссов рассчитана на этап, иначе первым мог бы выйти самый трудный.
const BOSSES := [["boss1", "boss4", "boss7"], ["boss2", "boss5", "boss8"], ["boss3", "boss6", "boss9"]]
# ИЗМЕНЕНО 26.12.2026, 20:00 (Никита: «поле больше, фигуры меньше — этого нет»). Раньше просто отодвинули камеру в 1.4 раза:
#   уменьшилось ВСЁ — и фигуры, и комната, поэтому разницы не видно. Теперь сами фигуры на 30 % меньше (FIG), а камера чуть ближе —
#   комната на экране такая же большая, а люди и зомби в ней — заметно меньше.
const FIG := 0.7
const CAM_OFF := Vector3(0, 19.0, 11.0)

var room: Node3D
var hero: Node3D
var zombies: Array = []
var over := false
var kills := 0
var level := 1
var xp := 0.0
var found := {}                     # какие детали нашли в этой вылазке
var room_i := -1                    # номер комнаты в этапе, с нуля
var stage := 0                      # этап: 0, 1, 2
var plan_rooms := 12                # сколько комнат в этом этапе (вместе с боссом)
var rooms_done := 0                 # сколько всего пройдено
var tokens := 0                     # жетоны, заработанные в этой вылазке

var _waves: Array = []
var _bullets: Array = []            # {node, pos, vel, left, dmg, mine, pierce, bounce, boom, hit}
var _busy := true                   # идёт смена комнаты
var _pending_skills := 0
var _shake := 0.0
var _heal_in := 6                   # через сколько комнат медпост
var _is_heal := false               # эта комната — медпост
var _healed := false
var caps := 0                       # крышки, найденные в этой вылазке
var _search_c := Vector2i(-1, -1)   # что сейчас обыскиваем
var _search_t := 0.0
var _drops: Array = []              # {node, id, p, t}: вещи на полу
var _bait := {}                     # приманка: {node, p, left}
var _hearts: Control
var _topbar: Dictionary              # ИЗМЕНЕНО 29.12.2026, 16:40: общая верхняя панель (как на базе и в бою)
var _ring: Control
var _path_t := 0.0
var _pending_spawn := 0             # зомби, которые сейчас «проявляются»
var _boss: Node3D
var _boss_id := "boss1"             # кто сторожит эту комнату
var force_boss := ""                # для проверок: поставить сюда "boss5" — выйдет именно он
static var _last_bosses := ["", "", ""]   # кто был в прошлый раз. static — общая на все вылазки, живёт, пока игра открыта
var _groan_t := 1.5
var _decals: Array = []

@onready var camera: Camera3D = $Camera3D
var _ui: CanvasLayer
var _joy: Control
var _xp_bar: ProgressBar
var _room_label: Label
var _parts_box: HBoxContainer
var _boss_bar: ProgressBar
var _ult: Button
var _say: Label
var _black: ColorRect
var _red: TextureRect
var _choice_shade: Control          # открытое окно выбора (навык или оружие)
var _menu_from := 0                 # с какого места в _ui начинаются настройки и красная кнопка

# ИЗМЕНЕНО 26.12.2026, 22:45 (План 3): то, что нужно новому режиму «Склад» (warehouse.gd — наследник этого файла).
#   В старой вылазке всё выключено: стрельба автоматическая, зомби сразу бегут на героя, шум ничего не делает.
var manual_fire := false            # стрелять только по кнопке
var fire_held := false              # кнопку сейчас держат
var again_scene := "res://scenes/raid.tscn"   # кнопка «Ещё раз» в итогах ведёт сюда
var ai_mode := false                # у зомби есть «мозг»: спят, бродят, слышат, видят
func noise(_p: Vector3, _r: float, _alarm: float) -> void:
	pass
func aim_target(from: Vector3, far: float) -> Node3D:
	return hero._nearest(from, far)
func on_spotted(_z: Node3D) -> void:
	pass
func view_k() -> float:
	return 1.0


func _ready() -> void:
	var sfx = SfxScript.new()
	sfx.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(sfx)
	Effects.sfx = sfx
	hero = Hero.new()
	hero.raid = self
	hero.id = Profile.raid_hero                             # кого выбрали во вкладке «Вылазки»
	add_child(hero)
	_build_ui()
	Settings.apply_graphics(self)
	Music.mood("raid")
	plan_rooms = randi_range(ROOMS_MIN, ROOMS_MAX)
	_heal_in = randi_range(5, 7)
	_next_room(true)
	if Profile.raid_hungry:                       # ИЗМЕНЕНО 27.12.2026: напоминание, почему герой медленнее
		get_tree().create_timer(1.2).timeout.connect(func(): say(tr("RAID_HUNGRY_SAY")))


# ===============================================================
# КОМНАТЫ
# ===============================================================
# Сменить комнату. Экран на миг темнеет, старая комната удаляется, новая строится, герой — у нижней стены.
func _next_room(first: bool = false) -> void:
	_busy = true
	if not first:
		var tw := _black.create_tween()
		tw.tween_property(_black, "color:a", 1.0, 0.22)
		await tw.finished
	room_i += 1
	if room_i >= plan_rooms:                                # этап пройден — следующий, снова случайной длины
		stage += 1
		room_i = 0
		plan_rooms = randi_range(ROOMS_MIN, ROOMS_MAX)
		Music.mood("raid")
	if room:
		room.queue_free()
	for b in _bullets:
		b.node.queue_free()
	_bullets.clear()
	for d in _decals:
		d.queue_free()
	_decals.clear()
	for p in _pools + _mines:
		p.node.queue_free()
	_pools.clear()
	_mines.clear()
	for d in _drops:
		d.node.queue_free()
	_drops.clear()
	_drop_bait()
	_search_c = Vector2i(-1, -1)
	_ring.value = 0.0
	room = Room.new()
	add_child(room)
	var boss := is_boss_room()
	var plan: Array = Room.BOSS
	# МЕДПОСТ (26.12.2026, 15:08): считаем комнаты; дошли до нуля — эта комната лечебная, и загадываем новое число 5–7. На босса не попадает.
	_heal_in -= 1
	_is_heal = _heal_in <= 0 and not boss
	_healed = false
	hero.room_hurt = false
	if _is_heal:
		_heal_in = randi_range(5, 7)
		plan = range(14).map(func(_r): return ".".repeat(Room.COLS))
	elif not boss:
		plan = Room.generate(stage)
		if randf() < 0.5:
			plan = plan.map(func(line: String): return line.reverse())
	room.stage = stage
	room.is_boss = boss
	room.build(plan)
	if _is_heal:
		room.build_station()
	hero.position = Vector3(0, 0, -1.2)
	_snap_camera()
	if boss:
		_boss_id = _pick_boss()
	_waves = [[_boss_id]] if boss else ([] if _is_heal else _make_waves())
	_room_label.text = tr("BOSS") if boss else (tr("ROOM_HEAL") % (stage + 1) if _is_heal else tr("ROOM_N") % [stage + 1, room_i + 1, plan_rooms])
	_boss_bar.visible = boss
	if boss:
		Music.mood("boss")
		say(tr("BOSS_" + _boss_id.trim_prefix("boss")))
		Effects.play_sound("boss_roar")
	elif _is_heal:
		say(tr("RAID_HEAL"))
	elif room_i == 0 and not first:
		say(tr("STAGE_N") % (stage + 1))
	_spawn_wave()
	if not first:
		_black.create_tween().tween_property(_black, "color:a", 0.0, 0.3)
	_busy = false


# КТО СЕГОДНЯ БОСС (ИЗМЕНЕНО 26.12.2026, 13:20, новая функция): случайный из тройки этого этапа, но не тот, что был здесь в прошлой вылазке, —
#   иначе «рандом» часто давал бы одного и того же два раза подряд.
func _pick_boss() -> String:
	var id: String = BOSSES[stage].filter(func(b): return b != _last_bosses[stage]).pick_random()
	if force_boss != "":
		id = force_boss
	_last_bosses[stage] = id
	return id


func is_boss_room() -> bool:
	return room_i == plan_rooms - 1


# КТО В КОМНАТЕ. У комнаты есть БЮДЖЕТ: чем дальше, тем больше. На него «покупаем» зомби по цене cost (raid_zombie.gd → STATS),
#   пока хватает. Поэтому сложность растёт ровно, а состав каждый раз другой. Щитоносцы, токсичные и крикуны приходят со 2-го
#   этапа, джаггернауты — с 3-го. Каждая третья комната — из двух волн.
func _make_waves() -> Array:
	var budget := (6.0 + room_i * 0.5 + stage * 3.2) * (1.0 + RANK_CROWD * Profile.raid_rank)   # зал вдвое больше — и врагов больше
	var pool: Array = Zombie.STATS.keys().filter(func(k): return Zombie.STATS[k].stage <= stage and Zombie.STATS[k].cost > 0.0)
	if stage == 0:                                          # знакомим по одному: новый вид — раз в две комнаты
		pool = pool.slice(0, clampi(2 + room_i / 2, 2, pool.size()))
	var waves: Array = []
	for w in (2 if room_i % 3 == 2 else 1):
		var left := budget * (0.65 if room_i % 3 == 2 else 1.0)
		var pack: Array = []
		var heavy := 0
		while left >= 1.0 and pack.size() < 15:
			var k: String = pool.pick_random()
			var c: float = Zombie.STATS[k].cost
			if c > left or (c >= 4.0 and heavy >= 2) or (k == "nest" and "nest" in pack):
				k = "goblin"                                # на дорогого не хватает (или их уже двое) — берём бегуна
				c = 1.0
			heavy += 1 if c >= 4.0 else 0
			pack.append(k)
			left -= c
		waves.append(pack)
	return waves


func _spawn_wave() -> void:
	if not _waves.is_empty():
		spawn_pack(_waves.pop_front())


# Выпустить группу. Сначала на полу красный круг 0.8 с, потом зомби — чтобы никто не появился прямо под ногами.
func spawn_pack(kinds: Array) -> void:
	var spots: Array = room.free_spots(hero.position, 5.0)
	var here: Node3D = room
	for k in kinds:
		var p: Vector3 = spots.pop_back() if not spots.is_empty() else Vector3(0, 0, -room.rows + 2.0)
		if k.begins_with("boss"):
			p = Vector3(0, 0, -room.rows + 3.5)
		_pending_spawn += 1
		warn_circle(p, 0.7, 0.8)
		get_tree().create_timer(0.8, false).timeout.connect(func():
			_pending_spawn -= 1
			if room == here and not over:
				_spawn(k, p))


func _spawn(kind: String, p: Vector3) -> void:
	var z = Zombie.new()
	z.setup(kind, self, (1.0 + POWER_STEP * rooms_done if not kind.begins_with("boss") else 1.0) * (1.0 + RANK_HP * Profile.raid_rank))
	z.position = p
	if z.is_boss:
		_boss = z
	add_child(z)
	z.died.connect(_on_died)
	zombies.append(z)


func _on_died(z) -> void:
	zombies.erase(z)
	kills += 1
	hero.on_kill()
	_decal_blood(z.position, 1.8, z.variant)
	match z.variant:
		"trebuchet":                                        # раздутый лопнул — 8 брызг кислоты во все стороны
			for k in 8:
				enemy_shot(z.position + Vector3(0, 1, 0), Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0), 4.5, 9.0)
		"toxic":
			slime_pool(z.position, 1.2, 5.0)
		"bomber":                                           # взрывается всегда: убили издалека — заденет своих, это на руку
			_blast.call_deferred(z.position, 2.2, 45.0, 20.0)
	# ИЗМЕНЕНО 26.12.2026, 15:08: ВЫПАЛО ИЗ ВРАГА. Крупный — чаще. Лежит на полу, подойди — заберёшь.
	# ИЗМЕНЕНО 28.12.2026 (Никита: «патроны — только с армейских зомби»): щитовик, стрелок, джаггернаут-сапёр
	#   и миномётчик носили оружие — с них всегда 2–5 патронов (сразу в запас базы).
	if z.variant in ["riot", "gunner", "juggernaut", "mortar"]:
		var am := randi_range(2, 5)
		Profile.resources.stone += am
		Effects.float_text(self, z.position + Vector3(0, 2.6, 0), "+%d %s" % [am, tr("Ammo")], Color(0.95, 0.8, 0.35), 56)
	var fat: float = clampf(Zombie.STATS[z.variant].cost / 4.0, 0.25, 2.0)
	var luck_k: float = 1.0 + hero.val("luck") / 100.0
	if randf() < 0.012 * fat * luck_k and hero.hp < hero.max_hp:
		drop("heart", z.position)
	elif randf() < 0.025 * fat * luck_k:
		drop(Profile.PARTS.pick_random(), z.position)
	elif randf() < 0.1 * fat:
		drop("caps", z.position)
	_gain_xp(Zombie.STATS[z.variant].xp * (1.0 + hero.val("magnet") / 100.0))
	if z == _boss:
		for o in zombies.duplicate():                       # босс пал — остальные падают вместе с ним
			o.take_damage(99999.0)
		_waves.clear()


# Комната пуста? Проверяем каждый кадр: ещё волна есть — выпускаем, нет — открываем дверь
func _check_clear() -> void:
	if _busy or room.opened or _pending_spawn > 0:
		return
	if not _waves.is_empty():
		if zombies.size() <= 2:
			_spawn_wave()
		return
	if not zombies.is_empty():
		return
	rooms_done += 1
	var boss := is_boss_room()
	if hero.has("bandage") and not hero.room_hurt and not _is_heal:
		hero.heal(int(hero.val("bandage")))
	if boss:
		_give_parts()
		hero.heal(3 + int(hero.val("transfusion")))         # босс пал: +3 сердца всем, «Переливание» добавит ещё
		tokens += BOSS_TOKENS[stage]
		Effects.play_sound("chest_open")
		if stage == STAGES - 1:
			finish(true)
			return
	room.open_door()
	if not _is_heal:
		say(tr("DOOR_OPEN"))


# ДЕТАЛИ ЗА БОССА: сразу 3–5. За обычные комнаты деталей больше нет — их ищут в шкафах (_tick_search).
func _give_parts() -> void:
	for i in 3 + stage:
		var id: String = Profile.PARTS.pick_random()
		found[id] = found.get(id, 0) + 1
	Effects.play_sound("ui_coin")
	_refresh_parts()


# ===============================================================
# ОБЫСК И ВЕЩИ НА ПОЛУ (ИЗМЕНЕНО 26.12.2026, 15:08; Никита: «все эти вещи берём с полок, из ящиков, поднимаем, находим в битве»)
# ===============================================================
# Стоишь рядом со шкафом — над ним заполняется кольцо; отошёл — обыск начнётся заново. Во время боя тоже можно, но опасно.
func _tick_search(delta: float) -> void:
	var c: Vector2i = room.loot_near(hero.position)
	if c != _search_c:
		_search_c = c
		_search_t = 0.0
		if c.x >= 0:
			Effects.play_sound("search")                    # ИЗМЕНЕНО 26.12.2026, 19:20: шорох — герой начал рыться
	hero.set_searching(c.x >= 0)                            # ИЗМЕНЕНО 26.12.2026, 21:00: анимация обыска
	if c.x < 0:
		_ring.value = 0.0
		return
	_search_t += delta
	_ring.value = _search_t / SEARCH_TIME
	_ring.position = camera.unproject_position(room.cell_pos(c) + Vector3(0, 2.4, 0)) - _ring.size / 2.0
	if _search_t < SEARCH_TIME:
		return
	var at: Vector3 = room.cell_pos(c)
	var kind: String = room.loot.get(c, {}).get("kind", "")
	var got: String = room.search(c, 1.0 + hero.val("luck") / 100.0)
	hero.set_searching(false)
	_search_c = Vector2i(-1, -1)
	_ring.value = 0.0
	# ИЗМЕНЕНО 26.12.2026, 19:20: дверца открывается своим звуком — сейф, шкафчик/аптечка, ящик стола/инструментов, остальное шуршит
	Effects.play_sound({"$": "safe", "L": "locker", "+": "locker", "D": "drawer", "T": "drawer"}.get(kind, "search"))
	Effects.burst(self, at + Vector3(0, 1.0, 0), Color(0.75, 0.68, 0.5), 6, 0.08)      # облачко пыли
	match got:
		"part": drop(Profile.PARTS.pick_random(), at)
		"": Effects.float_text(self, at + Vector3(0, 2.0, 0), tr("RAID_EMPTY"), Color(0.75, 0.75, 0.8), 46)
		_: drop(got, at)


# ПОЛОЖИТЬ ВЕЩЬ: выпрыгивает из точки p к середине комнаты и лежит, покачиваясь. id — деталь, "caps", "heart" или "token"
func drop(id: String, p: Vector3) -> void:
	var s := Sprite3D.new()
	s.texture = _drop_tex(id)
	s.pixel_size = 0.95 / s.texture.get_width()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	add_child(s)
	# ИЗМЕНЕНО 26.12.2026, 19:00 (задание 8, часть C): мягкое свечение за вещью (t8_drop_glow) — её видно на тёмном полу.
	#   Дочерний спрайт тоже повёрнут к камере, но рисуется раньше (render_priority −1), поэтому остаётся сзади.
	if ResourceLoader.exists("res://assets/ui/drops/_glow.png"):
		var glow := Sprite3D.new()
		glow.texture = load("res://assets/ui/drops/_glow.png")
		glow.pixel_size = 1.7 / glow.texture.get_width() / s.scale.x
		glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glow.shaded = false
		glow.render_priority = -1
		glow.modulate = Color(1, 1, 1, 0.85)
		s.add_child(glow)
	var to: Vector3 = room.push_out(p + Vector3(-signf(p.x) * 1.3 if absf(p.x) > 6.5 else randf_range(-0.6, 0.6), 0, 0.9 if p.z < -room.rows + 1.5 else 0.0), 0.5)
	s.position = p + Vector3(0, 1.0, 0)
	var tw := s.create_tween()                              # дуга: вбок ровно, вверх-вниз по синусу
	tw.tween_method(func(k: float): s.position = p.lerp(to, k) + Vector3(0, 0.55 + sin(k * PI) * 1.1, 0), 0.0, 1.0, 0.4)
	_drops.append({"node": s, "id": id, "p": to, "t": 0.0})


func _drop_tex(id: String) -> Texture2D:
	var own := "res://assets/ui/drops/%s.png" % id          # картинки ChatGPT (задание 8, часть C), когда придут
	if ResourceLoader.exists(own):
		return load(own)
	return UISkin.tex({"caps": "arcade/arc_coin", "heart": "bestiary/stat_hp", "token": "heroes/token_" + hero.id}.get(id, "icons/part_" + id))


# Ближе 2 м — вещь сама летит к герою, коснулась — забрал. Первые полсекунды лежит: надо увидеть, что выпало
func _tick_drops(delta: float) -> void:
	for d in _drops.duplicate():
		d.t += delta
		if d.t < 0.5:
			continue
		var to: Vector3 = hero.position - d.p
		if to.length() < 2.0 and not (d.id == "heart" and hero.hp >= hero.max_hp):   # полное здоровье — сердце пусть подождёт
			d.p += to.normalized() * minf(9.0 * delta, to.length())
			if to.length() < 0.5:
				d.node.queue_free()
				_drops.erase(d)
				_collect(d.id)
				continue
		d.node.position = d.p + Vector3(0, 0.6 + sin(d.t * 4.0) * 0.1, 0)


func _collect(id: String) -> void:
	var over_head := hero.position + Vector3(0, 2.8, 0)
	match id:
		"heart":
			hero.heal(1)
			Effects.play_sound("heal")                      # ИЗМЕНЕНО 26.12.2026, 19:20
		"caps":
			var n := randi_range(4, 9) + stage * 3
			caps += n
			Effects.play_sound("ui_coin")
			Effects.float_text(self, over_head, "+%d" % n, Color(1.0, 0.85, 0.4), 56)
		"token":
			tokens += 1
			Effects.play_sound("ui_coin")
			Effects.float_text(self, over_head, "+1 " + tr("Tokens"), Color(0.6, 0.85, 1.0), 56)
		_:
			found[id] = found.get(id, 0) + 1
			Effects.play_sound("pickup")                    # ИЗМЕНЕНО 26.12.2026, 19:20: деталь — свой звук подбора
			Effects.float_text(self, over_head, "+1 " + tr("PART_" + id), Color(1.0, 0.85, 0.4), 60)
	_refresh_parts()


# МЕДПОСТ: подошёл ближе 2 м — получил сердца, один раз
func _tick_station() -> void:
	if not _is_heal or _healed or room.station == null or hero.position.distance_to(room.station.position) > 2.0:
		return
	_healed = true
	Effects.play_sound("heal")                              # ИЗМЕНЕНО 26.12.2026, 19:20: колокольчик лечения
	hero.heal(HEAL_ROOM)
	say(tr("RAID_HEALED") % HEAL_ROOM)


# ===============================================================
# НАВЫКИ, КОТОРЫЕ ДЕЙСТВУЮТ НА КОМНАТУ (ИЗМЕНЕНО 26.12.2026, 15:08)
# ===============================================================
# КУДА СМОТРЯТ ЗОМБИ: на приманку, если она стоит, иначе на героя
func aim() -> Vector3:
	return _bait.p if not _bait.is_empty() else hero.position


# ПРИМАНКА: манекен в каске на 4 секунды
func put_decoy(p: Vector3) -> void:
	_drop_bait()
	var n := Node3D.new()
	add_child(n)
	n.position = p
	var straw := Room.Maps._mat(Color(0.75, 0.62, 0.35))
	Room.Maps._box(n, Vector3(0.12, 1.2, 0.12), Vector3(0, 0.6, 0), Room.Maps._mat(Color(0.35, 0.25, 0.15)))
	Room.Maps._box(n, Vector3(0.55, 0.7, 0.35), Vector3(0, 1.15, 0), straw)
	Room.Maps._box(n, Vector3(1.2, 0.14, 0.14), Vector3(0, 1.35, 0), straw)
	Room.Maps._box(n, Vector3(0.34, 0.34, 0.34), Vector3(0, 1.7, 0), straw)
	Room.Maps._box(n, Vector3(0.46, 0.16, 0.46), Vector3(0, 1.88, 0), Room.Maps._mat(Color(0.3, 0.36, 0.2)))
	_bait = {"node": n, "p": Vector3(p.x, 0, p.z), "left": 4.0}


func _drop_bait() -> void:
	if not _bait.is_empty():
		_bait.node.queue_free()
		_bait = {}


# ОГОНЁК на полу («Огненный след»): 2 секунды жжёт тех, кто наступил
func fire_spot(p: Vector3, dps: float) -> void:
	Effects.fire_patch(self, p, dps, 0.8, 2.0)


# МОРОЗ: голубое кольцо расходится, всех внутри радиуса r замедляет на share
func frost_wave(p: Vector3, r: float, share: float) -> void:
	Effects.play_sound("tesla")
	var n := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	n.mesh = torus
	var m := Effects._glow_material(Color(0.5, 0.85, 1.0, 0.8))
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.position = p + Vector3(0, 0.25, 0)
	n.scale = Vector3(0.3, 0.3, 0.3)
	var tw := n.create_tween().set_parallel(true)
	tw.tween_property(n, "scale", Vector3(r, 0.3, r), 0.4).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(n.queue_free)
	for z in zombies:
		if z.position.distance_to(p) < r + z.body_r:
			z.chill(share, 2.5)


# ЗЕЛЁНЫЙ ТУМАН Дока: пятно на полу, которое тает за полсекунды
func slime_mist(p: Vector3, r: float) -> void:
	for k in 5:
		Effects.burst(self, p + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.5, r) + Vector3(0, 0.5, 0), Color(0.45, 0.95, 0.2), 3, 0.22)


# БОМБА суперудара Большого Джо: через delay секунд взрыв, герою не вредит
func bomb(p: Vector3, delay: float, dmg: float) -> void:
	var here: Node3D = room
	warn_circle(p, 1.8, delay)
	get_tree().create_timer(delay, false).timeout.connect(func():
		if room == here and not over:
			_blast(p, 1.8, dmg, 0.0))


# ===============================================================
# КАЖДЫЙ КАДР
# ===============================================================
func _physics_process(delta: float) -> void:
	_follow(delta)
	if over:
		return
	_path_t -= delta
	if _path_t <= 0.0:
		_path_t = 0.25
		room.update_paths(aim())
	_move_bullets(delta)
	_tick_pools(delta)
	_tick_search(delta)
	_tick_drops(delta)
	_tick_station()
	if not _bait.is_empty():
		_bait.left -= delta
		if _bait.left <= 0.0:
			_drop_bait()
	_check_clear()
	# ИЗМЕНЕНО 26.12.2026, 12:45: стоны и крики в комнате
	_groan_t -= delta
	if _groan_t <= 0.0:
		_groan_t = randf_range(2.0, 4.5)
		if not zombies.is_empty():
			Effects.play_sound("groan" if randf() < 0.8 else "run_scream")
	if room.opened and not _busy and hero.position.z < -room.rows - 0.3:
		_next_room()
	_hearts.show_hearts(hero.hp, hero.max_hp, hero.blue)
	_ult.fill = hero.charge
	if is_instance_valid(_boss):
		_boss_bar.value = maxf(_boss.hp, 0.0) / _boss.max_hp * 100.0


# Камера плавно едет за героем и не показывает пустоту за стенами
func _camera_goal() -> Vector3:
	var z := clampf(hero.position.z, -room.rows + 7.0, -7.7)
	return Vector3(hero.position.x * 0.32, 0, z) + CAM_OFF


func _snap_camera() -> void:
	camera.position = _camera_goal()
	camera.look_at(camera.position - CAM_OFF, Vector3.UP)


func _follow(delta: float) -> void:
	camera.position = camera.position.lerp(_camera_goal(), minf(delta * 6.0, 1.0))
	_shake = maxf(_shake - delta, 0.0)
	camera.h_offset = randf_range(-1, 1) * _shake * 0.5
	camera.v_offset = randf_range(-1, 1) * _shake * 0.5


# Это имя зовёт enemy.gd, когда падает кто-то тяжёлый
func _shake_camera(strength: float, _time: float) -> void:
	_shake = maxf(_shake, strength)


# Палец (джойстик) или клавиатура: WASD и стрелки — удобно проверять на компьютере
func move_input() -> Vector2:
	var k := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	return k.normalized() if k != Vector2.ZERO else _joy.output


# ===============================================================
# ПУЛИ. Их много, поэтому это не отдельные скрипты, а строки в списке: один цикл двигает все сразу — так быстрее.
# ===============================================================
const Skills_W = Skills.WEAPONS
var _meshes := {}                   # вид пули → её форма (одна на все пули этого вида)

# ФОРМА ПУЛИ для каждого оружия. Огнемёт — мягкий шар пламени, рельсотрон — длинная синяя игла, ракета — толстый снаряд.
func _bullet_mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	if kind in ["acid", "fireball"]:
		m = SphereMesh.new()
		m.radius = 0.22
		m.height = 0.44
		m.radial_segments = 8
		m.rings = 4
	else:
		m = BoxMesh.new()
		m.size = {"rail": Vector3(0.12, 0.12, 2.2), "rocket": Vector3(0.2, 0.2, 0.7), "grenade": Vector3(0.26, 0.26, 0.4), "blade": Vector3(0.22, 0.05, 0.75),
			"smg": Vector3(0.07, 0.07, 0.42), "tracer": Vector3(0.09, 0.09, 0.6), "rock": Vector3(0.42, 0.36, 0.45)}.get(kind, Vector3(0.09, 0.09, 0.65))
	m.material = Effects._glow_material({"rail": Color(0.4, 0.75, 1.0), "acid": Color(0.5, 1.0, 0.15, 0.6), "tracer": Color(1.0, 0.35, 0.25), "rock": Color(0.5, 0.48, 0.45), "fireball": Color(1.0, 0.4, 0.08), "blade": Color(1.0, 0.75, 0.7),
		"rocket": Color(1.0, 0.6, 0.3), "grenade": Color(0.5, 0.9, 0.3)}.get(kind, Color(1.0, 0.85, 0.4)))
	_meshes[kind] = m
	return m


# ПУЛЯ ГЕРОЯ. weapon — чем выстрелил (или "grenade"); скорость, дальность и пробитие берём из таблицы оружия
func hero_shot(from: Vector3, dir: Vector3, dmg: float, weapon: String = "rifle") -> void:
	var w: Dictionary = Skills_W.get(weapon, Skills_W.launcher)
	var look: String = "grenade" if weapon == "grenade" else w.look
	var n := MeshInstance3D.new()
	n.mesh = _bullet_mesh(look)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_bullet(n, from, dir * w.speed, w.life, dmg, true)
	var b: Dictionary = _bullets[-1]
	b.boom = look in ["grenade", "rocket"]
	b.kind = look
	b.pierce = int(w.pierce) + hero.has("pierce")
	b.bounce = hero.has("ricochet") if look != "acid" else 0


# ПЛЕВОК ЗОМБИ (ИЗМЕНЕНО 26.12.2026, 17:20; Никита: «слизь проработать»): комок слизи с тянущимся хвостом; fire = true — сгусток огня (босс «Печь»)
#   ИЗМЕНЕНО 26.12.2026, 13:20: blade = true — летящий тесак (боссы «Мясник» и «Вожак»)
func enemy_shot(from: Vector3, dir: Vector3, speed: float, dmg: float, fire: bool = false, blade: bool = false, look: String = "") -> void:
	var n: Node3D
	if look in ["tracer", "rock"]:                          # ИЗМЕНЕНО 26.12.2026, 19:10 (задание 8, часть D): пуля стрелка и обломок — рисунки ChatGPT
		n = _shot_sprite("bullet" if look == "tracer" else "rock", 0.55 if look == "tracer" else 0.6)
	elif fire or blade or look != "":                         # look: "tracer" — пуля стрелка, "rock" — кусок бетона
		n = MeshInstance3D.new()
		n.mesh = _bullet_mesh(look if look != "" else ("blade" if blade else "fireball"))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		n = Effects.acid_sac(0.62)
	_add_bullet(n, from, dir * speed, 3.0, dmg, false)
	_bullets[-1].kind = look if look != "" else ("blade" if blade else ("fire" if fire else "slime"))


# Снаряд-картинка, всегда повёрнутая к камере. size — длина в метрах.
func _shot_sprite(name: String, size: float) -> Node3D:
	var sp := Sprite3D.new()
	sp.texture = load("res://assets/textures/fx/shot_%s.png" % name)
	sp.pixel_size = size / sp.texture.get_width()
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.position.y = 0.0
	var holder := Node3D.new()                              # _add_bullet крутит узел по направлению — спрайт внутри не мешает
	holder.add_child(sp)
	return holder


func _add_bullet(n: Node3D, from: Vector3, vel: Vector3, life: float, dmg: float, mine: bool) -> void:
	add_child(n)
	n.position = from
	n.rotation.y = atan2(vel.x, vel.z)
	_bullets.append({"node": n, "vel": vel, "left": life, "dmg": dmg, "mine": mine, "boom": false, "kind": "", "pierce": 0,
		"bounce": 0, "hit": [], "trail": 0.0})


func _move_bullets(delta: float) -> void:
	for b in _bullets.duplicate():
		var n: Node3D = b.node
		n.position += b.vel * delta
		b.left -= delta
		if b.kind == "acid":                                # струя кислоты: капля растёт и тает
			n.scale = Vector3.ONE * lerpf(2.4, 0.7, b.left / 0.5)
		elif b.kind in ["blade", "rock"]:                             # тесак крутится в полёте
			n.rotation.y += 16.0 * delta
		elif b.kind == "slime":                             # комок «дышит» и роняет капли
			n.scale = Vector3.ONE * (1.0 + 0.14 * sin(b.left * 22.0))
			b.trail -= delta
			if b.trail <= 0.0:
				b.trail = 0.16
				Effects.burst(self, n.position, Color(0.5, 0.85, 0.15), 1, 0.07)
		var dead: bool = b.left <= 0.0
		var flat := Vector3(n.position.x, 0, n.position.z)
		if room.blocked(flat):
			dead = true
			var barrel: String = room.pop_barrel(flat)
			if barrel != "":
				_barrel_gone(flat, barrel)
			elif b.boom:
				_blast(flat - b.vel.normalized() * 0.4, 2.0, b.dmg * 3.0, 0.0)
			elif b.kind == "slime":
				_slime_hit(flat - b.vel.normalized() * 0.4)
			elif b.kind != "acid":
				Effects.muzzle_flash(self, n.position - b.vel * delta, 0.07, Color(1.0, 0.7, 0.3))
		elif b.mine:
			for z in zombies:
				if b.hit.has(z) or flat.distance_to(z.position) > z.body_r + 0.18:
					continue
				b.hit.append(z)
				if b.boom:
					_blast(flat, 2.0, b.dmg * 3.0, 0.0)
					dead = true
				else:
					var at: Vector3 = z.position
					_hit_zombie(z, b)
					if b.pierce > 0:
						b.pierce -= 1
					elif not (b.bounce > 0 and _bounce(b, at)):
						dead = true
				break
		elif flat.distance_to(hero.position) < 0.5:
			hero.hurt(b.dmg)
			dead = true
			if b.kind == "slime":
				_slime_hit(flat)
		if dead:
			n.queue_free()
			_bullets.erase(b)


# ПУЛЯ ПОПАЛА: урон и все навыки, которые «вешают» что-то на зомби. chain — это уже разряд от «Молнии», второй раз не бьёт.
func _hit_zombie(z: Node3D, b: Dictionary, chain: bool = false) -> void:
	var dmg: float = b.dmg
	if hero.has("execute") and z.hp < z.max_hp * 0.3:       # «Палач»: добивает тех, у кого меньше 30 % здоровья
		dmg *= 1.0 + hero.val("execute") / 100.0
	z.take_damage(dmg, "hero")
	if chain:
		return
	var at: Vector3 = z.position
	# «Молния» и «Разрывные» срабатывают с шансом 20 % за попадание. У частого оружия шанс меньше — иначе миниган бил бы ими втрое чаще
	var luck_k: float = clampf(Skills_W.get(b.kind, Skills_W.rifle).every / 0.22, 0.35, 2.5)
	if hero.has("shock") and randf() < 0.2 * luck_k:
		var near: Array = zombies.filter(func(o): return o != z and o.position.distance_to(at) < 4.0)
		near.sort_custom(func(a, c): return a.position.distance_to(at) < c.position.distance_to(at))
		for o in near.slice(0, 2):
			Effects.lightning(self, at + Vector3(0, 1.2, 0), o.position + Vector3(0, 1.2, 0))
			_hit_zombie(o, {"dmg": b.dmg * hero.val("shock") / 100.0, "kind": b.kind}, true)
	if hero.has("burst") and randf() < hero.val("burst") / 100.0 * luck_k:
		_blast.call_deferred(at, 1.3, b.dmg, 0.0)
	if not is_instance_valid(z) or z._dead:
		return
	if hero.has("fire"):
		z.ignite(2.5, hero.val("fire"))
	if b.kind == "acid":                                    # кислота Дока: ещё и вязкая
		z.chill(0.22, 0.8)
	if hero.has("poison"):
		z.venom(hero.val("poison"), 5.0)
	if hero.has("ice"):
		z.chill(hero.val("ice") / 100.0, 2.0)
	if hero.has("push"):
		z.shove((b.vel as Vector3).normalized(), 0.22 * hero.has("push") * luck_k)


# Плевок разбился: брызги и маленькая лужа на пару секунд
func _slime_hit(p: Vector3) -> void:
	Effects.play_sound("acid")
	Effects.burst(self, p + Vector3(0, 0.6, 0), Color(0.5, 0.9, 0.15), 6, 0.1)
	if _pools.size() < 14:
		slime_pool(p, 0.55, 2.0)


# ===============================================================
# ЛУЖИ СЛИЗИ И МИНЫ (ИЗМЕНЕНО 26.12.2026, 17:20). Стоишь в луже — раз в полсекунды теряешь здоровье. Зомби лужи не вредят.
# ===============================================================
var _pools: Array = []              # {node, p, r, left}
var _mines: Array = []              # {node, p, dmg}
var _pool_tick := 0.0

func slime_pool(p: Vector3, r: float, time: float) -> void:
	var s := Sprite3D.new()
	s.texture = load("res://assets/textures/decals/%s.png" % ["s7_pool_1", "s7_pool_2"].pick_random())   # ИЗМЕНЕНО 26.12.2026, 19:10: лужи слизи ChatGPT
	s.pixel_size = r * 2.2 / s.texture.get_width()
	s.axis = Vector3.AXIS_Y
	s.shaded = false
	s.modulate = Color(1, 1, 1, 0.92)
	add_child(s)
	s.position = Vector3(clampf(p.x, -7.9, 7.9), 0.03 + _pools.size() * 0.0007, p.z)
	s.rotation.y = randf() * TAU
	s.scale = Vector3.ONE * 0.2
	s.create_tween().tween_property(s, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT)
	_pools.append({"node": s, "p": s.position, "r": r, "left": time})


func drop_mine(p: Vector3, dmg: float) -> void:
	var n := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.2
	disc.bottom_radius = 0.26
	disc.height = 0.1
	disc.radial_segments = 12
	n.mesh = disc
	n.material_override = Effects._glow_material(Color(1.0, 0.25, 0.1))
	add_child(n)
	n.position = p + Vector3(0, 0.06, 0)
	_mines.append({"node": n, "p": Vector3(p.x, 0, p.z), "dmg": dmg})
	if _mines.size() > 6:
		_mines.pop_front().node.queue_free()


func _tick_pools(delta: float) -> void:
	_pool_tick -= delta
	var burn := _pool_tick <= 0.0
	if burn:
		_pool_tick = 0.5
	for pool in _pools.duplicate():
		pool.left -= delta
		pool.node.modulate.a = clampf(pool.left, 0.0, 0.9)   # последнюю секунду тает
		if pool.left <= 0.0:
			pool.node.queue_free()
			_pools.erase(pool)
		elif burn and hero.position.distance_to(Vector3(pool.p.x, 0, pool.p.z)) < pool.r:
			hero.hurt(1.0, true)
			burn = false                                    # две лужи внахлёст не жгут вдвое
	for m in _mines.duplicate():
		for z in zombies:
			if z.position.distance_to(m.p) < 0.9 + z.body_r and z.position.y < 0.5:
				_mines.erase(m)
				m.node.queue_free()
				_blast(m.p, 1.9, m.dmg, 0.0)
				break


# Бочка разбита: "b" — взрыв, "a" — большая лужа слизи и урон тем, кто рядом
func _barrel_gone(p: Vector3, what: String) -> void:
	if what == "b":
		_blast(p, 2.6, 60.0 + 8.0 * rooms_done, 14.0)
		return
	Effects.play_sound("acid")
	Effects.burst(self, p + Vector3(0, 0.8, 0), Color(0.5, 0.95, 0.15), 22, 0.14)
	slime_pool(p, 1.7, 7.0)
	for z in zombies.duplicate():
		if z.position.distance_to(p) < 2.0 + z.body_r:
			z.take_damage(30.0 + 4.0 * rooms_done, "acid")


# РИКОШЕТ: пуля поворачивает к ближайшему зомби, в которого ещё не попадала
func _bounce(b: Dictionary, at: Vector3) -> bool:
	var best: Node3D = null
	var best_d := 5.0
	for z in zombies:
		var d: float = z.position.distance_to(at)
		if not b.hit.has(z) and d < best_d:
			best = z
			best_d = d
	if best == null:
		return false
	b.bounce -= 1
	b.left = 0.4
	b.dmg *= 0.7
	var dir := Vector3(best.position.x - at.x, 0, best.position.z - at.z).normalized()
	b.vel = dir * 21.0
	b.node.rotation.y = atan2(dir.x, dir.z)
	return true


# ВЗРЫВ. to_hero — сколько снимет с героя, если он рядом (0 — свой взрыв, безопасен); соседние бочки рвутся следом через 0.12 с
func _blast(p: Vector3, r: float, dmg: float, to_hero: float) -> void:
	Effects.play_sound("explosion" if to_hero == 0.0 else "barrel")
	Effects.splash(self, p + Vector3(0, 0.3, 0), r)
	_shake_camera(0.3 if r > 1.5 else 0.12, 0.3)
	for z in zombies.duplicate() if dmg > 0.0 else []:      # ИЗМЕНЕНО: взрывы боссов (dmg = 0) ранят только героя
		if is_instance_valid(z) and z.position.distance_to(p) < r + z.body_r:
			z.take_damage(dmg, "blast")
	if to_hero > 0.0 and hero.position.distance_to(p) < r * 0.85:
		hero.hurt(to_hero)
	var here: Node3D = room
	for q in room.barrels_near(p, r):
		get_tree().create_timer(0.12, false).timeout.connect(func():
			if room == here:
				var what: String = room.pop_barrel(q)
				if what != "":
					_barrel_gone(q, what))


# ===============================================================
# ПРЕДУПРЕЖДЕНИЯ НА ПОЛУ: красный круг или полоса — «сейчас здесь будет больно»
# ===============================================================
func warn_circle(p: Vector3, r: float, time: float) -> void:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = 0.02
	m.radial_segments = 24
	_warn(m, p + Vector3(0, 0.05, 0), 0.0, time)


# ИЗМЕНЕНО 26.12.2026, 13:20: длину полосы можно задать (length)
func warn_line(p: Vector3, dir: Vector3, time: float, half_w: float, length: float = 8.0) -> void:
	var m := BoxMesh.new()
	m.size = Vector3(half_w * 2.0, 0.02, length)
	_warn(m, p + dir * length / 2.0 + Vector3(0, 0.05, 0), atan2(dir.x, dir.z), time)


# УДАРЫ БОССОВ ПО МЕСТУ (ИЗМЕНЕНО 26.12.2026, 13:20, новые функции). Общая логика: показали красным → подождали delay секунд → ударили.
#   За это время игрок успевает уйти. Если босса уже убили или комната другая — удара не будет.
func _boss_alive(here: Node3D) -> bool:
	return room == here and not over and is_instance_valid(_boss) and not _boss._dead


# КРУГ: взрыв радиусом r (сапёр, матка) или, при zap = true, удар молнии с потолка (электрик)
#   who — кто бьёт (артиллерист); null — босс
func strike_circle(p: Vector3, r: float, delay: float, dmg: float, zap: bool = false, who: Node3D = null) -> void:
	var here: Node3D = room
	var boss_hit := who == null
	warn_circle(p, r, delay)
	get_tree().create_timer(delay, false).timeout.connect(func():
		if (not _boss_alive(here)) if boss_hit else (room != here or over):   # снаряд артиллериста долетит, даже если его самого уже убили
			return
		if zap:
			Effects.lightning(self, p + Vector3(0, 6, 0), p + Vector3(0, 0.1, 0))
			Effects.play_sound("tesla")
			if hero.position.distance_to(p) < r:
				hero.hurt(dmg)
		else:
			_blast(p, r, 0.0, dmg))


# ПОЛОСА: от точки p в сторону dir на length метров. zap — молния вдоль полосы (электрик), иначе удар плитой (пресс).
#   Попал ли герой: раскладываем вектор «от p до героя» на «вдоль полосы» и «вбок» (dot — это проекция).
func strike_line(p: Vector3, dir: Vector3, length: float, half_w: float, delay: float, dmg: float, zap: bool) -> void:
	var here: Node3D = room
	warn_line(p, dir, delay, half_w, length)
	get_tree().create_timer(delay, false).timeout.connect(func():
		if not _boss_alive(here):
			return
		if zap:
			Effects.lightning(self, p + Vector3(0, 0.9, 0), p + dir * length + Vector3(0, 0.9, 0))
			Effects.play_sound("tesla")
		else:
			_shake_camera(0.35, 0.3)
			Effects.play_sound("big_hit")
			for k in 5:
				Effects.burst(self, p + dir * length * (k + 0.5) / 5.0 + Vector3(0, 0.2, 0), Color(0.6, 0.55, 0.5), 5, 0.14)
		var to: Vector3 = hero.position - p
		to.y = 0.0
		var along := to.dot(dir)
		if along > -0.3 and along < length and (to - dir * along).length() < half_w + 0.2:
			hero.hurt(dmg))


# КЛАДКА (матка): лужа с яйцом, через delay секунд вылупляется зомби
#   who — гнездо; null — босс. Гнездо разбили раньше — никто не вылупится
func hatch(kind: String, p: Vector3, delay: float, who: Node3D = null) -> void:
	var here: Node3D = room
	var who_id: int = who.get_instance_id() if who else 0    # помним номер, а не сам узел: гнездо могут удалить раньше
	slime_pool(p, 0.8, delay + 1.0)
	warn_circle(p, 0.6, delay)
	_pending_spawn += 1
	get_tree().create_timer(delay, false).timeout.connect(func():
		_pending_spawn -= 1
		if _boss_alive(here) if who_id == 0 else (room == here and not over and is_instance_id_valid(who_id)):
			_spawn(kind, p))


# СНАРЯД НАВЕСОМ: только картинка — шар летит по дуге, а бьёт strike_circle()
func lob(from: Vector3, to: Vector3, time: float) -> void:
	var n := MeshInstance3D.new()
	n.mesh = _bullet_mesh("fireball")
	n.scale = Vector3.ONE * 1.4
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.position = from
	var tw := n.create_tween()
	tw.tween_method(func(k: float): n.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 6.0, 0), 0.0, 1.0, time)
	tw.tween_callback(n.queue_free)
	# ИЗМЕНЕНО 26.12.2026, 19:20: свист мины на спуске (звук 1.3 с, поэтому начинаем на середине полёта)
	get_tree().create_timer(maxf(time - 1.25, 0.0)).timeout.connect(func(): Effects.play_sound("mortar_land"))


func _warn(mesh: Mesh, p: Vector3, rot: float, time: float) -> void:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	var mat := Effects._glow_material(Color(1.0, 0.1, 0.05, 0.15))
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.position = p
	n.rotation.y = rot
	var tw := n.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.6, time)
	tw.tween_callback(n.queue_free)


# КРОВЬ (ИЗМЕНЕНО 26.12.2026, 17:20; Никита: «кровь разную»). Пули оставляют брызги, смерть — лужу. У бронированных и боссов она почти
#   чёрная, у токсичных и раздутых — зелёная. Картинка каждый раз случайная.
func _decal_blood(p: Vector3, size: float, who: String = "") -> void:
	if who in ["toxic", "trebuchet", "boss2", "boss9"]:
		_decal(["s7_splat_1", "s7_splat_2"].pick_random(), p, size)   # ИЗМЕНЕНО 26.12.2026, 19:10: зелёные брызги ChatGPT
		return
	# ИЗМЕНЕНО 26.12.2026, 19:10 (задание 7, часть F): новые пятна ChatGPT — 4 брызги, 2 лужи, след волочения, взрыв крови;
	#   у бронированных и боссов — своя чёрная кровь (b7_black), а не перекрашенная красная.
	if who in ["riot", "juggernaut", "boss1", "boss3", "boss6"]:
		_decal(["b7_black_1", "b7_black_2"].pick_random(), p, size * randf_range(0.85, 1.25))
		return
	var tex: String = ["b7_splat_1", "b7_splat_2", "b7_splat_3", "b7_splat_4"].pick_random() if size < 1.5 else ["b7_pool_1", "b7_pool_2", "b7_trail", "b7_burst"].pick_random()
	_decal(tex, p, size * randf_range(0.85, 1.25), Color(1, randf_range(0.85, 1.0), 0.95))


func _decal(tex: String, p: Vector3, size: float, tint: Color = Color.WHITE) -> void:
	var s := Sprite3D.new()
	s.texture = load("res://assets/textures/decals/%s.png" % tex)
	s.pixel_size = size / s.texture.get_width()
	s.modulate = tint
	s.axis = Vector3.AXIS_Y                                 # лежит на полу
	s.rotation.y = randf() * TAU
	add_child(s)
	s.position = Vector3(p.x, 0.02 + _decals.size() * 0.0006, p.z)   # каждое следующее чуть выше — не мерцают друг в друге
	_decals.append(s)
	if _decals.size() > 40:
		_decals.pop_front().queue_free()


# ===============================================================
# ОПЫТ И НАВЫКИ
# ===============================================================
func _xp_need() -> float:
	return 5.0 + 3.0 * level


func _gain_xp(n: float) -> void:
	xp += n
	while xp >= _xp_need():
		xp -= _xp_need()
		level += 1
		_pending_skills += 1
	_xp_bar.value = xp / _xp_need() * 100.0
	if _pending_skills > 0 and not get_tree().paused and not over:
		_offer_skills()


# ВЫБОР НАВЫКА: игра на паузе, три карточки
func _offer_skills() -> void:
	var ids: Array = Skills.offer(hero.skills)
	if ids.is_empty():
		_pending_skills = 0
		return
	Effects.play_sound("new_level")
	var cards: Array = []
	for id in ids:
		var s: Dictionary = Skills.LIST[id]
		cards.append({"icon": Skills.icon(id), "name": tr("SK_" + id.to_upper()), "text": skill_text(id),
			"foot": "%d / %d" % [hero.has(id) + 1, s.max], "do": _take_skill.bind(id)})
	_choice(tr("SKILL_PICK") % level, cards)


# Описание с НАСТОЯЩИМ числом: {v} в тексте заменяется числом из raid_skills.gd — тем же, по которому считает игра
static func skill_text(id: String) -> String:
	return TranslationServer.translate("SK_%s_T" % id.to_upper()).replace("{v}", str(Skills.LIST[id].v))


# ОКНО ВЫБОРА из трёх карточек — одно и то же для навыков и оружия. cards: [{icon, name, text, foot, do}]
func _choice(title: String, cards: Array) -> void:
	get_tree().paused = true
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.process_mode = Node.PROCESS_MODE_ALWAYS           # окно живёт, пока всё остальное на паузе
	_choice_shade = shade
	_ui.add_child(shade)
	_ui.move_child(shade, _menu_from)                       # под красной кнопкой и настройками: они всегда сверху
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 24)
	center.add_child(col)
	col.add_child(Cards._center(title, 36, Cards.GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	for c in cards:
		var b := Cards.card_button(Vector2(218, 320), false)
		b.add_child(Cards._picture(c.icon, Vector2(59, 22), Vector2(100, 100)))
		b.add_child(Cards._line(c.name, 18, Cards.GOLD, 136))
		var t := Cards._text_in(c.text, 18, Color(0.92, 0.92, 0.88))
		t.offset_top = 164
		t.offset_bottom = -44
		t.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_child(t)
		b.add_child(Cards._line(c.foot, 17, Color(0.6, 0.8, 1.0), 276))
		b.pressed.connect(func():
			if shade.is_queued_for_deletion():
				return                                      # второе нажатие за тот же миг
			shade.queue_free()
			c.do.call())
		row.add_child(b)


func _take_skill(id: String) -> void:
	hero.skills[id] = hero.has(id) + 1
	match id:
		"maxhp": hero.blue += int(Skills.LIST.maxhp.v)
		"medkit": hero.heal(int(Skills.LIST.medkit.v))
	_pending_skills -= 1
	get_tree().paused = false
	if _pending_skills > 0:
		_offer_skills()


# ===============================================================
# ИТОГ
# ===============================================================
# КОНЕЦ ВЫЛАЗКИ. won — победил ли герой.
#   ИЗМЕНЕНО 26.12.2026, 13:00 (решение Никиты): герой УПАЛ → вся добыча этой вылазки пропадает: и детали, и жетоны. Склад не трогаем: то, что
#   принёс раньше, остаётся. Зачем: появляется риск — чем дальше зашёл, тем больше можно потерять.
func finish(won: bool) -> void:
	if over:
		return
	over = true
	_joy.visible = false
	Music.mood("")
	if won:
		_bank()
	Effects.play_sound("victory" if won else "defeat")
	if won:                                                 # ИЗМЕНЕНО 26.12.2026, 19:20: тихие аплодисменты под мелодию победы (задание 5)
		Effects.play_sound("applause")
	await get_tree().create_timer(1.4).timeout
	var w := GameMenu.window(_ui)
	w.shade.gui_input.disconnect(w.shade.gui_input.get_connections()[0].callable)   # это окно мимо кнопок не закрыть
	var box: VBoxContainer = w.box
	box.add_child(Cards._center(tr("RAID_WON") if won else tr("RAID_LOST"), 38, Color(0.5, 1.0, 0.5) if won else Color(1.0, 0.45, 0.35)))
	box.add_child(Cards._center(tr("RAID_STATS") % [rooms_done, kills], 24, Color(0.92, 0.9, 0.85)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	for id in found:
		row.add_child(_loot("icons/part_" + id, found[id], tr("PART_" + id)))
	if tokens > 0:
		row.add_child(_loot("heroes/token_" + hero.id, tokens, tr("Tokens")))
	if caps > 0:
		row.add_child(_loot("arcade/arc_coin", caps, tr("RAID_CAPS")))
	if not found.is_empty():
		# ИЗМЕНЕНО 26.12.2026, 13:00: проиграл — та же добыча серая, с красной подписью «пропало»: видно, что именно потерял
		if won:
			box.add_child(Cards._center(tr("PARTS_ABOUT"), 19, Color(0.8, 0.88, 0.95)))
	if not won and (tokens > 0 or caps > 0 or not found.is_empty()):
		row.modulate = Color(0.45, 0.45, 0.5)
		box.add_child(Cards._center(tr("RAID_LOOT_LOST"), 22, Color(1.0, 0.45, 0.35)))
	for b in [[tr("RAID_AGAIN"), "green", again_scene], [tr("To the castle"), "main", "res://scenes/hub.tscn"]]:
		var btn := Button.new()
		btn.text = b[0]
		GameMenu._big(btn)
		UISkin.button(btn, b[1])
		btn.pressed.connect(func(): Curtain.go(b[2]))
		box.add_child(btn)


# ПОЛОЖИТЬ ДОБЫЧУ НА СКЛАД: детали и жетоны. ИЗМЕНЕНО 26.12.2026, 13:00: зовём при победе.
#   ИЗМЕНЕНО 26.12.2026, 13:20: упал ИЛИ вышел через меню — не зовём. Иначе перед самой смертью можно было выйти и ничего не потерять.
func _bank() -> void:
	for id in found:
		Profile.parts[id] = Profile.parts.get(id, 0) + found[id]
	if tokens > 0:
		Profile.add_tokens(hero.id, tokens)                 # ИЗМЕНЕНО 26.12.2026, 15:08: жетоны — тому, кем играл (раньше всё шло Саржу)
	Profile.resources.stone += caps        # ИЗМЕНЕНО 27.12.2026: найденное «крышками» в вылазке идёт в ПАТРОНЫ (крышек больше нет)
	Profile.raid_rank = mini(Profile.raid_rank + 1, 20)     # прошёл — в следующий раз враги сильнее
	Profile._save()


func _loot(tex: String, n: int, text: String = "") -> Control:
	var cell := VBoxContainer.new()
	cell.add_child(Cards._sized(tex, Vector2(76, 76)))
	cell.add_child(Cards._center("+%d" % n, 24, Color(0.6, 0.95, 0.6)))
	if text != "":                                          # ИЗМЕНЕНО: каждая деталь подписана
		cell.add_child(Cards._center(text, 14, Color(0.92, 0.88, 0.75)))
	return cell


# ===============================================================
# ИНТЕРФЕЙС
# ===============================================================
func _build_ui() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)
	_joy = FloatingJoystick.new()                           # касайся где угодно — там и появится джойстик
	_joy.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy.max_distance = 90.0
	_joy.process_mode = Node.PROCESS_MODE_ALWAYS            # и на паузе следит за пальцем — иначе «потерял» бы отпускание
	_ui.add_child(_joy)
	_red = TextureRect.new()                                # красные края, когда ранили
	_red.texture = UISkin.tex("arcade/arc_danger_edge")
	_red.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_red.modulate.a = 0.0
	_ui.add_child(_red)
	# ИЗМЕНЕНО 29.12.2026, 16:40 (Никита: «в вылазках — один общий худ, это же то же самое»):
	#   сверху та же панель, что на базе и в бою: портрет + полоска уровня, манометр угрозы, ресурсы, красная кнопка,
	#   те же царапины и дырки. Своё у вылазки — только то, чего нет на других экранах:
	#     • сердца — в верхнем ряду панели (в бою там пусто);
	#     • опыт вылазки, номер комнаты и найденные детали — сразу ПОД панелью.
	var options := GameMenu.build_options(_ui, true, func():
		if not over:
			over = true                                     # ИЗМЕНЕНО 26.12.2026, 13:20: добычу не сохраняем — см. _bank()
		Curtain.go("res://scenes/hub.tscn"))
	_topbar = GameMenu.top_bar(func(): options.visible = true)
	_ui.add_child(_topbar.root)
	GameMenu.refresh_res(_topbar)
	GameMenu.hud_wear(_topbar)
	var gauge = preload("res://scripts/ui/threat_gauge.gd").new()   # манометр — как в бою: только показывает
	_topbar.slot1.add_child(gauge)
	gauge.value = Profile.threat
	_hearts = HeartRow.new()                                # ИЗМЕНЕНО: вместо полоски «100 / 100» — сердца
	_hearts.fit_width = 300.0
	_hearts.custom_minimum_size = Vector2(300, 30)
	_topbar.slot2.add_child(_hearts)
	_ring = SearchRing.new()
	_ui.add_child(_ring)
	var under := GameMenu.TOP_BAR_H + 6.0                   # первая строка под панелью
	_xp_bar = _bar(Vector2(20, under + 4), Vector2(270, 12), Color(0.3, 0.7, 1.0))
	_room_label = GameMenu._label("", 20, Cards.GOLD)
	_room_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_room_label.offset_left = -420
	_room_label.offset_right = -20
	_room_label.offset_top = under - 4
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ui.add_child(_room_label)
	_parts_box = HBoxContainer.new()
	_parts_box.position = Vector2(20, under + 24)
	_ui.add_child(_parts_box)
	_boss_bar = _bar(Vector2(60, under + 72), Vector2(600, 26), Color(0.7, 0.15, 0.75))
	_boss_bar.visible = false
	_ult = RoundButton.new(120.0)
	_ult.icon_tex = load("res://assets/ui/heroes/ult_%s.png" % hero.id)
	_ult.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ult.position = Vector2(-146, -170)
	_ult.pressed.connect(func(): hero.use_ult())
	_ui.add_child(_ult)
	_say = GameMenu._label("", 34, Color(1.0, 0.95, 0.8))
	_say.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_say.offset_bottom = -300
	_say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_say.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ui.add_child(_say)
	# настройки: то же окно и та же красная кнопка, что в бою (кнопка теперь внутри общей панели). Открыто — игра на паузе
	_ui.move_child(_topbar.root, -1)                        # панель и окно настроек — поверх игровых надписей
	_ui.move_child(options, -1)
	_menu_from = _topbar.root.get_index()                   # выбор карточки встаёт ПОД ними (см. _menu_from)
	# предупреждение прямо над красной кнопкой выхода: чтобы никто не потерял добычу случайно
	var menu_box: Node = options.get_child(0).get_child(0)
	var warn := Cards._center(tr("RAID_LEAVE_WARN"), 20, Color(1.0, 0.55, 0.45))
	menu_box.add_child(warn)
	menu_box.move_child(warn, menu_box.get_child_count() - 2)
	options.z_index = 100
	options.visibility_changed.connect(func():
		if is_inside_tree() and not Curtain.busy:           # выбор карточки ещё открыт — пауза остаётся
			get_tree().paused = options.visible or (is_instance_valid(_choice_shade) and not _choice_shade.is_queued_for_deletion()))
	_black = ColorRect.new()                                # затемнение между комнатами
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_black)


func _bar(pos: Vector2, px: Vector2, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.position = pos
	b.custom_minimum_size = px
	b.size = px
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in [["background", Color(0.04, 0.04, 0.06, 0.85)], ["fill", color]]:
		var s := StyleBoxFlat.new()
		s.bg_color = part[1]
		s.set_corner_radius_all(8)
		b.add_theme_stylebox_override(part[0], s)
	_ui.add_child(b)
	return b


func _refresh_parts() -> void:
	for c in _parts_box.get_children():
		c.queue_free()
	if caps > 0:
		_parts_box.add_child(Cards._sized("arcade/arc_coin", Vector2(36, 36)))
		_parts_box.add_child(GameMenu._label("%d " % caps, 20, Color.WHITE))
	for id in found:
		_parts_box.add_child(Cards._sized("icons/part_" + id, Vector2(40, 40)))
		_parts_box.add_child(GameMenu._label("%d " % found[id], 20, Color.WHITE))


# Короткая надпись в центре
func say(text: String) -> void:
	_say.text = text
	_say.modulate.a = 1.0
	var tw := _say.create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(_say, "modulate:a", 0.0, 0.5)


# soft — только жжёт пол, сердце ещё цело: края краснеют слабее и камера не трясётся
func on_hero_hurt(soft: bool = false) -> void:
	if not soft:
		_shake_camera(0.18, 0.2)
	_red.modulate.a = 0.35 if soft else 0.9
	_red.create_tween().tween_property(_red, "modulate:a", 0.0, 0.4)
