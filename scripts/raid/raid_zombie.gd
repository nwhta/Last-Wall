# raid_zombie.gd — ИЗМЕНЕНО 26.12.2026, 01:50 (новый файл): ЗОМБИ В ВЫЛАЗКЕ.
#
# extends enemy.gd — это НАСЛЕДОВАНИЕ: берём готового зомби со стены (модели, анимации, цифры урона, смерть)
#   и меняем только то, что здесь другое: он идёт не к стене, а за героем. Функция с тем же именем, что в enemy.gd,
#   заменяет старую. Поэтому починим анимацию там — починится и здесь.
extends "res://scripts/td/enemy.gd"

# ИЗМЕНЕНО 26.12.2026, 15:08 (Никита: «ещё минимум 5 зомбаков, и они туповаты»): 6 новых видов, 3 босса, поведение умнее.
# body — чьи модель и анимации берём из enemy.gd; hp, speed (м/с), dmg — урон герою, r — радиус тела, xp — опыт,
#   cost — «цена»: у комнаты есть бюджет, на него raid.gd набирает толпу; stage — с какого этапа встречается.
const STATS := {
	"goblin":    {"body": "goblin", "hp": 24.0, "speed": 3.3, "dmg": 7.0, "r": 0.38, "xp": 1.0, "cost": 1.0, "stage": 0},      # бегун: заходит сбоку
	"orc":       {"body": "orc", "hp": 55.0, "speed": 1.7, "dmg": 12.0, "r": 0.45, "xp": 1.5, "cost": 1.4, "stage": 0},         # заражённый
	"catapult":  {"body": "catapult", "hp": 42.0, "speed": 1.8, "dmg": 9.0, "r": 0.42, "xp": 2.0, "cost": 2.0, "stage": 0},     # плевун: плюёт С УПРЕЖДЕНИЕМ
	"leaper":    {"body": "goblin", "hp": 34.0, "speed": 2.6, "dmg": 11.0, "r": 0.4, "xp": 2.0, "cost": 2.0, "stage": 0},       # ПРЫГУН: приседает и прыгает на тебя
	"bomber":    {"body": "goblin", "hp": 30.0, "speed": 3.0, "dmg": 20.0, "r": 0.42, "xp": 2.0, "cost": 2.2, "stage": 0},      # ПОДРЫВНИК: добежал — взорвался
	"cyclops":   {"body": "cyclops", "hp": 190.0, "speed": 1.3, "dmg": 20.0, "r": 0.7, "xp": 5.0, "cost": 4.5, "stage": 0},     # громила: разбег
	"trebuchet": {"body": "trebuchet", "hp": 85.0, "speed": 1.2, "dmg": 12.0, "r": 0.65, "xp": 3.0, "cost": 2.8, "stage": 0},   # раздутый: лопается брызгами
	"toxic":     {"body": "orc", "hp": 70.0, "speed": 1.9, "dmg": 8.0, "r": 0.45, "xp": 2.5, "cost": 2.4, "stage": 1},          # ТОКСИЧНЫЙ: оставляет лужи слизи
	"riot":      {"body": "orc", "hp": 95.0, "speed": 1.5, "dmg": 13.0, "r": 0.5, "xp": 3.5, "cost": 3.2, "stage": 1},          # ЩИТОНОСЕЦ: в лоб почти не пробить
	"screamer":  {"body": "orc", "hp": 60.0, "speed": 1.8, "dmg": 6.0, "r": 0.42, "xp": 3.0, "cost": 3.0, "stage": 1},          # КРИКУН: крик ускоряет всех
	"juggernaut": {"body": "golem", "hp": 420.0, "speed": 1.2, "dmg": 24.0, "r": 0.8, "xp": 9.0, "cost": 8.0, "stage": 2},      # ДЖАГГЕРНАУТ: броня, удар по полу
	# ИЗМЕНЕНО 26.12.2026, 15:08 (Никита: «кто-то бьёт физически, кто-то стреляет слизью, кто-то из оружия, кто-то типа артиллерии»): ещё шесть
	"slasher":   {"body": "orc", "hp": 58.0, "speed": 2.4, "dmg": 14.0, "r": 0.45, "xp": 2.0, "cost": 1.9, "stage": 0},       # РУБАКА: короткий бросок с лезвием
	"thrower":   {"body": "orc", "hp": 80.0, "speed": 1.5, "dmg": 13.0, "r": 0.5, "xp": 2.5, "cost": 2.4, "stage": 0},        # МЕТАТЕЛЬ: кидает куски бетона
	"gunner":    {"body": "orc", "hp": 62.0, "speed": 1.7, "dmg": 9.0, "r": 0.45, "xp": 2.5, "cost": 2.7, "stage": 0},        # СТРЕЛОК: очередь из автомата, держит дистанцию
	"spewer":    {"body": "trebuchet", "hp": 95.0, "speed": 1.5, "dmg": 9.0, "r": 0.6, "xp": 3.0, "cost": 3.0, "stage": 1},   # СЛИЗНЯК: струя слизи веером, вблизи
	"mortar":    {"body": "cyclops", "hp": 120.0, "speed": 0.8, "dmg": 14.0, "r": 0.6, "xp": 4.0, "cost": 3.6, "stage": 1},   # АРТИЛЛЕРИСТ: бьёт навесом через ящики
	"nest":      {"body": "orc", "hp": 260.0, "speed": 0.0, "dmg": 0.0, "r": 0.8, "xp": 6.0, "cost": 5.0, "stage": 1},        # ГНЕЗДО: не ходит, выпускает бегунов
	"boss1":     {"body": "golem", "hp": 1500.0, "speed": 1.5, "dmg": 18.0, "r": 0.9, "xp": 12.0, "cost": 0.0, "stage": 9},     # БРИГАДИР: разбег, кольцо, подмога
	"boss2":     {"body": "trebuchet", "hp": 3500.0, "speed": 1.1, "dmg": 18.0, "r": 1.0, "xp": 16.0, "cost": 0.0, "stage": 9}, # ХИМИК: веер слизи, лужи, токсичные
	"boss3":     {"body": "cyclops", "hp": 5300.0, "speed": 1.4, "dmg": 22.0, "r": 1.0, "xp": 0.0, "cost": 0.0, "stage": 9},    # ПЕЧЬ: спираль огня, три рывка подряд
	# ИЗМЕНЕНО 26.12.2026, 13:25: здоровье боссов 2-го и 3-го этапа поднято примерно в 1.4 раза: к ним герой приходит с десятком навыков,
	#   и бот убивал их за 8 секунд — их приёмы никто бы не увидел.
	# ИЗМЕНЕНО 26.12.2026, 13:20 (Никита: «9 боссов, менялись рандомно»): ещё шесть. Этап 1 — boss1, 4, 7; этап 2 — boss2, 5, 8; этап 3 — boss3, 6, 9.
	"boss4":     {"body": "orc", "hp": 1450.0, "speed": 1.8, "dmg": 17.0, "r": 0.8, "xp": 12.0, "cost": 0.0, "stage": 9},       # МЯСНИК: тесаки веером, ярость
	"boss7":     {"body": "goblin", "hp": 1300.0, "speed": 2.2, "dmg": 12.0, "r": 0.75, "xp": 12.0, "cost": 0.0, "stage": 9},   # ВОЖАК: три прыжка подряд, вой ускоряет стаю
	"boss5":     {"body": "golem", "hp": 3400.0, "speed": 1.2, "dmg": 18.0, "r": 0.9, "xp": 16.0, "cost": 0.0, "stage": 9},     # ЭЛЕКТРИК: крест молний, удары с потолка
	"boss8":     {"body": "orc", "hp": 3300.0, "speed": 1.6, "dmg": 18.0, "r": 0.85, "xp": 16.0, "cost": 0.0, "stage": 9},      # САПЁР: гранаты, дорожка взрывов
	"boss6":     {"body": "golem", "hp": 5800.0, "speed": 1.2, "dmg": 22.0, "r": 1.05, "xp": 0.0, "cost": 0.0, "stage": 9},     # ПРЕСС: прыжок с ударной волной, плиты
	"boss9":     {"body": "trebuchet", "hp": 5000.0, "speed": 0.9, "dmg": 20.0, "r": 1.1, "xp": 0.0, "cost": 0.0, "stage": 9},  # МАТКА: кладки яиц, спираль слизи
}
const JUMPERS := ["leaper", "boss6", "boss7"]
# ИЗМЕНЕНО 26.12.2026, 19:50: кто умеет перелезать через ящики и бочки (как в обычном бою). Громилы, щитоносцы, артиллерия и боссы — обходят.
const CLIMBERS := ["goblin", "orc", "bomber", "toxic", "slasher", "spewer", "thrower", "screamer"]
var _hop := {}                      # перелезает: {phase, t, p0, p1, p2}; пусто — обычный шаг
var _hop_cd := 0.0                  # пауза между попытками
var _hop_go := Vector3.ZERO         # идёт прямо к ящику, через который решил перелезть     # кто не бежит рывком, а прыгает по дуге
const TINTS := {"leaper": Color(0.7, 0.3, 0.9, 0.12), "bomber": Color(1.0, 0.45, 0.05, 0.08), "toxic": Color(0.35, 1.0, 0.1, 0.13),
	"riot": Color(0.1, 0.15, 0.3, 0.3), "screamer": Color(1.0, 0.9, 0.85, 0.1), "juggernaut": Color(0.12, 0.12, 0.14, 0.35), "slasher": Color(0.6, 0.05, 0.05, 0.12), "gunner": Color(0.2, 0.28, 0.12, 0.25),
	"mortar": Color(0.35, 0.2, 0.08, 0.2), "spewer": Color(0.5, 0.75, 0.1, 0.15), "thrower": Color(0.35, 0.35, 0.35, 0.2),
	"boss2": Color(0.3, 0.9, 0.1, 0.1), "boss3": Color(1.0, 0.25, 0.02, 0.12),
	"boss4": Color(0.8, 0.05, 0.05, 0.12), "boss5": Color(0.2, 0.55, 1.0, 0.12), "boss6": Color(0.15, 0.15, 0.18, 0.3),
	"boss7": Color(0.05, 0.05, 0.08, 0.35), "boss8": Color(0.35, 0.4, 0.1, 0.15), "boss9": Color(0.6, 0.9, 0.2, 0.12)}
const SIZES := {"leaper": 0.95, "screamer": 1.12, "riot": 1.08, "juggernaut": 1.15, "slasher": 1.05, "thrower": 1.12, "mortar": 0.85, "spewer": 0.85, "boss1": 1.4, "boss2": 1.7, "boss3": 1.45,
	"boss4": 1.65, "boss5": 1.4, "boss6": 1.65, "boss7": 1.75, "boss8": 1.6, "boss9": 1.95}

var variant := "goblin"            # вид в вылазке (kind — чью модель взяли)
var raid: Node3D
var is_boss := false
var body_r := 0.4
var _dmg := 10.0
var _think := 2.0                  # секунд до следующего особого действия (плевок, разбег, приём босса)
var _windup := 0.0                 # замах: стоит и «заряжается», игрок успевает отбежать
var _dash := Vector3.ZERO          # куда несётся (громила, босс)
var _dash_left := 0.0
var _dash_hit := false
const LEAP := 0.55                 # секунд в прыжке
var _move_i := 0                   # номер приёма босса — идут по кругу
var _jam := 0.0                    # сколько секунд топчется на месте; отрицательное — «протискивается»
var _strike := 0.0                 # пауза между ударами вблизи


# Характеристики ставим ДО add_child: enemy.gd в _ready() уже читает kind
# ИЗМЕНЕНО 28.12.2026 (задание 14): у каждого босса своя 3D-модель из листа ChatGPT (char_boss_*).
const CUBE_RAID := {"goblin": "Бегун", "orc": "Заражённый", "catapult": "Плевун", "leaper": "Прыгун", "bomber": "Подрывник",
	"cyclops": "Громила", "trebuchet": "Раздутый", "toxic": "Токсичный", "riot": "Щитовик\n(щит)", "screamer": "Крикун",
	"juggernaut": "Джаггернаут\n(щит)", "slasher": "Потрошитель", "thrower": "Метатель", "gunner": "Стрелок", "spewer": "Блевун",
	"mortar": "Миномётчик", "nest": "Гнездо", "boss1": "БОСС: Бригадир", "boss2": "БОСС: Химик", "boss3": "БОСС: Печь",
	"boss4": "БОСС: Мясник", "boss5": "БОСС: Электрик", "boss6": "БОСС: Пресс", "boss7": "БОСС: Вожак", "boss8": "БОСС: Сапёр",
	"boss9": "БОСС: Матка"}
const BOSS_MODELS := {"boss1": "boss_foreman", "boss2": "boss_chemist", "boss3": "boss_furnace", "boss4": "boss_butcher",
	"boss5": "boss_electric", "boss6": "boss_press", "boss7": "boss_alpha", "boss8": "boss_sapper", "boss9": "boss_mother"}

func setup(k: String, r: Node3D, power: float) -> void:
	variant = k
	kind = STATS[k].body
	is_boss = k.begins_with("boss")
	toy_model = BOSS_MODELS.get(k, "")
	cube_name = CUBE_RAID.get(k, "")     # ИЗМЕНЕНО 28.12.2026: подпись куба-заглушки
	if is_boss:
		cube_color = Color(0.6, 0.1, 0.1)
	raid = r
	world = r
	var s: Dictionary = STATS[k]
	max_hp = s.hp * power
	hp = max_hp
	# ИЗМЕНЕНО: +12 % всем (зал стал больше) и понемногу быстрее с каждой комнатой и сложностью, но не больше чем на треть
	speed = s.speed * 1.12 * 0.8 * 0.7 * minf(1.0 + 0.004 * r.rooms_done + 0.03 * Profile.raid_rank, 1.33)   # ИЗМЕНЕНО 28.12.2026: × 0.7 на время теста (Никита)
#   # ИЗМЕНЕНО 27.12.2026, 01:20 (План 4, п.10): ×0.8 — зомби на 20% медленнее
	body_r = s.r * 0.8                          # ИЗМЕНЕНО 26.12.2026, 20:00: фигура меньше — и «тело» для попаданий чуть меньше
	_dmg = s.dmg * (1.0 + (power - 1.0) * 0.5)
	_think = randf_range(1.2, 2.6)


func _ready() -> void:
	super()                                     # super() — сначала сделать всё, что делает enemy.gd
	scale = Vector3.ONE * SIZES.get(variant, 1.0) * 0.7   # ИЗМЕНЕНО 26.12.2026, 20:00: на 30 % меньше, как и герой
	if (_toy or _tchar) and is_boss:
		scale *= 1.6 if toy_model == "" else 1.25   # ИЗМЕНЕНО 28.12.2026: своя модель босса и так крупная (рост 2.6 м)               # ИЗМЕНЕНО 27.12.2026: босс-картинка заметно крупнее обычных (раньше его выделяла раскраска модели)
	_sheet_skin()
	_flank = randf_range(-0.75, 0.75)
	_dress()
	_overlay.albedo_color = _current_color()
	_intro_t = minf(_intro_t, 1.2)              # на стене крик длится 3 с; здесь за это время зомби успевали расстрелять


var _flank := 0.0                  # с какой стороны заходит, рад: толпа окружает, а не идёт гуськом
var _chill_t := 0.0                # холод (навык «Лёд»)
var _chill := 0.0
var _poison_t := 0.0
var _poison := 0.0
var _poison_tick := 0.0
var _haste := 0.0                  # сколько ещё секунд действует крик крикуна
var _puddle_cd := 0.6
var _leap_from := Vector3.ZERO
var _shield: Node3D


# ПОХОДКИ в вылазке свои: ползуны из обычного боя (0.3 м/с) здесь только тянули бы время. Каждый седьмой заражённый
#   ползёт, но бодро, каждый пятый — шатается.
# ИЗМЕНЕНО 26.12.2026, 21:20 (Никита: «модели врагов и боссов по листам ChatGPT»). Своя раскраска вида — по его листу:
#   assets/textures/zombie_skins/<вид>_<номер поверхности>.png (печёт tools/bake_zombies.py). Скелет и анимации — общие.
#   Материал делаем один на вид и поверхность (static) — тысяча зомби не плодит тысячу материалов.
static var _skin_mats := {}

func _sheet_skin() -> void:
	if _toy or _tchar:             # ИЗМЕНЕНО 27.12.2026: зомби-картинка — раскраска невидимой модели не нужна
		return
	if not ResourceLoader.exists("res://assets/textures/zombie_skins/%s_0.png" % variant):
		return
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.get_parent() == self or not mi.mesh is ArrayMesh:
			continue
		for i in mi.mesh.get_surface_count():
			var path := "res://assets/textures/zombie_skins/%s_%d.png" % [variant, i]
			if not ResourceLoader.exists(path):
				continue
			var key := "%s/%s/%d" % [variant, mi.name, i]
			if not _skin_mats.has(key):
				var src := mi.get_active_material(i) as StandardMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as StandardMaterial3D
				m.albedo_texture = load(path)
				m.albedo_color = Color.WHITE                   # цвета уже в рисунке, старый оттенок не нужен
				_skin_mats[key] = m
			mi.set_surface_override_material(i, _skin_mats[key])


func _skinned_variant() -> void:
	if variant != "orc":
		return
	var roll := randf()
	if roll < 0.14:
		_habit = "crawl"
		_walk_anim = "crawl"
		speed *= 0.75
	elif roll < 0.34:
		_habit = "shamble"


# «ОДЕЖДА»: по силуэту и цвету сразу видно, кто это. Пока нет моделей по листам ChatGPT — навешиваем детали на общую модель.
# ИЗМЕНЕНО 28.12.2026, 21:15: в вылазке кубы-заглушки по общему переключателю (в бою — свой, см. enemy.gd)
func _use_cube() -> bool:
	return Style.PLACEHOLDER


func _dress() -> void:
	# ИЗМЕНЕНО 27.12.2026, 22:20 (Никита: «перенесём всё на те же картинки»): у зомби-картинки снаряжения из 3D-деталей
	#   (каски, щиты, баллоны) нет — оно было бы пришито к невидимому скелету и висело бы в воздухе рядом с картинкой.
	#   Вид различаем оттенком (TINTS) и размером (SIZES), а боссов — ещё и размером ×2 и цветной вспышкой.
	if (_toy or _tchar or Style.PLACEHOLDER) and variant not in ["riot", "juggernaut"]:   # щит оставляем: он не украшение — держит выстрелы спереди
		return
	match variant:
		"bomber":                                   # красный баллон на спине
			_wear("Spine2", CylinderMesh.new(), Vector3(0.3, 0.55, 0.3), Vector3(0, 0.05, -0.28), Color(0.9, 0.12, 0.05), 0.7)
		"riot", "juggernaut":                       # стальной щит перед собой, со смотровой щелью
			_shield = _gear(BoxMesh.new(), Vector3(0.85, 1.3, 0.07), Vector3(0, 1.0, 0.6), Color(0.42, 0.46, 0.52), 0.0)
			var slit := MeshInstance3D.new()
			slit.mesh = BoxMesh.new()
			slit.material_override = Effects._glow_material(Color(0.55, 0.85, 1.0))
			slit.scale = Vector3(0.6, 0.09, 1.3)
			slit.position = Vector3(0, 0.27, 0)
			_shield.add_child(slit)
		"slasher":                                  # костяное лезвие вместо руки
			_wear("RightHand", PrismMesh.new(), Vector3(0.16, 1.0, 0.07), Vector3(0, 0.5, 0), Color(0.9, 0.86, 0.72), 0.12)
		"gunner":                                   # каска и автомат
			_wear("Head", SphereMesh.new(), Vector3(0.34, 0.28, 0.36), Vector3(0, 0.14, 0.02), Color(0.28, 0.33, 0.18), 0.0)
			_gear(BoxMesh.new(), Vector3(0.09, 0.12, 0.85), Vector3(-0.12, 1.15, 0.5), Color(0.12, 0.12, 0.13), 0.0)
		"thrower":                                  # кусок бетона в руке (пропадает на миг после броска)
			_wear("RightHand", BoxMesh.new(), Vector3(0.36, 0.3, 0.34), Vector3(0, 0.2, 0.05), Color(0.55, 0.53, 0.5), 0.0)
		"mortar":                                   # живая мортира из спины
			_wear("Spine2", CylinderMesh.new(), Vector3(0.26, 0.62, 0.26), Vector3(0, 0.36, -0.16), Color(0.36, 0.22, 0.16), 0.0)
			_wear("Spine2", CylinderMesh.new(), Vector3(0.19, 0.05, 0.19), Vector3(0, 0.68, -0.16), Color(1.0, 0.45, 0.1), 2.5)
		"spewer":                                   # раздутый светящийся зоб
			_wear("Neck", SphereMesh.new(), Vector3(0.36, 0.34, 0.36), Vector3(0, 0.0, 0.14), Color(0.6, 0.95, 0.15), 0.9)
		"nest":                                     # тело прячем, вместо него — нарост из пузырей
			for m in _model.find_children("*", "MeshInstance3D", true, false):
				m.visible = false
			# ИЗМЕНЕНО 28.12.2026, 19:25 (задание 16): есть модель гнезда из листа ChatGPT — ставим её (≈1.6 м в ширину)
			#   вместо шаров. Нет модели — шары, как раньше.
			if ResourceLoader.exists("res://assets/models/real/real_nest.glb"):
				var nest_m: Node3D = preload("res://scripts/castle/sheet_building.gd").real("real_nest", 1.6)
				add_child(nest_m)
				return
			for at in [[0.0, 0.3, 0.0, 1.5], [0.5, 0.35, 0.2, 0.8], [-0.5, 0.3, 0.1, 0.9], [0.1, 0.3, -0.55, 0.8], [0.0, 0.85, 0.05, 0.75], [-0.15, 0.4, 0.55, 0.7]]:
				_gear(SphereMesh.new(), Vector3(at[3], at[3] * 0.85, at[3]), Vector3(at[0], at[1], at[2]), Color(0.42, 0.12, 0.14), 0.0)
			for at in [Vector3(0.3, 0.75, 0.35), Vector3(-0.35, 0.65, 0.4), Vector3(0.0, 1.2, 0.2), Vector3(0.45, 0.6, -0.2)]:
				_gear(SphereMesh.new(), Vector3.ONE * 0.24, at, Color(0.75, 1.0, 0.2), 2.0)
		"boss1":                                    # жёлтая каска
			_wear("Head", SphereMesh.new(), Vector3(0.48, 0.36, 0.52), Vector3(0, 0.2, 0.02), Color(1.0, 0.72, 0.05), 0.2)
		"boss2":                                    # две цистерны на спине
			for x in [-0.22, 0.22]:
				_wear("Spine2", CylinderMesh.new(), Vector3(0.36, 0.7, 0.36), Vector3(x, 0.1, -0.36), Color(0.4, 0.95, 0.15), 0.7)
		"boss3":                                    # раскалённая топка в груди
			_wear("Spine2", SphereMesh.new(), Vector3(0.42, 0.42, 0.3), Vector3(0, 0.05, 0.2), Color(1.0, 0.35, 0.05), 4.0)
		"boss4":                                    # кровавый фартук и тесак в руке
			_wear("Spine1", BoxMesh.new(), Vector3(0.42, 0.75, 0.05), Vector3(0, -0.12, 0.2), Color(0.5, 0.08, 0.06), 0.0)
			_wear("RightHand", BoxMesh.new(), Vector3(0.06, 0.7, 0.28), Vector3(0, 0.35, 0.05), Color(0.75, 0.78, 0.82), 0.15)
		"boss5":                                    # две светящиеся катушки на плечах
			for x in [-0.3, 0.3]:
				_wear("Spine2", CylinderMesh.new(), Vector3(0.18, 0.6, 0.18), Vector3(x, 0.35, -0.15), Color(0.25, 0.6, 1.0), 3.0)
		"boss6":                                    # стальная плита на груди и кувалды вместо кулаков
			_wear("Spine2", BoxMesh.new(), Vector3(0.75, 0.6, 0.12), Vector3(0, 0, 0.26), Color(0.95, 0.65, 0.1), 0.1)
			for hand in ["RightHand", "LeftHand"]:
				_wear(hand, BoxMesh.new(), Vector3(0.36, 0.42, 0.36), Vector3(0, 0.12, 0), Color(0.35, 0.37, 0.42), 0.0)
		"boss7":                                    # ряд костяных шипов вдоль спины и горящие глаза
			for k in 3:
				_wear("Spine2", PrismMesh.new(), Vector3(0.12, 0.34, 0.12), Vector3(0, 0.2 - k * 0.2, -0.24), Color(0.92, 0.86, 0.7), 0.1)
			for x in [-0.06, 0.06]:
				_wear("Head", SphereMesh.new(), Vector3(0.06, 0.06, 0.06), Vector3(x, 0.1, 0.14), Color(1.0, 0.1, 0.05), 5.0)
		"boss8":                                    # каска и ящик взрывчатки на спине
			_wear("Head", SphereMesh.new(), Vector3(0.36, 0.3, 0.4), Vector3(0, 0.15, 0.02), Color(0.3, 0.36, 0.16), 0.0)
			_wear("Spine2", BoxMesh.new(), Vector3(0.5, 0.5, 0.28), Vector3(0, 0, -0.3), Color(0.8, 0.12, 0.06), 0.3)
		"boss9":                                    # гроздь светящихся яиц на спине
			for at in [Vector3(-0.2, 0.2, -0.3), Vector3(0.2, 0.2, -0.3), Vector3(0, 0, -0.38), Vector3(-0.18, -0.2, -0.32), Vector3(0.18, -0.2, -0.32)]:
				_wear("Spine2", SphereMesh.new(), Vector3(0.3, 0.38, 0.3), at, Color(0.75, 1.0, 0.25), 0.9)


# НАДЕТЬ на кость скелета: деталь двигается вместе с головой или спиной (BoneAttachment3D — «крючок» на кости).
#   Размер и сдвиг — в метрах обычного человека; at.z < 0 — за спиной. Кости внутри модели бывают в другом масштабе (сантиметры),
#   поэтому делим на масштаб самой кости.
func _wear(bone: String, mesh: Mesh, size: Vector3, at: Vector3, color: Color, glow: float) -> void:
	var hook := BoneAttachment3D.new()
	for i in _skel.get_bone_count():
		if _skel.get_bone_name(i).ends_with(bone):
			hook.bone_name = _skel.get_bone_name(i)
			break
	_skel.add_child(hook)
	var n := _gear(mesh, size, at, color, glow)
	n.reparent(hook, false)
	var k: float = 1.0 / maxf((_skel.global_transform.basis.get_scale().x / scale.x / _model.scale.x), 0.0001)
	n.scale = size * k
	n.position = at * k


# Одна деталь. glow — светится ли сама (0 — нет). Крепится к _model, поэтому поворачивается вместе с телом.
func _gear(mesh: Mesh, size: Vector3, at: Vector3, color: Color, glow: float) -> Node3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.5
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	n.material_override = m
	n.scale = size
	n.position = at
	_model.add_child(n)
	return n


# Оттенок вида: enemy.gd красит этой «плёнкой» вспышки и возвращает её сюда
func _current_color() -> Color:
	if _chill_t > 0.0:
		return Color(0.4, 0.75, 1.0, 0.45)
	return TINTS.get(variant, super())


# ЛЁД: замедлить на share (0.25 = на четверть) на time секунд. ЯД: dps урона в секунду, свежий яд продлевает старый
func chill(share: float, time: float) -> void:
	if _chill_t <= 0.0:
		_overlay.albedo_color = Color(0.4, 0.75, 1.0, 0.45)
	_chill = share * (0.5 if is_boss else 1.0)
	_chill_t = time

func venom(dps: float, time: float) -> void:
	_poison = maxf(_poison, dps)
	_poison_t = time


# Скорость прямо сейчас: лёд замедляет, крик ускоряет
func _pace() -> float:
	return speed * (1.0 - (_chill if _chill_t > 0.0 else 0.0)) * (1.5 if _haste > 0.0 else 1.0)


func _physics_process(delta: float) -> void:
	_time += delta
	if _dead:
		if position.y > 0.0:                    # убили наверху ящика — тело сползает на пол, а не висит в воздухе
			position.y = maxf(position.y - delta * 3.5, 0.0)
		return
	_chill_t -= delta
	_haste -= delta
	if _poison_t > 0.0:
		_poison_t -= delta
		_poison_tick -= delta
		if _poison_tick <= 0.0:
			_poison_tick = 0.5
			take_damage(_poison * 0.5, "acid")
			if _dead:
				return
	if _burn_timer > 0.0:                       # горит (навык «Зажигательные»)
		_burn_timer -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.5
			take_damage(_burn_dps * 0.5, "fire")
			if _dead:
				return
	if _stun_timer > 0.0:
		_stun_timer -= delta
		if _stun_timer <= 0.0:
			_overlay.albedo_color = _current_color()
		return
	if _intro_t > 0.0:                          # встаёт с пола / кричит
		_intro_t -= delta
		if _intro_t <= 0.0:
			_play(_walk_anim, 0.3)
		return
	if not _hop.is_empty():
		_hop_step(delta)
		return
	_hop_cd -= delta
	if raid.ai_mode and _ai_tick(delta):        # ИЗМЕНЕНО 26.12.2026, 23:00 (План 3): «мозг» склада. true — сам походил, бежать на героя не надо
		return
	var hero: Vector3 = raid.aim()              # ИЗМЕНЕНО 26.12.2026, 15:08: на приманку, если она стоит
	var to := Vector3(hero.x - position.x, 0, hero.z - position.z)
	var dist := to.length()
	_strike -= delta
	if _dash_left > 0.0:                        # несётся: не поворачивает, бьёт один раз
		_dash_left -= delta
		if variant in JUMPERS:                  # прыжок: по дуге вверх и вниз (синус), и ящики ему не помеха
			position += _dash * delta
			position.x = clampf(position.x, -raid.room.half_x + 0.5, raid.room.half_x - 0.5)
			position.z = clampf(position.z, -raid.room.rows + 0.5, -0.5)
			position.y = 1.7 * sin(PI * clampf(_dash_left / LEAP, 0.0, 1.0))
			if _dash_left <= 0.0:
				position.y = 0.0
				position = raid.room.push_out(position, _wall_r())
				raid._decal_blood(position, 0.8)
				if position.distance_to(raid.hero.position) < body_r + 0.85:
					raid.hero.hurt(_dmg)
				if is_boss:
					_landed()
				_windup = 0.0
				_strike = 0.9                       # приземлился — секунду приходит в себя
			return
		var next := position + _dash * delta
		var fixed: Vector3 = raid.room.push_out(next, _wall_r())
		position = fixed
		_animate_walk(_dash.length() * delta * 0.5)
		if not _dash_hit and position.distance_to(raid.hero.position) < body_r + 0.8:
			_dash_hit = true
			raid.hero.hurt(_dmg * 1.3)
		if fixed.distance_to(next) > 0.05:      # врезался в стену — оглушил сам себя: время пострелять
			_dash_left = 0.0
			raid._shake_camera(0.25, 0.3)
			Effects.play_sound("big_hit")
			stun(1.3)
		return
	if _windup > 0.0:
		_windup -= delta
		_look(to, delta)
		if _windup <= 0.0:
			_special(to.normalized())
		return
	if variant == "bomber" and dist < 1.7:      # добежал: моргает 0.5 с и взрывается — успей отойти
		_start_special(to.normalized())
		return
	if variant in ["toxic", "boss9"]:
		_puddle_cd -= delta
		if _puddle_cd <= 0.0:
			_puddle_cd = 1.2
			raid.slime_pool(position, 1.1 if is_boss else 0.75, 5.0)
	_think -= delta
	if _think <= 0.0 and _wants_special(dist, hero):
		_start_special(to.normalized())
		return
	if dist < body_r + 0.75:                    # достаёт рукой
		_look(to, delta)
		if _strike <= 0.0:
			_strike = 1.1
			_attack_animation()
		return
	if _strike > 0.55:                          # ещё машет рукой — не скользить по полу
		return
	# ШАГ: направление подсказывает комната (в обход ящиков), плюс расталкивание с соседями
	_hop_go = Vector3.ZERO
	if _hop_cd <= 0.0 and variant in CLIMBERS and _try_hop(hero):
		return
	var dir: Vector3 = _hop_go if _hop_go != Vector3.ZERO else raid.room.step_to_hero(position, hero)
	var sees: bool = raid.room.sees(position, hero)
	# ОКРУЖЕНИЕ: видит героя издалека — идёт не прямо, а по своей дуге. Ближе 2.5 м сворачивает на него.
	if sees and dist > 2.5 and variant in ["goblin", "orc", "leaper", "bomber", "toxic", "slasher", "spewer"]:
		var arc := dir.rotated(Vector3.UP, _flank * clampf((dist - 2.5) / 3.0, 0.0, 1.0))
		if _jam < 0.0 or raid.room.blocked(position + arc * 0.7):
			_flank = -_flank                    # дуга упёрлась в ящик — идём прямо, а потом попробуем с другой стороны
		else:
			dir = arc
	# Щитоносец поворачивается медленно (см. _look), крикун держится за спинами остальных
	if variant == "screamer" and dist < 5.0 and sees:
		dir = -to.normalized()
	if variant in ["catapult", "gunner", "thrower", "mortar"] and dist < (7.0 if variant != "catapult" else 5.5) and sees:
		dir = -to.normalized() if dist < 4.0 else Vector3(-to.z, 0, to.x).normalized() * (1.0 if int(_time / 2.0) % 2 == 0 else -1.0)
	var step := dir * _pace() * delta
	for o in raid.zombies:
		if o == self or not is_instance_valid(o) or _jam < 0.0:
			continue
		var d := Vector3(position.x - o.position.x, 0, position.z - o.position.z)
		var gap: float = body_r + o.body_r - d.length()
		if gap > 0.0:
			step += d.normalized() * gap * 0.3
	var before := position
	position = raid.room.push_out(position + step, _wall_r())
	# ПРОБКА: двое встретились в узком проходе и толкают друг друга на месте. Секунду не продвигаемся —
	#   полторы секунды не обращаем внимания на соседей и протискиваемся. Без этого комната могла не закончиться.
	_jam = _jam + delta if _jam < 0.0 or position.distance_to(before) < _pace() * delta * 0.3 else 0.0
	if _jam > 1.0:
		_jam = -1.5
	_look(dir, delta)
	_animate_walk(_pace() * delta)


# РЕШИТЬ, ЛЕЗТЬ ЛИ. Смотрим на клетку прямо по направлению к герою (по большей оси). Если там ящик или бочка,
#   а за ней свободно и путь оттуда короче хотя бы на 3 шага, чем обходить, — перелезаем. Иначе идём в обход.
func _try_hop(hero: Vector3) -> bool:
	_hop_cd = 0.3                                          # проверяем не каждый кадр
	var room = raid.room
	var c: Vector2i = room.cell_of(position)
	var to := hero - position
	var d := Vector2i(signi(to.x), 0) if absf(to.x) > absf(to.z) else Vector2i(0, -signi(to.z))   # ряды растут к дальней стене (−z)
	# ищем ящик в 1–3 клетках прямо по пути к герою; до него должно быть свободно
	var mid: Vector2i = c + d
	var gap := 0
	while gap < 3 and room.climb_height(mid) < 0.0 and room.path_len(mid) < 999:
		mid += d
		gap += 1
	var h: float = room.climb_height(mid)
	if h < 0.0:
		return false
	# ящики стоят и рядами: идём по крышкам до 3 клеток подряд, спрыгиваем на первую свободную
	var tops: Array = [room.cell_pos(mid) + Vector3(0, h, 0)]
	var far: Vector2i = mid + d
	while room.climb_height(far) > 0.0 and tops.size() < 3:
		tops.append(room.cell_pos(far) + Vector3(0, room.climb_height(far), 0))
		far += d
	if room.path_len(far) + gap + tops.size() + 2 > room.path_len(c):   # через ящик не короче обхода — незачем лезть
		return false
	if gap > 0 or room.cell_pos(mid).distance_to(Vector3(position.x, 0, position.z)) > 1.1:
		_hop_go = Vector3(d.x, 0, -d.y)                    # решил лезть, но ящик ещё впереди — идём к нему прямо, не в обход
		_hop_cd = 0.0
		return false
	_hop = {"phase": "squat", "t": 0.0, "p0": position, "p1": tops[0], "tops": tops, "i": 0, "p2": room.cell_pos(far), "h": h}
	_look(to, 1.0)
	return true


# САМ ПРЫЖОК: присел → дуга на верх предмета → постоял, пригнувшись → дуга вниз → приземлился на согнутые ноги.
#   Высота дуги — от высоты предмета, поэтому на бочку прыжок ниже, чем на высокий ящик.
func _hop_step(delta: float) -> void:
	var c := _hop
	c.t += delta
	var T: float = {"squat": 0.16, "up": 0.38, "top": 0.18 if c.tops.size() == 1 else 0.32, "down": 0.34, "land": 0.14}[c.phase]
	var k: float = clampf(c.t / T, 0.0, 1.0)
	match c.phase:
		"squat":
			_model.position.y = -0.18 * k
		"up":
			_model.position.y = -0.18 * (1.0 - k)
			var flat: Vector3 = c.p0.lerp(Vector3(c.p1.x, 0, c.p1.z), k)
			position = Vector3(flat.x, lerpf(c.p0.y, c.p1.y, k) + sin(k * PI) * 0.45, flat.z)
		"top":                                             # идёт по крышкам; между ящиками разной высоты — шаг вверх/вниз
			var a: Vector3 = c.tops[c.i]
			var b: Vector3 = c.tops[mini(c.i + 1, c.tops.size() - 1)]
			position = a.lerp(b, k)
			_animate_walk(_pace() * delta * 0.6)
			if k >= 1.0 and c.i + 1 < c.tops.size() - 1:
				c.i += 1
				c.t = 0.0
				return
			if k >= 1.0:
				c.p1 = b
		"down":
			var flat2: Vector3 = Vector3(c.p1.x, 0, c.p1.z).lerp(c.p2, k)
			position = Vector3(flat2.x, lerpf(c.p1.y, 0.0, k * k) + sin(k * PI) * 0.25, flat2.z)
		"land":
			position.y = 0.0
			_model.position.y = -0.2 * sin(k * PI)
	if k < 1.0:
		return
	var order := ["squat", "up", "top", "down", "land"]
	var i := order.find(c.phase)
	if c.phase == "up":
		Effects.play_sound("bite")                             # топнул по крышке ящика
	if i + 1 >= order.size():
		_model.position.y = 0.0
		position = raid.room.push_out(Vector3(position.x, 0, position.z), _wall_r())
		_hop = {}
		_hop_cd = 1.5
		return
	c.phase = order[i + 1]
	c.t = 0.0


# Радиус для СТЕН — не больше 0.42 м, даже у громилы. Проход между ящиками — 1 м, и крупные (радиус 0.7) застревали в нём
#   навсегда: дверь не открывалась, вылазка вставала. Плечами чуть заденет ящик — это незаметно.
func _wall_r() -> float:
	return minf(body_r, 0.42)


# Урон — как в enemy.gd, но цифры мельче: камера здесь ближе, пуль много, и крупные цифры закрывали бой
func take_damage(amount: float, source: String = "") -> void:
	if _dead:
		return
	# ЩИТ: пуля в лоб почти не ранит. «В лоб» — герой в пределах 60° от направления взгляда. Обойди сбоку — или жди замаха.
	if _shield and source == "hero" and _windup <= 0.0 and not _stunned():
		var face := Vector3(sin(_model.rotation.y), 0, cos(_model.rotation.y))
		var to: Vector3 = raid.hero.position - position
		to.y = 0.0
		if face.dot(to.normalized()) > 0.5:
			amount *= 0.2 if variant == "riot" else 0.45
			if randf() < 0.3:
				Effects.play_sound("ricochet")
				Effects.muzzle_flash(raid, position + face * 0.7 + Vector3(0, 0.90, 0), 0.08, Color(1.0, 0.9, 0.6))
	hp -= amount
	if raid.ai_mode and ai_state != "chase":     # ранили — значит, нашли: сразу в погоню
		_spot()
	if source == "hero" and randf() < 0.16:
		raid._decal_blood(position, randf_range(0.5, 1.0), variant)
	var size := 34 if source == "fire" else 46
	Effects.damage_number(world, global_position + Vector3(randf_range(-0.3, 0.3), 2.1, 0), amount, SOURCE_COLORS.get(source, Color.WHITE), size)
	_overlay.albedo_color = Color(1, 1, 1, 0.12 if is_boss else 0.4)    # в босса попадают десятки пуль в секунду — яркая вспышка не гасла бы
	create_tween().tween_property(_overlay, "albedo_color", _current_color(), 0.15)
	if hp <= 0.0:
		_die()


func _stunned() -> bool:
	return _stun_timer > 0.0


# Плавно повернуть тело по направлению
func _look(dir: Vector3, delta: float) -> void:
	if dir.length() > 0.01:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(dir.x, dir.z), minf(delta * (2.2 if _shield else 9.0), 1.0))


# ===============================================================
# ОСОБЫЕ ДЕЙСТВИЯ. Всегда в два шага: ЗАМАХ (видно, что сейчас будет) → ДЕЙСТВИЕ. Иначе уворачиваться было бы не от чего.
# ===============================================================
func _wants_special(dist: float, hero: Vector3) -> bool:
	if is_boss:
		return true
	match variant:
		"catapult": return dist < 9.0 and raid.room.sees(position, hero)
		"cyclops": return dist > 2.5 and dist < 8.0 and raid.room.sees(position, hero)
		"leaper": return dist > 2.0 and dist < 6.0
		"juggernaut": return dist < 3.2
		"screamer": return raid.zombies.size() > 2
		"slasher": return dist > 1.8 and dist < 4.5 and raid.room.sees(position, hero)
		"thrower": return dist > 2.5 and dist < 11.0 and raid.room.sees(position, hero)
		"gunner": return dist < 11.0 and raid.room.sees(position, hero)
		"spewer": return dist < 5.5 and raid.room.sees(position, hero)
		"mortar": return dist > 3.0                             # навесом: видеть героя не обязательно
		"nest": return raid.zombies.size() < 13
	return false


func _start_special(dir: Vector3) -> void:
	_windup = {"slasher": 0.4, "gunner": 0.6, "thrower": 0.55, "spewer": 0.55, "mortar": 0.6, "nest": 0.7, "catapult": 0.5, "leaper": 0.45, "bomber": 0.5, "screamer": 0.9}.get(variant, 0.85)
	_play("scream" if variant not in ["catapult", "thrower", "gunner", "slasher"] else "attack", 0.15, 1.4)
	match variant:
		"cyclops":
			_aim_dash(dir, 8.5)
		"leaper":                                       # запомнил, где ты СЕЙЧАС, — туда и прыгнет
			var to: Vector3 = raid.hero.position + raid.hero.velocity * 0.35 - position
			to.y = 0.0
			_dash = to.limit_length(6.0) / LEAP
			raid.warn_circle(position + _dash * LEAP, 1.0, _windup + LEAP)
		"slasher":
			_aim_dash(dir, 11.0)
		"gunner":                                       # тонкий красный луч прицела — видно, куда полетит очередь
			_shot_dir = dir
			raid.warn_line(position, dir, _windup, 0.06, 11.0)
		"bomber":
			raid.warn_circle(position, 2.2, _windup)
		"juggernaut":
			raid.warn_circle(position, 2.8, _windup)
		"boss1":
			if _move_i % 3 == 0:
				_aim_dash(dir, 10.0)
			else:
				raid.warn_circle(position, 1.6, _windup)
		"boss2":
			raid.warn_circle(position, 1.8, _windup)
		"boss3":
			if _move_i % 3 == 0:
				_windup = 0.6
				_aim_dash(dir, 11.0)
			else:
				raid.warn_circle(position, 2.0, _windup)
		"boss6", "boss7":                                # прыжок в то место, где ты сейчас; остальные приёмы — просто замах
			if _move_i % 3 == 0:
				_windup = 0.5 if variant == "boss7" else 0.75
				var jump: Vector3 = raid.hero.position + raid.hero.velocity * 0.3 - position
				jump.y = 0.0
				_dash = jump.limit_length(9.0) / LEAP
				raid.warn_circle(position + _dash * LEAP, body_r + 0.85, _windup + LEAP)
			else:
				raid.warn_circle(position, 1.6, _windup)
		"boss4", "boss5", "boss8", "boss9":
			raid.warn_circle(position, 1.6, _windup)


func _aim_dash(dir: Vector3, fast: float) -> void:
	_dash = dir * fast                                  # направление запомнили СЕЙЧАС: успел отойти — промахнётся
	raid.warn_line(position, dir, _windup, body_r)


func _special(dir: Vector3) -> void:
	_think = randf_range(2.2, 3.2)
	match variant:
		"catapult":                                     # УПРЕЖДЕНИЕ: целится туда, где ты БУДЕШЬ, пока летит плевок
			var flight: float = position.distance_to(raid.hero.position) / 6.5
			var aim: Vector3 = raid.hero.position + raid.hero.velocity * flight * 0.6 - position
			aim.y = 0.0
			raid.enemy_shot(position + Vector3(0, 0.90, 0), aim.normalized(), 6.5, _dmg)
		"slasher":
			_think = randf_range(1.6, 2.6)
			_go_dash(0.4)
		"gunner":                                       # 4 пули по лучу: отступил с него — не попал
			_think = randf_range(2.0, 3.0)
			_series(4, 0.12, func(_k):
				Effects.play_sound("rifle")
				raid.enemy_shot(position + Vector3(0, 0.86, 0) + _shot_dir * 0.6, _shot_dir.rotated(Vector3.UP, randf_range(-0.03, 0.03)), 11.0, _dmg, false, false, "tracer"))
		"thrower":
			var fly: float = position.distance_to(raid.hero.position) / 8.0
			var lead: Vector3 = raid.hero.position + raid.hero.velocity * fly * 0.5 - position
			lead.y = 0.0
			Effects.play_sound("throw")                     # ИЗМЕНЕНО 26.12.2026, 19:20: взмах руки
			raid.enemy_shot(position + Vector3(0, 0.98, 0), lead.normalized(), 8.0, _dmg, false, false, "rock")
		"spewer":                                       # струя водит слева направо
			_shot_dir = dir
			var turn := 1.0 if randf() < 0.5 else -1.0
			_series(11, 0.08, func(k):
				raid.enemy_shot(position + Vector3(0, 0.83, 0), _shot_dir.rotated(Vector3.UP, turn * (k - 5) * 0.11), 6.0, _dmg))
		"mortar":                                       # снаряд взлетает и падает через 1.3 с туда, где ты был, с небольшим упреждением
			_think = randf_range(2.6, 3.6)
			Effects.play_sound("mortar_shot")               # ИЗМЕНЕНО 26.12.2026, 19:20: глухой выстрел миномёта
			var land: Vector3 = raid.room.push_out(raid.hero.position + raid.hero.velocity * 0.5, 0.4)
			raid.lob(position + Vector3(0, 1.35, 0), land, 1.3)
			raid.strike_circle(land, 1.5, 1.3, _dmg, false, self)
		"nest":
			_think = 4.5
			for k in 2:
				var out: Vector3 = raid.room.push_out(position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * 1.7, 0.42)
				raid.hatch("goblin", out, 1.2, self)
		"cyclops":
			_go_dash(0.9)
		"leaper":
			_think = randf_range(1.8, 3.0)
			_go_dash(LEAP)
		"bomber":
			hp = 0.0
			_die()                                      # сам взрыв — в raid.gd (_on_died): он один и тот же, убили или добежал
		"screamer":
			Effects.play_sound("boss_roar")
			for z in raid.zombies:
				if is_instance_valid(z) and z != self and z.position.distance_to(position) < 8.0:
					z._haste = 4.0
					Effects.burst(raid, z.position + Vector3(0, 1.65, 0), Color(1.0, 0.3, 0.2), 3, 0.08)
			_think = 6.0
		"juggernaut":
			raid._shake_camera(0.4, 0.3)
			Effects.play_sound("big_hit")
			if position.distance_to(raid.hero.position) < 2.8:
				raid.hero.hurt(_dmg)
		"boss1": _boss1()
		"boss2": _boss2(dir)
		"boss3": _boss3()
		"boss4": _boss4()
		"boss5": _boss5()
		"boss6": _boss6()
		"boss7": _boss7()
		"boss8": _boss8(dir)
		"boss9": _boss9()


# БОСС 1 «БРИГАДИР»: разбег → кольцо кислоты → подмога. Меньше половины здоровья — всё чаще
func _boss1() -> void:
	var angry := hp < max_hp * 0.5
	_think = 1.3 if angry else 2.1
	match _move_i % 3:
		0: _go_dash(1.0)
		1: _ring(14, 2 if angry else 1, 5.0)
		2: raid.spawn_pack(["goblin", "goblin", "orc"] if not angry else ["goblin", "goblin", "leaper", "catapult"])
	_move_i += 1


# БОСС 2 «ХИМИК»: веер слизи в тебя → лужи по всей комнате → токсичные
func _boss2(dir: Vector3) -> void:
	var angry := hp < max_hp * 0.5
	_think = 1.1 if angry else 1.8
	match _move_i % 3:
		0:
			for volley in (4 if angry else 3):
				get_tree().create_timer(volley * 0.35, false).timeout.connect(func():
					if _dead or raid.over:
						return
					var d: Vector3 = (raid.hero.position - position).normalized()
					for k in [-2, -1, 0, 1, 2]:
						raid.enemy_shot(position + Vector3(0, 1.05, 0), d.rotated(Vector3.UP, k * 0.22), 6.0, _dmg * 0.6))
		1:
			for k in (7 if angry else 5):               # сначала красный круг, через секунду — лужа
				var p: Vector3 = raid.hero.position + Vector3(randf_range(-4.5, 4.5), 0, randf_range(-4.5, 4.5)) if k > 0 else raid.hero.position
				raid.warn_circle(p, 1.3, 1.0)
				get_tree().create_timer(1.0, false).timeout.connect(func():
					if not _dead and not raid.over:
						raid.slime_pool(p, 1.3, 6.0)
						if raid.hero.position.distance_to(p) < 1.3:
							raid.hero.hurt(_dmg * 0.6))
		2: raid.spawn_pack(["toxic", "toxic"] if not angry else ["toxic", "toxic", "bomber", "bomber"])
	_move_i += 1


# БОСС 3 «ПЕЧЬ»: рывки подряд → закрученная спираль огня → подмога со щитами
func _boss3() -> void:
	var angry := hp < max_hp * 0.5
	_think = 0.9 if angry else 1.6
	match _move_i % 3:
		0:
			_go_dash(0.75)
			_combo = 2 if angry else 1                  # после рывка — ещё столько же, каждый раз заново прицелившись
		1:
			for k in (44 if angry else 30):             # по две струи навстречу друг другу, каждая чуть повёрнута
				get_tree().create_timer(k * 0.07, false).timeout.connect(func():
					if _dead or raid.over:
						return
					for s in [0.0, PI]:
						raid.enemy_shot(position + Vector3(0, 1.05, 0), Vector3.FORWARD.rotated(Vector3.UP, k * 0.33 + s), 5.2, _dmg * 0.5, true))
		2: raid.spawn_pack(["riot", "goblin", "goblin"] if not angry else ["riot", "riot", "leaper", "leaper"])
	if _move_i % 3 == 0 and _combo > 0:
		_repeat_dash()
	_move_i += 1

var _combo := 0
var _shot_dir := Vector3.FORWARD        # куда целился стрелок в начале замаха

func _repeat_dash() -> void:
	get_tree().create_timer(1.0, false).timeout.connect(func():
		if _dead or raid.over or _combo <= 0 or _stun_timer > 0.0:
			return
		_combo -= 1
		var d: Vector3 = raid.hero.position - position
		d.y = 0.0
		_dash = d.normalized() * 11.0
		raid.warn_line(position, d.normalized(), 0.45, body_r)
		get_tree().create_timer(0.45, false).timeout.connect(func():
			if not _dead:
				_go_dash(0.7))
		if _combo > 0:
			_repeat_dash())


# ===============================================================
# ЕЩЁ ШЕСТЬ БОССОВ (ИЗМЕНЕНО 26.12.2026, 13:20). У каждого, как у первых трёх, три приёма по кругу: _move_i % 3 = 0, 1, 2.
#   Меньше половины здоровья — angry: приёмы чаще и гуще. Подмогу зовём через _help(): она следит, чтобы толпа не росла без конца.
# ===============================================================
func _angry() -> bool:
	return hp < max_hp * 0.5


# Подмога: не больше 9 зомби в комнате сразу — иначе и телефону тяжело, и пройти нельзя
func _help(kinds: Array) -> void:
	raid.spawn_pack(kinds.slice(0, maxi(10 - raid.zombies.size(), 0)))


# Повторить action n раз с паузой gap секунд, пока босс жив. k — номер повтора
func _series(n: int, gap: float, action: Callable) -> void:
	for k in n:
		get_tree().create_timer(k * gap + 0.01, false).timeout.connect(func():
			if not _dead and not raid.over:
				action.call(k))


func _to_hero() -> Vector3:
	var d: Vector3 = raid.hero.position - position
	d.y = 0.0
	return d.normalized()


# БОСС 4 «МЯСНИК»: веер тесаков → ярость (4 с бежит в полтора раза быстрее — уводи его кругами) → бегуны
func _boss4() -> void:
	_think = 1.3 if _angry() else 2.0
	match _move_i % 3:
		0: _series(4 if _angry() else 3, 0.4, func(_k):
			for a in [-0.3, 0.0, 0.3]:
				raid.enemy_shot(position + Vector3(0, 0.90, 0), _to_hero().rotated(Vector3.UP, a), 7.5, _dmg * 0.7, false, true))
		1:
			_haste = 4.0
			_think = 3.5
			Effects.play_sound("boss_roar")
		2: _help(["goblin", "goblin", "orc", "goblin"] if _angry() else ["goblin", "goblin", "orc"])
	_move_i += 1


# БОСС 7 «ВОЖАК»: три прыжка подряд → вой: вся стая быстрее, и приходят новые → костяные шипы кольцом
func _boss7() -> void:
	_think = 1.2 if _angry() else 1.9
	match _move_i % 3:
		0:
			_combo = 3 if _angry() else 2               # ещё столько прыжков после первого, см. _landed()
			_go_dash(LEAP)
		1:
			Effects.play_sound("boss_roar")
			_help(["goblin", "goblin", "leaper"] if _angry() else ["goblin", "goblin", "goblin"])
			for z in raid.zombies:
				if is_instance_valid(z):
					z._haste = 3.0
		2: _blades(12, 2 if _angry() else 1)
	_move_i += 1


# Босс приземлился после прыжка. Вожак целится и прыгает снова, Пресс пускает ударную волну
func _landed() -> void:
	raid._shake_camera(0.4, 0.3)
	Effects.play_sound("big_hit")
	if variant == "boss6":
		_ring(16, 2 if _angry() else 1, 5.0)
	if _combo > 0:
		_combo -= 1
		get_tree().create_timer(0.35, false).timeout.connect(func():
			if _dead or raid.over or _stun_timer > 0.0:
				return
			var jump: Vector3 = (raid.hero.position + raid.hero.velocity * 0.3 - position)
			jump.y = 0.0
			_dash = jump.limit_length(9.0) / LEAP
			raid.warn_circle(position + _dash * LEAP, body_r + 0.85, 0.4 + LEAP)
			get_tree().create_timer(0.4, false).timeout.connect(func():
				if not _dead and _dash_left <= 0.0:
					_go_dash(LEAP)))


# Кольцо из тесаков-шипов: то же, что _ring, но быстрее и твёрдые
func _blades(n: int, waves: int) -> void:
	_series(waves, 0.5, func(w):
		for k in n:
			raid.enemy_shot(position + Vector3(0, 0.75, 0), Vector3.FORWARD.rotated(Vector3.UP, TAU * (k + w * 0.5) / n), 6.0, _dmg * 0.6, false, true))


# БОСС 5 «ЭЛЕКТРИК»: крест молний по полу, потом тот же крест, повёрнутый на полшага → молнии с потолка бегут за тобой → крикун с толпой
func _boss5() -> void:
	_think = 1.8 if _angry() else 2.4
	match _move_i % 3:
		0:
			var rays := 6 if _angry() else 4
			var turn := randf() * TAU
			_series(2, 1.0, func(w):
				for k in rays:
					raid.strike_line(position, Vector3.FORWARD.rotated(Vector3.UP, turn + TAU * (k + w * 0.5) / rays), 12.0, 0.45, 0.9, _dmg, true))
		1: _series(8 if _angry() else 6, 0.4, func(_k):
			raid.strike_circle(raid.hero.position + raid.hero.velocity * 0.25, 1.1, 0.8, _dmg * 0.8, true))
		2: _help(["screamer", "goblin", "goblin", "orc"] if _angry() else ["screamer", "goblin", "goblin"])
	_move_i += 1


# БОСС 8 «САПЁР»: гранаты вокруг тебя → дорожка взрывов в твою сторону → подрывники
func _boss8(dir: Vector3) -> void:
	_think = 1.5 if _angry() else 2.2
	match _move_i % 3:
		0:
			raid.strike_circle(raid.hero.position, 1.5, 1.1, _dmg)
			for k in (6 if _angry() else 4):
				var p: Vector3 = raid.hero.position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(1.8, 3.6)
				raid.strike_circle(Vector3(clampf(p.x, -7.8, 7.8), 0, clampf(p.z, -raid.room.rows + 1.0, -0.8)), 1.4, 1.1 + k * 0.12, _dmg)
		1:
			var from := position
			for a in ([-0.35, 0.0, 0.35] if _angry() else [0.0]):
				for k in 7:                             # каждый следующий взрыв дальше и чуть позже: «бежит» к тебе
					var p: Vector3 = from + dir.rotated(Vector3.UP, a) * (1.8 + k * 1.5)
					if absf(p.x) < 8.2 and p.z < -0.3 and p.z > -raid.room.rows + 0.3:      # за стенами не взрываем
						raid.strike_circle(p, 1.0, 0.7 + k * 0.13, _dmg)
		2: _help(["bomber", "bomber", "bomber"] if _angry() else ["bomber", "bomber"])
	_move_i += 1


# БОСС 6 «ПРЕСС»: прыжок и ударная волна → плиты падают полосами, свободны три из семи → щитоносцы
func _boss6() -> void:
	_think = 1.4 if _angry() else 2.2
	match _move_i % 3:
		0:
			_combo = 1 if _angry() else 0
			_go_dash(LEAP)
		1:
			_think = 3.0
			_series(3 if _angry() else 2, 1.35, func(_k):
				var lanes := [-7.3, -4.87, -2.43, 0.0, 2.43, 4.87, 7.3]    # комната 17 м = 7 полос по 2.43 м, свободны три
				lanes.shuffle()
				for x in lanes.slice(0, 4):
					raid.strike_line(Vector3(x, 0, -0.2), Vector3.FORWARD, raid.room.rows - 0.4, 1.15, 1.2, _dmg, false))
		2: _help(["riot", "riot", "leaper"] if _angry() else ["riot", "orc", "goblin"])
	_move_i += 1


# БОСС 9 «МАТКА»: кладки, из которых через 2 с вылупляются зомби → спираль слизи в три струи → лужи и веер. Сама всегда оставляет след слизи
func _boss9() -> void:
	_think = 1.4 if _angry() else 2.0
	match _move_i % 3:
		0:
			for k in mini(5 if _angry() else 3, 10 - raid.zombies.size()):
				var p: Vector3 = raid.room.push_out(position + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 5.0 + randf()) * 2.4, 0.42)
				raid.hatch(["goblin", "leaper", "toxic"].pick_random(), p, 2.0)
		1: _series(26 if _angry() else 18, 0.12, func(k):
			for s in 3:
				raid.enemy_shot(position + Vector3(0, 0.98, 0), Vector3.FORWARD.rotated(Vector3.UP, k * 0.24 + s * TAU / 3.0), 4.6, _dmg * 0.5))
		2: _series(3, 0.5, func(_k):
			for a in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				raid.enemy_shot(position + Vector3(0, 0.98, 0), _to_hero().rotated(Vector3.UP, a), 6.0, _dmg * 0.5))
	_move_i += 1


# Кольцо из n плевков; waves — сколько колец подряд (второе повёрнуто на полшага — не встать в просвет)
func _ring(n: int, waves: int, fast: float) -> void:
	for w in waves:
		get_tree().create_timer(w * 0.45, false).timeout.connect(func():
			if not _dead:
				for k in n:
					raid.enemy_shot(position + Vector3(0, 0.75, 0), Vector3.FORWARD.rotated(Vector3.UP, TAU * (k + w * 0.5) / n), fast, _dmg * 0.6))


func _go_dash(time: float) -> void:
	_dash_left = time
	_dash_hit = false


# Удар вблизи: анимация из enemy.gd зовёт _hit_gate в нужный момент; «ворота» здесь — герой
func _attack_animation() -> void:
	Effects.play_sound("bite")
	var name_a := "bite" if kind == "goblin" or _walk_anim.begins_with("crawl") else "attack"
	_play(name_a, 0.1, 1.7)
	# ИЗМЕНЕНО 28.12.2026: у куба-заглушки анимации нет — удар через 0.4 с (как у средней анимации), куб клюёт вперёд
	var length := 0.9
	if _anim and _anim.has_animation(name_a):
		length = _anim.get_animation(name_a).length / _anim.speed_scale
	elif _model:
		var tw := _model.create_tween()
		tw.tween_property(_model, "rotation:x", -0.45, 0.15)
		tw.tween_property(_model, "rotation:x", 0.0, 0.25)
	get_tree().create_timer(minf(length * 0.4, 0.45), false).timeout.connect(_hit_gate)


func _hit_gate() -> void:
	if not _dead and position.distance_to(raid.hero.position) < body_r + 1.05:      # отбежал за время замаха — цел
		raid.hero.hurt(_dmg)


# ОТБРОСИТЬ (навык «Толчок»): отъезжает от героя, но сквозь стены не проходит. Крупных сдвинуть трудно
func shove(dir: Vector3, meters: float) -> void:
	position = raid.room.push_out(position + dir * meters * (0.4 / maxf(body_r, 0.4)) * (0.2 if is_boss else 1.0), _wall_r())


# Отдачи от стены здесь нет
func knock_back(_meters: float) -> void:
	pass



# ===============================================================
# «МОЗГ» ЗОМБИ НА СКЛАДЕ (ИЗМЕНЕНО 26.12.2026, 23:00, План 3, пункт 2). Работает, только если raid.ai_mode = true.
#   СОСТОЯНИЯ (ai_state) — как у охранника в стелс-игре:
#     "idle"   спит/стоит: почти не видит (4.5 м), слышит только близкий шум;
#     "patrol" бродит между точками около своего «дома» (_home);
#     "alert"  услышал шум — идёт к месту звука, там 4 с озирается, потом снова бродит;
#     "chase"  заметил героя — гонится (это старая логика вылазки ниже в _physics_process).
#              Потерял из виду на 6 с — идёт туда, где видел героя последний раз (alert).
#   ВИДИТ героя, если: ближе 1.8 м (почувствовал) ИЛИ [ближе 8 м, в конусе ±55° перед собой и ничто не загораживает].
# ===============================================================
var ai_state := "chase"
var _home := Vector3.ZERO           # вокруг чего бродит
var _goal := Vector3.ZERO           # куда идёт сейчас
var _wait := 0.0                    # стоит на месте ещё столько секунд
var _lost_t := 0.0                  # сколько секунд не видит героя в погоне
var _last_seen := Vector3.ZERO
var _stuck := 0.0
var _seen_t := 0.0                  # сколько секунд подряд видит героя (замечает не мгновенно)

const VIEW := 8.0
const VIEW_COS := 0.57              # cos 55°: половина угла обзора зомби

func ai_start(state: String) -> void:
	ai_state = state
	_home = position
	_goal = position
	_wait = randf_range(0.0, 2.5)
	_model.rotation.y = randf() * TAU


func _ai_tick(delta: float) -> bool:
	if is_boss and ai_state == "chase":
		return false
	var hero: Vector3 = raid.hero.position
	var sees := _sees_hero(hero)
	if ai_state == "chase":
		if sees:
			_lost_t = 0.0
			_last_seen = hero
		else:
			_lost_t += delta
			if _lost_t > 6.0:                       # потерял: идёт на последнее место, где видел
				_go_alert(_last_seen)
				return true
		return false                                # гонится: работает старая логика (путь по комнате, удары, приёмы)
	# ЗАМЕЧАЕТ не за один кадр: нужно видеть героя 0.35 с (в упор — сразу). Так можно проскочить мимо в спину или на краю зрения.
	_seen_t = _seen_t + delta if sees else maxf(_seen_t - delta, 0.0)
	if _seen_t > (0.0 if position.distance_to(hero) < 1.8 else 0.35):
		_spot()
		return false
	match ai_state:
		"idle":
			_play("idle", 0.3)
			_model.rotation.y += sin(_time * 0.4 + _flank * 5.0) * delta * 0.3    # чуть покачивается, «смотрит» по сторонам
		"patrol":
			if _wait > 0.0:
				_wait -= delta
				_play("idle", 0.3)
				if _wait <= 0.0:
					_goal = _pick_goal(_home, 7.0)
			elif _walk_to(_goal, 0.4, delta):
				_wait = randf_range(1.0, 3.5)
		"alert":
			if _wait > 0.0:                         # дошёл до места шума — озирается
				_wait -= delta
				_play("idle", 0.3)
				_model.rotation.y += delta * 1.6 * (1.0 if _flank > 0.0 else -1.0)
				if _wait <= 0.0:
					ai_state = "patrol"
					_home = position
			elif _walk_to(_goal, 0.75, delta):
				_wait = 4.0
	return true


# Видит ли героя прямо сейчас
func _sees_hero(hero: Vector3) -> bool:
	var to := Vector3(hero.x - position.x, 0, hero.z - position.z)
	var d := to.length()
	if d < 1.8:
		return true
	var far: float = VIEW * (0.55 if ai_state == "idle" else 1.0) * raid.view_k()   # спящий видит хуже; в темноте (тихо, без стрельбы) — тоже
	if d > far:
		return false
	var face := Vector3(sin(_model.rotation.y), 0, cos(_model.rotation.y))
	return face.dot(to / d) > VIEW_COS and raid.room.sees(position + Vector3(0, 0.5, 0), hero + Vector3(0, 0.5, 0))


# ЗАМЕТИЛ: кричит, бежит на героя, тревога растёт (raid.on_spotted)
func _spot() -> void:
	if ai_state == "chase":
		return
	ai_state = "chase"
	_lost_t = 0.0
	_last_seen = raid.hero.position
	raid.on_spotted(self)


# УСЛЫШАЛ шум в точке p. Спящий слышит в 2 раза хуже. Уже гонится — не отвлекается.
func hear(p: Vector3, r: float) -> void:
	if _dead or ai_state == "chase":
		return
	if position.distance_to(p) < r * (0.5 if ai_state == "idle" else 1.0):
		_go_alert(p + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)))


func _go_alert(p: Vector3) -> void:
	ai_state = "alert"
	_goal = raid.room.push_out(p, 0.4)
	_wait = 0.0
	_stuck = 0.0


# ИДТИ к точке p со скоростью k от обычной. Вернёт true, когда дошёл (или упёрся — тогда тоже «дошёл»).
#   По прямой, если плечи пролезают (room.fits); иначе — по «волне» пути, которую комната считает к ГЕРОЮ,
#   нам она не подходит, поэтому просто скользим вдоль препятствия (push_out), а застряли на 1.2 с — считаем, что пришли.
func _walk_to(p: Vector3, k: float, delta: float) -> bool:
	var to := Vector3(p.x - position.x, 0, p.z - position.z)
	if to.length() < 0.5:
		return true
	var step := to.normalized() * _pace() * k * delta
	var before := position
	position = raid.room.push_out(position + step, _wall_r())
	_stuck = _stuck + delta if position.distance_to(before) < step.length() * 0.3 else 0.0
	_look(to, delta)
	_animate_walk(_pace() * k * delta)
	if _stuck > 1.2:
		_stuck = 0.0
		return true
	return false


# Новая точка для прогулки: случайная свободная, до которой можно дойти по прямой
func _pick_goal(around: Vector3, r: float) -> Vector3:
	for i in 12:
		var q: Vector3 = raid.room.push_out(around + Vector3(randf_range(-r, r), 0, randf_range(-r, r)), 0.45)
		if not raid.room.blocked(q) and raid.room.fits(position, q):
			return q
	return around
