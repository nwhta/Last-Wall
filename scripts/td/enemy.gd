# enemy.gd
# ВРАГ. Идёт ПО ПРЯМОЙ к стене замка, у стены останавливается и ломает её.
#
# ИЗМЕНЕНО (18.12.2026, вечер): вместо одного «жука» — 4 ВИДА ВРАГОВ (таблица TYPES ниже):
#   goblin  — гоблин: базовый, быстрый, слабый. Иногда плюёт кислотой в башню.
#   cyclops — циклоп: толстый одноглазый тролль с дубиной. Медленный, крепкий, бьёт стену сильно.
#   golem   — каменный голем: МИНИ-БОСС. Очень медленный, очень живучий. При смерти РАССЫПАЕТСЯ на камни.
#   harpy   — гарпия: ЛЕТАЕТ. Её может достать ТОЛЬКО пулемёт Гатлинга (пушка, дробовик, огнемёт — нет).
#
# Модели — из blender_scripts/enemies.py. Код ищет части по ИМЕНАМ (Leg_L, Arm_R, Wing_L…)
# и сам их анимирует: ноги шагают, руки машут, крылья хлопают. Это «процедурная анимация» —
# без скелета и без записанных анимаций, просто синусы от времени.
extends Node3D
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")
const Blockers = preload("res://scripts/td/blockers.gd")   # ИЗМЕНЕНО 24.12, 20:00: машины/дома/бочки — не сквозь них   # ИЗМЕНЕНО 24.12, 00:25: пятно-тень

signal died(enemy)

const Effects = preload("res://scripts/td/effects.gd")

const MODELS := {
	"goblin": preload("res://assets/models/enemies/enm_goblin.glb"),
	"cyclops": preload("res://assets/models/enemies/enm_cyclops.glb"),
	"golem": preload("res://assets/models/enemies/enm_golem.glb"),
	"harpy": preload("res://assets/models/enemies/enm_harpy.glb"),
	"orc": preload("res://assets/models/enemies/enm_orc.glb"),            # ИЗМЕНЕНО (23:40)
	"catapult": preload("res://assets/models/enemies/enm_catapult.glb"),  # ИЗМЕНЕНО (23:40)
	"trebuchet": preload("res://assets/models/enemies/enm_trebuchet.glb"),  # ИЗМЕНЕНО (23:46)
}

# ИЗМЕНЕНО 23.12, 18:30 (Mixamo): НАСТОЯЩИЕ ЗОМБИ С АНИМАЦИЯМИ (Adobe Mixamo, бесплатно и для коммерции).
# Модели собирает blender_scripts/mixamo_build.py: упрощает до 4000 треугольников, текстуры 512 px,
# и кладёт внутрь анимации: walk, run, attack, bite, death, dying, idle, scream, crawl, crawl_run, standup.
# Двигаются они НЕ поворотом частей (как коробочные модели), а СКЕЛЕТОМ: AnimationPlayer проигрывает
# записанное движение актёра. Поэтому для них код ходьбы/удара/смерти свой (_skinned_*), а для
# летуна (harpy) остаётся старая коробочная модель — летающей анимации в паке нет.
const ZOMBIE_SCENES := {
	"parasite": preload("res://assets/models/zombies/zm_parasite.glb"),
	"skeleton": preload("res://assets/models/zombies/zm_skeleton.glb"),
}
const MIXAMO_H := 2.03            # рост модели Mixamo в метрах (измерен по AABB)
#   scene — какая модель;  h — рост в игре (м);  wide — во сколько раз толще;  walk — анимация шага;
#   walk_speed — сколько метров в секунду «проходит» анимация при росте 2.03 м (чтобы ноги не скользили);
#   tint — оттенок кожи/одежды (умножается на текстуру): так из 2 моделей получаем 6 разных врагов.
const SKIN := {
	"goblin":    {"scene": "skeleton", "h": 1.95, "wide": 0.95, "walk": "run",  "walk_speed": 3.0, "tint": Color(0.95, 1.0, 0.9)},
	"orc":       {"scene": "parasite", "h": 2.3,  "wide": 1.0,  "walk": "walk", "walk_speed": 0.85, "tint": Color(1, 1, 1)},
	"cyclops":   {"scene": "parasite", "h": 3.0,  "wide": 1.25, "walk": "walk", "walk_speed": 0.85, "tint": Color(0.8, 0.72, 0.68)},
	"golem":     {"scene": "skeleton", "h": 2.7,  "wide": 1.2,  "walk": "walk", "walk_speed": 0.85, "tint": Color(0.55, 0.62, 0.72)},
	"catapult":  {"scene": "skeleton", "h": 2.2,  "wide": 1.0,  "walk": "walk", "walk_speed": 0.85, "tint": Color(0.82, 1.0, 0.7)},
	"trebuchet": {"scene": "parasite", "h": 2.6,  "wide": 1.45, "walk": "walk", "walk_speed": 0.85, "tint": Color(0.78, 1.0, 0.62)},
}
const LOOP_ANIMS := ["walk", "run", "idle", "crawl", "crawl_run"]
static var _tint_cache := {}      # один материал на (вид, поверхность) — не плодим материалы на каждого зомби

# ТАБЛИЦА ВИДОВ. hp — множитель к базовому HP волны, speed — м/с, damage — урон стене за удар,
# attack — секунд между ударами, xp — множитель опыта, knock — насколько поддаётся отбросу (0 = никак),
# bar — показывать полоску HP над головой (для крупных), height — рост модели (для полоски и цифр),
# scale — во сколько раз увеличить модель (камера далеко — мелких врагов на телефоне плохо видно).
# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): враги стали зомби (модели — blender_scripts/zombies.py).
# Внутренние имена прежние, чтобы не ломать волны и карты:
#   goblin = БЕГУН, orc = ЗАРАЖЁННЫЙ, cyclops = ГРОМИЛА, golem = БРОНИРОВАННЫЙ,
#   harpy = ЛЕТУН, catapult = ПЛЕВУН (плюёт кислотой с 1/4 поля), trebuchet = РАЗДУТЫЙ (с 1/2 поля).
# Зомби — люди ростом 1.7–2.5 м, поэтому scale и height пересчитаны под новые модели.
const TYPES := {
	# ИЗМЕНЕНО 24.12, 03:30 (Никита: «ползущие медленнее, бегущие довольно быстрые, идущие помедленнее — между ними»):
	#   бегун 2.5 → 3.0 (на поле ≈1.95 м/с), заражённый-идущий 1.6 → 1.4 (≈0.91 м/с); ползуны — см. _skinned_variant.
	#   Итог по скорости: ползун ≈0.47 < плетётся ≈0.55 < идёт ≈0.91 < бежит ≈1.95 м/с.
	# ИЗМЕНЕНО 24.12, 20:20: бегун ещё быстрее — 3.0 → 3.9 м/с (с общим множителем ≈ 2.6 м/с на поле, было 1.6)
	# ИЗМЕНЕНО 24.12, 21:20 — БАЛАНС (Никита: «проработай баланс ХП, урона, бегунов, всех мобов»).
	#   Считали две вещи: урон по стене в секунду (damage / attack) и «HP за 1 опыт» (чем больше — тем
	#   невыгоднее убивать). Цель: чем опаснее монстр, тем больше он бьёт, а опыт честный (~27–35 HP за 1 опыт).
	#   Было → стало:
	#     громила:  бил 7.7/с — СЛАБЕЕ обычного заражённого (9.2/с). Теперь удар 30 раз в 2.2 с = 13.6/с; опыт 4 → 5.
	#     бронированный: 49 HP за опыт — убивать было невыгодно. Опыт 10 → 14 (35 HP за опыт).
	#     летун:    2 урона/с — почти безвредный. Теперь 6 раз в 1.5 с = 4/с (стая летунов уже заметна).
	#     плевун:   17 HP за опыт — слишком щедро. Опыт 4 → 3 (23 HP за опыт: он опасен издалека, поэтому чуть щедрее).
	#     бегун:    5 урона/с, 27 HP — уже честный: быстрый, но хрупкий (1 выстрел пушки). Без изменений.
	# ИЗМЕНЕНО 25.12, 20:30 (План 1, пункт 7; Никита: «бегуны +20 %»): скорость 3.9 → 4.68 (на поле 2.57 → 3.09 м/с).
	#   Быстрее бежит = меньше секунд под огнём, до стены добегает больше бегунов. Поэтому урон 5 → 3.5, опыт 1 → 1.2.
	#   Числа подобраны ботом: ~50 боёв по 5 волн на вариант. Урон 4 из плана давал стене +33 % урона к 5-й волне —
	#   слишком резко; с 3.5 (и интервалом 1.0 с на волнах 1–3, см. game.gd) выходит около +11 %.
	#   Упреждение пушке не нужно: снаряд каждый кадр доворачивает к цели (shot.gd), а рельсотрон бьёт мгновенно.
	"goblin":  {"hp": 1.0, "speed": 4.68, "damage": 3.5, "attack": 1.0, "xp": 1.2, "knock": 1.0, "bar": false, "height": 2.0, "flying": false, "scale": 1.2},
	# ИЗМЕНЕНО 25.12, 00:30 (Никита: «зомби, которые переваливаются, идут очень медленно — в 2 раза быстрее»):
	#   громила (cyclops), бронированный (golem), плевун (catapult), раздутый (trebuchet) — скорость ×2.
	"cyclops": {"hp": 6.0, "speed": 1.7, "damage": 30.0, "attack": 2.2, "xp": 5.0, "knock": 0.3, "bar": true, "height": 3.2, "flying": false, "scale": 1.3},
	"golem":   {"hp": 18.0, "speed": 1.3, "damage": 35.0, "attack": 2.2, "xp": 14.0, "knock": 0.0, "bar": true, "height": 3.1, "flying": false, "scale": 1.6},
	"harpy":   {"hp": 0.6, "speed": 3.2, "damage": 6.0, "attack": 1.5, "xp": 1.0, "knock": 0.0, "bar": false, "height": 0.8, "flying": true, "scale": 1.5},
	# ИЗМЕНЕНО (решение Никиты 23:40): ОРК — крепче гоблина (×3 HP), медленнее, бьёт топором сильнее
	"orc":     {"hp": 2.0, "speed": 1.15, "damage": 12.0, "attack": 1.3, "xp": 1.7, "knock": 0.6, "bar": true, "height": 2.5, "flying": false, "scale": 1.45},
	# ИЗМЕНЕНО 27.12.2026, 15:30: заражённый (orc) — теперь основная ТОЛПА: слабее поодиночке (HP 3.0 → 2.0), медленнее (1.4 → 1.15), опыта меньше (2.5 → 1.7), зато их много.
	# ИЗМЕНЕНО (23:40): КАТАПУЛЬТА — гоблины подкатывают её на дистанцию, ставят и стреляют валунами
	# по стене/башням. damage — урон валуна, attack — секунд между выстрелами. У стены не стоит.
	"catapult": {"hp": 2.5, "speed": 2.0, "damage": 30.0, "attack": 6.0, "xp": 3.0, "knock": 0.0, "bar": true, "height": 2.5, "flying": false, "scale": 1.4},  # ИЗМЕНЕНО 22.12, 04:05 (Никита: «слишком много HP»): hp 5.0 → 2.5
	# ИЗМЕНЕНО (решение Никиты 23:46): ТРЕБУШЕТ — встаёт сразу у края леса, ДОЛГО собирается
	# (TREBUCHET_SETUP сек — успей разбить!), потом кидает огромный камень на 300 урона.
	"trebuchet": {"hp": 10.0, "speed": 1.4, "damage": 100.0, "attack": 15.0, "xp": 8.0, "knock": 0.0, "bar": true, "height": 3.0, "flying": false, "scale": 1.4},  # ИЗМЕНЕНО 22.12, 06:05 (Никита): урон 300 → 100
}

# ИЗМЕНЕНО (решение Никиты 23:46): катапульта стреляет с 30% поля (40 м × 0.3 = 12 м от стены)
const SIEGE_DISTANCE := 12.0
# ИЗМЕНЕНО (23:46): требушет встаёт, проехав TREBUCHET_ROLL м от края леса; сборка — TREBUCHET_SETUP сек
const TREBUCHET_ROLL := 3.0
const TREBUCHET_SETUP := 12.0
var _start_z := 0.0
var _sieging := false       # стоит на месте и стреляет
var _crew: Array = []       # гоблины, которые катят катапульту
const FLY_HEIGHT := 8.0     # ИЗМЕНЕНО 22.12, 05:20: было 3.6 — гарпии летят ВЫСОКО, иначе зенитка (стволы 30°…90°) не могла бы по ним стрелять
# ИЗМЕНЕНО (решения Никиты 21:20–21:21): ГАРПИИ — БОМБАРДИРОВЩИКИ БАШЕН.
# Гарпия несёт в когтях чугунное ядро. Выбирает случайную башню и летит к ней, НЕ останавливаясь:
# чуть не долетев (BOMB_LEAD метров), бросает ядро — оно падает на башню (BOMB_DAMAGE) —
# и летит ДАЛЬШЕ: над замком, с отклонением вбок, вверх — и исчезает за краем экрана.
# Назад не разворачивается. Если башен нет — клюёт стену HARPY_ATTACKS раз и тоже улетает вперёд.
const HARPY_ATTACKS := 3
const BOMB_DAMAGE := 25.0
const BOMB_HEIGHT := 9.0        # ИЗМЕНЕНО 05:20: было 5.2 — перед броском поднимается выше полёта
const BOMB_LEAD := 0.6          # ИЗМЕНЕНО (23:40): бросает, как только оказалась над стеной (ядро чуть летит вперёд)
const ESCAPE_Z := 16.0          # пролетела сюда (за стену, за камеру) — исчезает
var _dropped := false
var _escape_x := 0.0
var _attacks_done := 0
var _target_tower = null        # над какой башней висим
var _bomb: Sprite3D             # ИЗМЕНЕНО 25.12, 19:30: кислотный пузырь (был шар)  # ядро в когтях (прячем, когда бросили)

# --- Параметры (их задаёт game.gd при создании) ---
var kind: String = "goblin"
var max_hp: float = 30.0
var hp: float = 30.0
var speed: float = 2.5          # метров в секунду
var gate_damage: float = 5.0    # урон воротам за один удар
var gate                        # ворота, которые ломаем (скрипт gate.gd)
var stop_z: float = 2.5         # Z, где враг упирается в стену (задаёт game.gd)
var progress: float = 0.0       # сколько метров прошёл (башни бьют того, кто прошёл больше всех)
var world: Node3D               # куда добавлять эффекты
var slow_mult: float = 1.0      # замедление (1 = нормально)
var sticky_t := 0.0             # ИЗМЕНЕНО 24.12, 01:20: сколько ещё секунд вязнет в напалме (−40% скорости)
var flying := false             # ИЗМЕНЕНО: летающий — по нему стреляет только пулемёт
var xp_mult := 1.0              # ИЗМЕНЕНО: крупные враги дают больше опыта
var terrain_mult := 1.0         # ИЗМЕНЕНО (20:05): снег на карте замедляет наземных (0.8 = −20%)
var target_x = null             # ИЗМЕНЕНО: карта с пещерой — враг выходит из центра и уходит к этому x

# --- Редкий плевок гоблина в башню ---
const SPIT_RANGE := 5.0
const SPIT_CHANCE := 0.04
const SPIT_DAMAGE := 15.0

var _type: Dictionary
var _model: Node3D
var _anim: AnimationPlayer = null   # ИЗМЕНЕНО 23.12, 18:30 (Mixamo): у зомби Mixamo — проигрыватель анимаций, у коробочных — null
var _skel: Skeleton3D = null
var _anim_now := ""
var _intro_t := 0.0          # ===============================================================
# ИЗМЕНЕНО 27.12.2026, 19:50 (ЗАДАНИЕ 13 ChatGPT): ИГРУШЕЧНЫЕ ЗОМБИ.
#   Модель Mixamo остаётся (невидимой): её анимации задают ритм — когда зомби бьёт, падает, встаёт, умирает.
#   Видна картинка из полосы шагов (4 кадра, assets/models/zombies_toy/zt_<вид>_<вариант>.png):
#     • кадр шага — по пройденному пути: идёт быстрее — ноги мелькают чаще, стоит — стоит;
#     • удар/укус — «бросок»: картинка шире и ниже;
#     • упал (спотыкается) или умер — картинка «ложится» (сплющивается по высоте), потом растворяется;
#     • ползун — ниже ростом; попадание — белая вспышка (та же, что была у модели).
#   Вариант 0/1/2 — без ран / дыра в животе и ожог / укус, бинт и швы (нарисованы на кадрах заранее).
# ===============================================================
const TOY_KINDS := {"orc": "infected", "goblin": "runner", "cyclops": "brute", "golem": "armored",
	"catapult": "spitter", "trebuchet": "brute", "harpy": "flyer"}
const TOY_FIG := {"flyer": 0.72}       # какую долю кадра по высоте занимает фигура (у остальных ~0.906)
const TOY_SHADER := preload("res://scripts/td/toy_zombie.gdshader")
static var _toy_mats := {}
var _toy: MeshInstance3D = null
var _toy_wide := 1.0                   # во сколько раз _model толще по ширине (картинку не растягиваем — делим)
var _toy_prev := Vector3.ZERO
var _toy_phase := 0.0
var _toy_dead_t := 0.0
var _toy_sy := 1.0
# ИЗМЕНЕНО 27.12.2026, 23:59 (Никита: «зомби — МОДЕЛИ, а не нарисованные»): 3D-игрушка с ногами и руками (toy_char.gd).
#   Если модель вида есть (assets/models/chars/zombie_<вид>.glb) — ставим её; картинка-спрайт — только запасной вариант.
const ToyChar = preload("res://scripts/td/toy_char.gd")
var _tchar: Node3D = null
var _tchar_yaw := 0.0
var _tchar_attack_was := false
var toy_model := ""          # ИЗМЕНЕНО 28.12.2026: своя модель (например, у босса вылазки boss_foreman) — если пусто, по виду зомби


func _toy_build(cfg: Dictionary) -> bool:
	if not Style.TOY:          # ИЗМЕНЕНО 28.12.2026: реалистичный стиль — зомби Mixamo с ранами на костях
		return false
	if not TOY_KINDS.has(kind):
		return false
	var look: String = TOY_KINDS[kind]
	var model_name := toy_model if toy_model != "" and ToyChar.exists(toy_model) else "zombie_" + look
	if ToyChar.exists(model_name):
		for mi in _model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visible = false       # модель Mixamo не рисуем — только её анимации задают ритм
		var hgt: float = MIXAMO_H if SKIN.has(kind) else 2.0 / maxf(_model.scale.y, 0.01)
		_tchar = ToyChar.make(model_name, hgt)
		_tchar.rotation.y = PI                           # у модели Mixamo «вперёд» — +Z, у нашей игрушки — −Z
		var holder := Node3D.new()
		holder.name = "ToyHolder"
		_toy_wide = float(cfg.get("wide", 1.0))
		holder.scale = Vector3(1.0 / _toy_wide, 1.0, 1.0 / _toy_wide)   # _model толще — модель не растягиваем
		_model.add_child(holder)
		holder.add_child(_tchar)
		if kind == "trebuchet" and toy_model == "":
			_tchar.tint(Color(0.7, 1.0, 0.55))           # «раздутый» — тот же громила, но кислотно-зелёный
		_toy_prev = global_position
		_tchar_yaw = global_rotation.y
		return true
	var variant := 0 if randf() < 0.32 else (1 if randf() < 0.5 else 2)
	if look == "flyer":
		variant = 0
	var path := "res://assets/models/zombies_toy/zt_%s_%d.png" % [look, variant]
	if not ResourceLoader.exists(path):
		return false
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visible = false       # модель Mixamo не рисуем — только её анимации
	var key := "%s_%d" % [look, variant]
	if not _toy_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = TOY_SHADER
		m.set_shader_parameter("atlas", load(path))
		_toy_mats[key] = m
	var h: float = MIXAMO_H / float(TOY_FIG.get(look, 0.906))   # в единицах _model (он уже ×рост/2.03)
	if not SKIN.has(kind):                                     # летун — старая «коробочная» модель со своим масштабом
		h = 2.4 / float(TOY_FIG.get(look, 0.906)) / maxf(_model.scale.y, 0.01)
	var q := QuadMesh.new()
	q.size = Vector2(h, h)                                     # кадр квадратный
	q.center_offset = Vector3(0, h / 2.0, 0)
	_toy = MeshInstance3D.new()
	_toy.mesh = q
	_toy.material_override = _toy_mats[key]
	_toy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_toy_wide = float(cfg.get("wide", 1.0))
	_toy.scale = Vector3(1.0 / _toy_wide, 1.0, 1.0 / _toy_wide)
	_model.add_child(_toy)
	_toy.set_instance_shader_parameter("flip", 1.0 if randf() < 0.5 else 0.0)
	_toy_prev = global_position
	_toy_phase = randf() * 4.0
	return true


# ИЗМЕНЕНО 27.12.2026, 23:59: кадр 3D-игрушки — шаг по пройденному пути, наклон, удар, падение, ползание, вспышка.
func _tchar_tick(delta: float) -> void:
	var p := global_position
	var moved := Vector2(p.x - _toy_prev.x, p.z - _toy_prev.z).length()
	_toy_prev = p
	var yaw := _model.global_rotation.y
	var turn := wrapf(yaw - _tchar_yaw, -PI, PI) / maxf(delta, 0.0001)
	_tchar_yaw = yaw
	if flying:
		moved += delta * 1.6                                   # крылья (руки летуна) машут всегда
	_tchar.tick(moved, turn, delta)
	var anim := String(_anim.current_animation) if _anim else ""
	var atk := anim in ["attack", "bite"]
	if atk and not _tchar_attack_was:
		_tchar.attack()                                        # начало удара — руки рывком вперёд
	_tchar_attack_was = atk
	# лежит/ползёт: вся модель заваливается вперёд вокруг ступней (поворот −X = лицом вниз к −Z)
	var down := 0.0
	if anim in ["dying", "death"]:
		down = 1.35                                            # споткнулся и упал
	elif _walk_anim.begins_with("crawl"):
		down = 1.15                                            # ползёт на животе
	var hold: Node3D = _tchar.get_parent()
	hold.rotation.x = lerpf(hold.rotation.x, -down, minf(delta * 8.0, 1.0))
	var fl: Color = _overlay.albedo_color if _overlay else Color(0, 0, 0, 0)
	_tchar.flash(fl.a * (0.45 if fl.r > 0.9 and fl.g > 0.9 else 0.3), Color(fl.r, fl.g, fl.b))   # ИЗМЕНЕНО: на 3D-модели вспышка заметнее — приглушаем


func _toy_tick(delta: float) -> void:
	if _tchar:
		_tchar_tick(delta)
		return
	var p := global_position
	var moved := Vector2(p.x - _toy_prev.x, p.z - _toy_prev.z).length()
	_toy_prev = p
	_toy_phase += moved * 2.4                                  # ~0.4 м на кадр — как шаг человека
	if flying:
		_toy_phase += delta * 9.0                              # крылья машут всегда
	_toy.set_instance_shader_parameter("frame", float(int(_toy_phase) % 4))
	var anim := String(_anim.current_animation) if _anim else ""
	var sx := 1.0
	var target_sy := 1.0
	if _dead:
		_toy_dead_t += delta
		target_sy = 0.3                                        # лёг
		if _toy_dead_t > CORPSE_TIME * 0.6:
			_toy.set_instance_shader_parameter("fade", clampf(1.0 - (_toy_dead_t - CORPSE_TIME * 0.6) / 1.2, 0.0, 1.0))
	elif anim in ["dying", "death"]:
		target_sy = 0.32                                       # споткнулся и упал
	elif _walk_anim.begins_with("crawl"):
		target_sy = 0.55                                       # ползёт — низкий
	elif anim in ["attack", "bite"] and _anim.current_animation_length > 0.0:
		var k := sin(PI * clampf(_anim.current_animation_position / _anim.current_animation_length, 0.0, 1.0))
		sx = 1.0 + 0.14 * k                                    # бросок: шире и ниже
		target_sy = 1.0 - 0.12 * k
	if _flinch_t > 0.0:
		target_sy *= 0.92
	_toy_sy = lerpf(_toy_sy, target_sy, minf(delta * 10.0, 1.0))
	_toy.scale = Vector3(sx / _toy_wide, _toy_sy, 1.0 / _toy_wide)
	# вспышка попадания — из старого «наложения» модели (его анимирует take_damage); «раздутый» — кислотно-зелёный
	var fl: Color = _overlay.albedo_color if _overlay else Color(0, 0, 0, 0)
	if fl.r > 0.9 and fl.g > 0.9 and fl.b > 0.9:
		fl.a *= 0.55                                           # белая вспышка попадания на картинке ярче — приглушаем
	else:
		fl.a = minf(fl.a * 1.8, 0.5)                           # оттенок вида (вылазка: бомбер, токсик, боссы) — наоборот, заметнее
	if kind == "trebuchet" and fl.a < 0.18:
		fl = Color(0.55, 0.95, 0.3, 0.22)
	_toy.set_instance_shader_parameter("flash", fl)


# ИЗМЕНЕНО 27.12.2026, 18:20 (Никита: «раны, отсутствие органов на животе, кусали»; картинки — ЗАДАНИЕ 11 ChatGPT).
# РАНЫ НА ЗОМБИ. Каждому при появлении — 0, 1 или 2 случайные раны: дыра в животе, укус, царапины, швы,
#   торчащая кость, ожог, бинт. Рана — маленькая плоская картинка, «пришитая» к кости скелета (BoneAttachment3D):
#   зомби идёт, качается, падает — рана двигается вместе с телом.
#   Почему не настоящая наклейка (Decal): в нашем режиме графики (Compatibility, для слабых телефонов) их нет.
#   Цена: одна плоскость = одна команда рисования. Поэтому ран не больше 2, а у трети зомби их нет вовсе.
# Места: [кость, сдвиг от кости В СМ СКЕЛЕТА (скелет Mixamo в сантиметрах), размер, какие раны сюда подходят]
#   У кости Mixamo ось +Z смотрит вперёд (из живота), +Y — вверх по телу.
const WOUND_SPOTS := [
	["mixamorig_Spine", Vector3(0, 2, 22), 40.0, ["belly", "stitches", "burn", "bite"]],
	["mixamorig_Spine2", Vector3(-8, 4, 21), 30.0, ["bite", "scratch", "stitches", "bandage", "burn"]],
	["mixamorig_LeftArm", Vector3(0, 14, 9), 22.0, ["bite", "bandage", "bone", "scratch"]],
	["mixamorig_RightArm", Vector3(0, 14, 9), 22.0, ["bite", "bandage", "bone", "scratch"]],
	["mixamorig_LeftUpLeg", Vector3(0, 18, 13), 26.0, ["scratch", "bite", "bandage", "bone"]],
]
static var _wound_mats := {}


func _add_wounds() -> void:
	if _skel == null:
		return
	var n := 0
	var roll := randf()
	if roll < 0.45:
		n = 1
	elif roll < 0.68:
		n = 2
	var spots := WOUND_SPOTS.duplicate()
	spots.shuffle()
	for i in n:
		var spot: Array = spots[i]
		if _skel.find_bone(spot[0]) < 0:
			continue
		var att := BoneAttachment3D.new()
		att.bone_name = spot[0]
		_skel.add_child(att)
		var kinds: Array = spot[3]
		var wound: String = kinds[randi() % kinds.size()]
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE * spot[2] * randf_range(0.85, 1.15)
		q.mesh = qm
		q.material_override = _wound_mat(wound)
		q.position = spot[1]
		q.rotation.z = randf_range(-0.6, 0.6)          # каждая рана повёрнута по-своему
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		att.add_child(q)


# Материал раны — общий для всех зомби (один на картинку): картинка с прозрачностью, без бликов
static func _wound_mat(wound: String) -> StandardMaterial3D:
	if _wound_mats.has(wound):
		return _wound_mats[wound]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/wounds/wound_%s.png" % wound)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.roughness = 0.8
	_wound_mats[wound] = m
	return m


# ИЗМЕНЕНО 23.12, 18:45 (Mixamo, Никита: «расставь все анимации»): сколько ещё секунд длится «появление» (встаёт / кричит)
var _walk_anim := ""         # какой анимацией идёт: walk, run, crawl или crawl_run
var _parts := {}                # имя части → узел (Leg_L, Arm_R, Wing_L…)
var _meshes: Array[MeshInstance3D] = []
var _overlay: StandardMaterial3D  # ИЗМЕНЕНО: полупрозрачная «плёнка» поверх модели для вспышек/эффектов
var _at_gate := false
var _dead := false
var _attack_timer := 0.0
var _spit_timer := 1.0
var _time := 0.0
var _stun_timer := 0.0
var _shock_timer := 0.0
var _burn_timer := 0.0
var _burn_dps := 0.0
var _burn_tick := 0.0
var _bar_fill: QuadMesh
var _bar_root: Node3D      # ИЗМЕНЕНО 04:15
const BAR_WIDTH := 2.0
const STUN_COLOR := Color(1.0, 1.0, 0.5, 0.45)
const SHOCK_COLOR := Color(0.35, 0.7, 1.0, 0.4)
const NO_COLOR := Color(1, 1, 1, 0.0)


func _ready() -> void:
	# Враг идёт к +Z (к стене). «Перед» модели смотрит в -Z → разворот на 180°.
	rotation.y = PI
	add_to_group("enemies")
	_type = TYPES[kind]
	flying = _type.flying
	xp_mult = _type.xp
	_time = randf() * 10.0   # чтобы враги шагали не синхронно
	_attack_timer = randf() * 0.5
	_build_body()
	# ИЗМЕНЕНО 22.12, 05:50 (решение Никиты): полоски HP над врагами НЕ показываем —
	# вместо них видно цифры урона (каждое попадание, цвет = какая башня попала).
	# if _type.bar:
	# 	_build_hp_bar()
	if kind == "harpy":
		_build_bomb()
		_pick_tower()
	if kind in ["catapult", "trebuchet"]:
		# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): плевун и раздутый — пешие зомби, толкачей (_build_crew) больше нет
		_start_z = position.z


# Загружаем модель и находим части по именам. Каждой части даём общий overlay-материал:
# он рисуется ПОВЕРХ обычного (material_overlay), поэтому можно «подсветить» всего врага сразу.
# ИЗМЕНЕНО 28.12.2026: подписи кубов-заглушек (Style.PLACEHOLDER) — кто это будет в готовой игре
const CUBE_NAMES := {"orc": "Заражённый\n(медленный)", "goblin": "Бегун", "cyclops": "Громила\n(кидает камни)",
	"golem": "Зомби-солдат\nв броне", "catapult": "Плевун", "trebuchet": "Раздутый\n(лопается кислотой)", "harpy": "Летун"}
const CUBE_COLORS := {"orc": Color(0.45, 0.55, 0.35), "goblin": Color(0.75, 0.7, 0.3), "cyclops": Color(0.55, 0.35, 0.3),
	"golem": Color(0.3, 0.35, 0.3), "catapult": Color(0.4, 0.7, 0.25), "trebuchet": Color(0.55, 0.8, 0.3), "harpy": Color(0.5, 0.4, 0.6)}
var cube_name := ""        # подпись извне (вылазка ставит свою: «Щитовик», «БОСС: Химик»…)
var cube_color := Color(0, 0, 0, 0)


func _build_cube() -> void:
	_model = Node3D.new()
	add_child(_model)
	var h: float = float(SKIN[kind].h) if SKIN.has(kind) else float(_type.height)
	var w: float = h * 0.36 * (float(SKIN[kind].wide) if SKIN.has(kind) else 1.0)
	var col: Color = cube_color if cube_color.a > 0.0 else CUBE_COLORS.get(kind, Color(0.5, 0.5, 0.5))
	_model.add_child(Style.cube(h, w, col, cube_name if cube_name != "" else CUBE_NAMES.get(kind, kind)))


# ИЗМЕНЕНО 28.12.2026, 21:15: кубы или модели? В бою решает Style.PLACEHOLDER_BATTLE. Вылазка (raid_zombie.gd наследует
#   этот файл) переопределяет функцию и смотрит на общий Style.PLACEHOLDER — так бой и вылазку можно включать по отдельности.
func _use_cube() -> bool:
	return Style.PLACEHOLDER_BATTLE

func _build_body() -> void:
	if _use_cube():
		_build_cube()
	elif SKIN.has(kind):
		_build_skinned()
	else:
		_model = MODELS[kind].instantiate()
		_model.scale = Vector3.ONE * _type.scale
		add_child(_model)
		if kind == "harpy":
			_toy_build({"wide": 1.0})          # ИЗМЕНЕНО 27.12.2026: летун — тоже картинка (машет крыльями)
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = NO_COLOR
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.material_overlay = _overlay
		_meshes.append(mesh)
		_parts[String(mesh.name)] = mesh
		mesh.set_meta("rest_rot", mesh.rotation)   # запомним исходный поворот части
	if flying:
		position.y = FLY_HEIGHT


# ИЗМЕНЕНО 23.12, 18:30 (Mixamo): ЗОМБИ MIXAMO.
# _model — пустой «держатель» (на нём работают старые наклоны, отбрасывание, раздувание),
# внутри — сама модель, повёрнутая на 180°: у Mixamo лицо смотрит в +Z, а у наших моделей — в −Z.
# Размер: рост h / 2.03 м, по ширине ещё × wide. Анимации ходьбы и стойки — по кругу (loop).
func _build_skinned() -> void:
	var cfg: Dictionary = SKIN[kind]
	_model = Node3D.new()
	var k: float = cfg.h / MIXAMO_H
	_model.scale = Vector3(k * cfg.wide, k, k * cfg.wide)
	add_child(_model)
	var body: Node3D = ZOMBIE_SCENES[cfg.scene].instantiate()
	body.rotation.y = PI
	_model.add_child(body)
	_anim = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skel = body.find_child("Skeleton3D", true, false) as Skeleton3D
	for anim_name in LOOP_ANIMS:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_strip_root_motion(_anim)   # ИЗМЕНЕНО (23.12 18:20): убираем «отскок назад» в конце каждого цикла шага
	# ИЗМЕНЕНО 28.12.2026: анимацию двигаем сами (см. _process) — дальние зомби обновляются реже
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# оттенок: копия материала с другим цветом, общая для всех зомби этого вида
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for i in mesh.mesh.get_surface_count():
			var key := "%s/%s/%d" % [kind, mesh.name, i]
			if not _tint_cache.has(key):
				var src := mesh.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as StandardMaterial3D
				m.albedo_color = src.albedo_color * cfg.tint
				_tint_cache[key] = m
			mesh.set_surface_override_material(i, _tint_cache[key])
	# ИЗМЕНЕНО 24.12, 00:25 (Никита: «тени, не нагружая телефон»): у зомби НЕТ настоящей тени от солнца —
	#   с анимированным скелетом её считать дороже всего, а зомби на поле десятки. Вместо неё — пятно-тень
	#   под ногами (BlobShadow): один плоский круг, рисуется почти бесплатно и есть даже на «Низкой» графике.
	for node in body.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blob_d: float = cfg.h * 0.42 * cfg.wide
	add_child(BlobShadow.make(Vector2(blob_d, blob_d), 0.55))
	_walk_anim = cfg.walk
	if not _toy_build(cfg):           # ИЗМЕНЕНО 27.12.2026: игрушечный зомби-картинка (раны уже нарисованы на кадрах)
		_add_wounds()                 # раны на костях — только для старой модели (ЗАДАНИЕ 11)
	_skinned_variant()
	_play(_walk_anim)
	_anim.seek(randf() * 1.5, true)   # все идут не в ногу — иначе толпа шагает как строй
	_skinned_intro()


# ИЗМЕНЕНО 23.12, 18:45 (Mixamo, Никита: «расставь все анимации»):
# РАЗНЫЕ ЗОМБИ ИЗ ОДНОЙ МОДЕЛИ. Часть заражённых без ног — ПОЛЗУТ (crawl): медленнее и ниже,
# в них труднее попасть сверху. Часть бегунов ползут БЫСТРО на четвереньках (crawl_run).
# Скорость меняем здесь же, чтобы ползун правда был медленнее (speed задаёт game.gd при спавне,
# поэтому множитель применяем отложенно — call_deferred, после того как game.gd его выставил).
# ИЗМЕНЕНО 24.12, 03:05 (Никита: «нужны разные зомби: медленные, которые падают, плетутся, ползут»):
# ПОВАДКИ ЗОМБИ. Каждому при появлении — случайная повадка (одна модель, но ведут себя по-разному):
#   normal   — обычный шаг / бег;
#   crawl    — ползёт (нет ног): медленно, низко — по нему труднее попасть дробью «поверх голов»;
#   shamble  — ПЛЕТЁТСЯ: тот же шаг, но в 0.6 скорости и шатается из стороны в сторону;
#   stumble  — СПОТЫКАЕТСЯ: идёт, раз в 4–9 с падает лицом вниз, лежит и встаёт (dying → standup);
# Скорость передвижения меняем через set_deferred: её задаёт game.gd сразу после создания зомби.
# Распределение: заражённые (orc) — 18 % ползут, 20 % плетутся, 17 % спотыкаются, остальные обычные;
#   бегуны (goblin) — 15 % ползут быстро, 15 % спотыкаются на бегу; громилы и бронированные — 30 % плетутся.
var _habit := "normal"
var _shamble_phase := randf() * TAU
var _fall_timer := 0.0

func _skinned_variant() -> void:
	var roll := randf()
	match kind:
		"orc":
			if roll < 0.18:
				_habit = "crawl"
			elif roll < 0.38:
				_habit = "shamble"
			# ИЗМЕНЕНО 29.12.2026 (Никита: «зомби, если по ним никто не стреляет, почему-то падают»): это была привычка
			#   «спотыкающийся» — раз в 3–9 с падал с анимацией смерти и вставал, выглядело как смерть без причины. Убрана.
		"goblin":
			if roll < 0.15:
				_habit = "crawl"
		"cyclops", "golem":
			if roll < 0.30:
				_habit = "shamble"
	match _habit:
		"crawl":
			# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «ползунам −20 % скорости и больше HP; иногда почему-то ползёт быстро»).
			#   Почему ползли быстро: ползуны-«бегуны» получали другую анимацию (crawl_run) и 1.8 м/с — вчетверо быстрее обычных.
			#   Теперь все ползуны одинаково медленные (≈ 0.32 м/с), а HP у них в 1.7 раза больше.
			_walk_anim = "crawl"
			set_deferred("speed", 0.32)
			max_hp *= 1.7
			hp = max_hp   # ИЗМЕНЕНО 24.12, 01:25: ползуны ещё −15% (было 0.68 / 0.52).
			# ИЗМЕНЕНО 24.12, 03:30: ползуны на 20% медленнее (было 0.85 / 0.65)
		"shamble":
			set_deferred("speed", speed * 0.6)
		"stumble":
			_fall_timer = randf_range(3.0, 7.0)


# Падение «спотыкающегося»: проигрываем «dying» (падает), на 80 % его длины переключаемся на «standup»
# (встаёт). Всё это время _intro_t > 0 — зомби не двигается (_physics_process выходит раньше).
func _stumble_fall() -> void:
	if _anim == null or not _anim.has_animation("dying") or not _anim.has_animation("standup"):
		return
	var fall_len: float = _anim.get_animation("dying").length * 0.8 / 1.5
	var up_len: float = _anim.get_animation("standup").length / 1.4
	_play("dying", 0.15, 1.5)
	_intro_t = fall_len + up_len + 0.4                 # +0.4 с полежать
	get_tree().create_timer(fall_len + 0.4, false).timeout.connect(func():
		if not _dead and is_inside_tree():
			_play("standup", 0.2, 1.4))
	_fall_timer = randf_range(4.0, 9.0)


# ПОЯВЛЕНИЕ. Треть простых зомби поднимается с земли (standup) — будто лежали среди машин.
# Громила и бронированный при появлении КРИЧАТ (scream) — это их «объявление» на поле.
# Пока идёт появление (_intro_t), зомби стоит на месте.
func _skinned_intro() -> void:
	var intro := ""
	if kind in ["orc", "goblin"] and _walk_anim in ["walk", "run"] and randf() < 0.33:
		intro = "standup"
	elif kind in ["cyclops", "golem"]:
		intro = "scream"
	if intro == "" or not _anim.has_animation(intro):
		return
	_play(intro, 0.0, 1.3 if intro == "standup" else 1.0)
	_intro_t = _anim.get_animation(intro).length / _anim.speed_scale


# Включить анимацию плавно (0.2 с смешивания с предыдущей), если она ещё не играет.
func _play(anim_name: String, blend: float = 0.2, speed: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	if _anim_now != anim_name:
		_anim.play(anim_name, blend)
		_anim_now = anim_name
	_anim.speed_scale = speed


func _part(part_name: String) -> Node3D:
	return _parts.get(part_name)


# ИЗМЕНЕНО 28.12.2026 (Никита: «зависоны — делай пункт 3»): ЭКОНОМИЯ НА АНИМАЦИИ ДАЛЬНИХ ЗОМБИ.
#   Самое дорогое у зомби Mixamo для процессора — каждый кадр считать позу скелета (~50 костей) и пересчитать
#   под неё сетку. Близкий зомби крупный — ему нужны все кадры. Дальний мелкий — глаз не отличит 60 и 15 поз
#   в секунду. Поэтому AnimationPlayer переведён в «ручной» режим, и раз в кадр мы решаем, пора ли его двигать:
#     ближе 36 м от камеры (у стены, где они бьют) — каждый кадр;  36–48 м — 30 раз в секунду;
#     дальше 48 м (дальняя половина поля) — 15 раз в секунду;  (камера боя висит на высоте 27 м: до стены ~30 м, до края поля ~57 м)
#     за краем экрана — 5 раз в секунду (его не видно, но позу держим живой).
#   Время не теряется: копим delta и отдаём всё накопленное сразу (advance) — шаги не замедляются.
#   Расстояние меряем не каждый кадр, а раз в 0.3 с (это тоже экономия).
var _anim_acc := 0.0
var _anim_step := 0.0
var _anim_check := 0.0

func _process(delta: float) -> void:
	if _anim == null:
		return
	_anim_acc += delta
	_anim_check -= delta
	if _anim_check <= 0.0:
		_anim_check = 0.3 + randf() * 0.1            # разносим проверки разных зомби по времени
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			_anim_step = 0.0
		elif not cam.is_position_in_frustum(global_position + Vector3(0, 1.0, 0)):
			_anim_step = 0.2
		else:
			var d := cam.global_position.distance_to(global_position)
			_anim_step = 0.0 if d < 36.0 else (1.0 / 30.0 if d < 48.0 else 1.0 / 15.0)
	if _anim_acc >= _anim_step:
		_anim.advance(_anim_acc)
		_anim_acc = 0.0


func _physics_process(delta: float) -> void:
	_time += delta
	if _toy or _tchar:   # ИЗМЕНЕНО 27.12.2026, 23:59: и 3D-игрушка
		_toy_tick(delta)          # ИЗМЕНЕНО 27.12.2026: кадр шага и «пружинка» игрушечного зомби
	if _use_cube() and _model and not flying and not _dead:
		# куб «шагает»: подпрыгивает на каждом шаге и покачивается — видно, что идёт, а не скользит
		var cb := _model.get_node_or_null("Cube") as Node3D
		if cb:
			cb.position.y = absf(sin(_time * 7.0 * clampf(speed, 0.6, 3.0) / 1.5)) * 0.12
			cb.rotation.z = sin(_time * 3.5) * 0.07
	if _dead:
		if flying and hp > 0.0:
			_animate_wings()   # улетающая гарпия продолжает махать крыльями
		return
	if _burn_timer > 0.0:
		_burn_timer -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.5
			Effects.burst(world, global_position + Vector3(0, 0.6, 0), Color(1.0, 0.5, 0.1), 3, 0.08)
			take_damage(_burn_dps * 0.5, "fire")
			if _dead:
				return
	if _shock_timer > 0.0:
		_shock_timer -= delta
		if _shock_timer <= 0.0:
			_overlay.albedo_color = _current_color()
	# ИЗМЕНЕНО 26.12.2026, 15:08: лезет на предмет. В прыжке оглушение и толчки не действуют (иначе он завис бы в воздухе), стоя наверху — оглушить можно
	if not _climb.is_empty() and (_stun_timer <= 0.0 or _climb.phase in ["up", "down"]):
		_climb_step(delta)
		return
	if _stun_timer > 0.0:
		_stun_timer -= delta
		_model.position.x = randf_range(-0.05, 0.05)
		if _stun_timer <= 0.0:
			_model.position.x = 0.0
			_overlay.albedo_color = _current_color()
		return

	if _knock_t > 0.0:          # ИЗМЕНЕНО 05:05: летит назад от удара — больше ничего не делает
		_knock_step(delta)
		return
	if _intro_t > 0.0:          # ИЗМЕНЕНО 23.12, 18:45 (Mixamo, Никита: «расставь все анимации»): встаёт с земли / кричит — пока стоит на месте
		_intro_t -= delta
		if _intro_t <= 0.0:
			_play(_walk_anim, 0.3)
		return
	# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «анимация получения урона и остановка на месте»): ВЗДРОГНУЛ — 0.28 с стоит, тело отбрасывает назад
	#   и возвращает (синус: 0 → пик → 0), анимация шага на это время почти замирает.
	_flinch_cd -= delta
	if _flinch_t > 0.0:
		_flinch_t -= delta
		_model.rotation.x = -0.38 * sin(PI * clampf(_flinch_t / FLINCH, 0.0, 1.0))
		if _anim:
			_anim.speed_scale = 0.08
		if _flinch_t <= 0.0:
			_model.rotation.x = 0.0
		return
	if flying:
		_animate_wings()
	if _sieging:
		# ИЗМЕНЕНО (23:40): катапульта на позиции — перезарядка и выстрел
		_attack_timer -= delta
		_crew_animate(false)   # ИЗМЕНЕНО 04:20: орки у машины работают (крутят ворот)
		if _attack_timer <= 0.0:
			_attack_timer = _type.attack
			_catapult_fire()
		return
	# ИЗМЕНЕНО 24.12, 03:05: «спотыкающийся» иногда падает по дороге к стене (у стены уже не падает — дерётся)
	if _habit == "stumble" and not _at_gate and _anim:
		_fall_timer -= delta
		if _fall_timer <= 0.0:
			_stumble_fall()
			return
	if not _at_gate:
		var p0 := position             # ИЗМЕНЕНО 29.12.2026: где стоял до шага (см. _walk_heading)
		# Летающим снег не мешает; наземные в снегу идут медленнее
		sticky_t = maxf(sticky_t - delta, 0.0)
		var sticky_k := 0.6 if sticky_t > 0.0 else 1.0   # ИЗМЕНЕНО 24.12, 01:20: липкий напалм держит за ноги
		var move: float = speed * slow_mult * sticky_k * (1.0 if flying else terrain_mult) * delta
		var side := 0.0
		if not flying:
			# ИЗМЕНЕНО 22.12, 05:35: «физика толпы» — враг не залезает в другого, а обходит (см. _avoid)
			var steer := _avoid(move)
			move *= steer.x          # впереди кто-то вплотную → притормозил
			side = steer.y           # шаг вбок, чтобы обойти
			_climb_look()
			if not _climb.is_empty():
				return
			# ИЗМЕНЕНО 24.12, 20:00: обход препятствий (машины, дома, бочки) — шаг вбок, как от соседа
			var bside := _blockers_steer(delta)
			if bside != 0.0:
				side += bside
				move *= 0.55                 # обходя, вперёд идёт медленнее
			# ИЗМЕНЕНО 27.12.2026, 15:25 (Никита: «их заносит в стороны, потом поправляются — видно, что нездоровые»):
			#   ЗАНОС. Раз в 2–5 с медленного зомби «ведёт» вбок на 0.6–1.3 с (заплетаются ноги), тело кренится туда же,
			#   потом он выправляется. Бегуны (goblin) не заносятся — они бегут ровно, по-человечески.
			if kind != "goblin":
				side += _lurch_step(move, delta)
			side += _unstick_step(move, delta)   # ИЗМЕНЕНО 29.12.2026: «сторож» от застревания (см. _unstick_step)
			# ИЗМЕНЕНО 26.12.2026, 13:25: шаг вбок сглажен (lerpf помнит прошлый кадр) — зомби сворачивает плавно, а не дёргается влево-вправо
			_side_v = lerpf(_side_v, clampf(side, -move * 1.6 - 0.004, move * 1.6 + 0.004), 0.12)
			side = _side_v
			position.x = _clamp_x(position.x + side)
			if target_x != null:
				target_x = clampf(target_x + side, -FIELD_HALF_X, FIELD_HALF_X)   # обошёл — новая «своя» линия
		position.z += move
		progress += move
		if not flying:
			_blockers_push()                 # ИЗМЕНЕНО 24.12, 20:00: оказался внутри — вытолкнуть наружу
			# ИЗМЕНЕНО 25.12, 00:45: дорога поднята на 9 см (maps.gd, ROAD_Y) — на асфальте зомби стоит выше,
			#   иначе ноги «тонули» бы в дороге. Плавно (lerp), чтобы шаг на бордюр не был рывком.
			var on_road := absf(position.x) < 3.7 and position.z > -34.0 and position.z < 2.0
			position.y = lerpf(position.y, 0.09 if on_road else 0.0, minf(1.0, delta * 12.0))
		if target_x != null:
			position.x = move_toward(position.x, target_x, move * 0.6)   # расходимся от пещеры
		if not flying:
			_walk_heading(p0, delta)        # ИЗМЕНЕНО 29.12.2026: идёт только туда, куда повёрнут (без скольжения боком)
			_animate_walk(maxf(move, absf(side)))   # ИЗМЕНЕНО 22.12: передаём пройденное за кадр расстояние
		if kind == "harpy":
			_harpy_fly(delta)
		elif kind in ["catapult", "trebuchet"]:
			_catapult_roll(delta)
		elif position.z >= stop_z:
			position.z = stop_z
			_at_gate = true
			_reset_limbs()
			_model.rotation.x = 0.0   # ИЗМЕНЕНО: у стены выпрямляется (наклон был только для ходьбы)
			_model.rotation.z = 0.0
			_model.position.y = 0.0
			_model.position.x = 0.0
			_model.rotation.y = 0.0   # ИЗМЕНЕНО 05:35: у стены — лицом к стене
	else:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_timer = _type.attack
			_attack_animation()

	if kind == "goblin":
		_spit_timer -= delta
		if _spit_timer <= 0.0:
			_spit_timer = 1.0
			_try_spit()


# ===============================================================
# ИЗМЕНЕНО 22.12, 05:35 (решение Никиты): ФИЗИКА ТОЛПЫ — враги не проходят друг сквозь друга.
# У каждого вида «круг тела» (BODY_R, радиус в метрах). Каждый кадр враг смотрит на соседей:
#   1) РАСТАЛКИВАНИЕ: если круги уже пересеклись — отходит от соседа ровно на половину
#      перекрытия (вторую половину сделает сосед в своём кадре). Это и у стены: подошедший позже
#      протискивается в сторону, а не стоит внутри того, кто уже бьёт стену.
#   2) ОБХОД: если сосед ВПЕРЕДИ (ближе к стене) и на пути (по X ближе суммы радиусов) —
#      шагаем вбок, в сторону, где до соседа дальше (кто был левее — уходит левее).
#      Чем ближе сосед, тем сильнее тормозим вперёд и сильнее шагаем вбок.
#   Летающие (гарпии) в этом не участвуют.
# Возвращает Vector2: x — множитель скорости вперёд (0.15…1), y — сдвиг вбок за этот кадр (м).
# ===============================================================
const BODY_R := {"goblin": 0.45, "orc": 0.6, "cyclops": 1.1, "golem": 1.2, "catapult": 0.6, "trebuchet": 0.95}   # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): теперь это пешие зомби, а не машины
const FLINCH := 0.28                 # секунд длится вздрагивание
const FIELD_HALF_X := 11.5   # ИЗМЕНЕНО 25.12, 00:20: стена шире полосы дороги — зомби подходят к ней по всей ширине (было 9)
const LOOK_AHEAD := 2.2       # м: насколько заранее замечаем того, кто впереди (подобрано тестом: 1.2 — вставали в очередь)

# ОПТИМИЗАЦИЯ (ИЗМЕНЕНО 27.12.2026, 15:20 — толпа стала в 1.5 раза больше): список врагов берём у дерева сцены
#   ОДИН раз за кадр физики и делим на всех. Раньше каждый зомби сам собирал список (N зомби × N = N² работы
#   на сборку списков); теперь сборка одна, а N² осталось только на сами проверки соседей.
static var _list_frame := -1
static var _list: Array = []
func _enemies_now() -> Array:
	var f := Engine.get_physics_frames()
	if f != _list_frame:
		_list_frame = f
		_list = get_tree().get_nodes_in_group("enemies")
	return _list


func _avoid(move: float) -> Vector2:
	var my_r: float = BODY_R.get(kind, 0.6)
	var slow := 1.0
	var side := 0.0
	for other in _enemies_now():
		if other == self or not is_instance_valid(other) or other.get("flying") or other.get("_dead"):
			continue
		var o := other as Node3D
		var dx := position.x - o.position.x
		var dz := o.position.z - position.z            # > 0 — сосед впереди (ближе к стене)
		var need: float = my_r + BODY_R.get(other.get("kind"), 0.6)
		var dist := Vector2(dx, dz).length()
		# 1) растолкаться, если уже пересеклись
		# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «зомби дрожат»): двое толкали друг друга каждый кадр на полное перекрытие — туда-сюда, отсюда дрожь.
		#   Теперь лёгкое касание (до 8 см) не считаем, а раздвигаемся понемногу, не больше 2.5 см за кадр.
		if dist < need - 0.08 and dist > 0.001:
			var push := minf((need - dist) * 0.2, 0.025)
			position.x += dx / dist * push
			position.z -= dz / dist * push * 0.5      # назад — слабее (иначе толпа «пружинит»)
		elif dist <= 0.001:
			position.x += randf_range(-0.05, 0.05)    # стоят точно в одной точке — разводим наугад
		# 2) обойти того, кто впереди на пути
		if dz > 0.0 and dz < need + LOOK_AHEAD and absf(dx) < need:
			var close := 1.0 - clampf((dz - need * 0.6) / (LOOK_AHEAD + need * 0.4), 0.0, 1.0)  # 0 далеко … 1 вплотную
			slow = minf(slow, 1.0 - close * 0.6)
			var dir := signf(dx) if absf(dx) > 0.05 else (1.0 if get_instance_id() % 2 == 0 else -1.0)
			if other.get("_at_gate") or other.get("_sieging") or float(other.get("speed")) < speed * 0.7:
				close = maxf(close, 0.8)               # стоящего или медленного (голем) обходим решительно, не ждём
			side += dir * close * speed * get_physics_process_delta_time() * 2.2
	return Vector2(slow, side)


# ИЗМЕНЕНО 25.12, 00:20 (Никита: «зомби могут идти прямо к стене, даже если не на дороге — неважно, где идут»):
#   теперь зомби появляются и сбоку, за краем поля (до |x| = 15). Раньше любой шаг «за край» мгновенно
#   возвращал его на границу (рывок). Теперь граница — НЕ ближе к центру, чем он сам стоит сейчас:
#   идущий издалека не дёргается, а плавно сходится к стене (target_x — его точка у стены), и дальше наружу не уходит.
func _clamp_x(v: float) -> float:
	var lim := maxf(FIELD_HALF_X, absf(position.x))
	return clampf(v, -lim, lim)


# ИЗМЕНЕНО 24.12, 20:00 (Никита: «зомби проходят объекты — нельзя, нужна физика»). См. blockers.gd.
# _blockers_steer — если впереди препятствие, вернуть шаг вбок на этот кадр (м).
#   _block_dir «запоминает» выбранную сторону на 0.6 с: иначе у самого края препятствия зомби
#   дёргался бы влево-вправо каждый кадр.
var _block_dir := 0.0
var _block_t := 0.0
# ИЗМЕНЕНО 29.12.2026 (Никита: «зомби нет, где-то остаются, не могу убить»). СТОРОЖ ОТ ЗАСТРЕВАНИЯ.
#   Что было: зомби упирался в вагонетку, камень или угол дома так, что обход (steer) считал путь свободным,
#   а выталкивание (push) отодвигало его назад ровно на длину шага. Шаг вперёд + толчок назад = 0 — он стоял вечно.
#   Сторож не ищет причину, а смотрит на РЕЗУЛЬТАТ: каждые 1.5 с — сдвинулся ли зомби хотя бы на четверть того,
#   что должен был пройти. Нет → 1.2 с идёт вбок (в сторону центра поля). Не помогло 3 раза подряд → перешагивает.
var _stuck_t := 0.0                  # сколько секунд копим замер
var _stuck_p := Vector2.ZERO         # где был в начале замера
var _stuck_go := 0.0                 # сколько он должен был пройти за замер
var _stuck_n := 0                    # сколько раз подряд застрял
var _unstick_side := 0.0             # куда сейчас идёт вбок (−1 влево, +1 вправо)
var _unstick_t := 0.0                # сколько ещё секунд идёт вбок


# Возвращает шаг вбок за этот кадр. move — сколько он хочет пройти вперёд за кадр.
func _unstick_step(move: float, delta: float) -> float:
	var here := Vector2(position.x, position.z)
	_stuck_t += delta
	_stuck_go += speed * delta
	if _stuck_t >= 1.5:
		if here.distance_to(_stuck_p) < _stuck_go * 0.25 and _flinch_t <= 0.0:
			_stuck_n += 1
			# вбок — к центру поля (там свободнее); у самого центра — в случайную сторону
			_unstick_side = -signf(position.x) if absf(position.x) > 1.0 else (1.0 if randf() < 0.5 else -1.0)
			if _stuck_n >= 2:
				_unstick_side = -_unstick_side     # уже пробовал эту сторону — теперь другая
			_unstick_t = 1.2
			if _stuck_n >= 3:                   # совсем застрял: перешагнуть (на 1 м вбок и 0.8 м вперёд)
				position.x += _unstick_side * 1.0
				position.z += 0.8
				_stuck_n = 0
		else:
			_stuck_n = 0
		_stuck_t = 0.0
		_stuck_go = 0.0
		_stuck_p = here
	if _unstick_t > 0.0:
		_unstick_t -= delta
		return _unstick_side * maxf(move, speed * delta) * 1.5
	return 0.0
var _side_v := 0.0                   # сглаженный шаг вбок за кадр
var _flinch_t := 0.0                 # сколько ещё секунд зомби стоит, дёрнувшись от попадания
var _flinch_cd := 0.0                # пауза до следующего такого «вздрагивания»

func _blockers_steer(delta: float) -> float:
	if Blockers.LIST.is_empty():
		return 0.0
	var r: float = BODY_R.get(kind, 0.6) * scale.x
	var d := Blockers.steer(Vector2(position.x, position.z), r, 2.6, FIELD_HALF_X, _climb_b)
	if d != 0.0:
		if _block_t <= 0.0 or _block_dir == 0.0:
			_block_dir = d
		_block_t = 0.6
	else:
		_block_t -= delta
		if _block_t <= 0.0:
			_block_dir = 0.0
	return _block_dir * speed * delta * 1.4


# _blockers_push — «твёрдость» препятствий: если зомби влез внутрь (толкнули соседи), выталкиваем
#   по кратчайшей стороне. Так пройти сквозь машину или дом невозможно в принципе.
func _blockers_push() -> void:
	if Blockers.LIST.is_empty():
		return
	var r: float = BODY_R.get(kind, 0.6) * scale.x * 0.8
	var sh := Blockers.push_out(Vector2(position.x, position.z), r, _climb_b)
	if sh != Vector2.ZERO:
		sh = sh.limit_length(0.06)    # ИЗМЕНЕНО 26.12.2026, 13:25: выталкиваем плавно, а не прыжком на полметра
		position.x += sh.x            # ИЗМЕНЕНО 25.12, 00:30: выталкивание не ограничиваем краем (у края поля зомби «залипал» между машиной и границей)
		position.z += sh.y


# ===============================================================
# ЧЕРЕЗ ПРЕДМЕТЫ (ИЗМЕНЕНО 26.12.2026, 15:08; Никита: «не как болванчик: запрыгнул, прошёл по машине и спрыгнул»)
#   1) _climb_look — впереди машина, бочка или блок? Решаем ОДИН раз на предмет: лезть или обойти (бегун лезет чаще, заражённый реже).
#   2) _climb_step — сам переход, по шагам (phase):
#      squat — присел перед прыжком → up — летит вверх (бегун) или карабкается на руках (заражённый) → walk — идёт по верху, пригнувшись;
#      капот ниже крыши — ещё один маленький прыжок → down — спрыгнул, падает по силе тяжести → land — приземлился на согнутые ноги.
#   Высоту берём у предмета (Blockers.height), поэтому ноги стоят на железе, а не в воздухе.
#   Громила и бронированный не лезут: бочку сшибают, машину обходят. Ползун и раздутый — только обходят.
# ===============================================================
const CLIMB_CHANCE := {"goblin": 0.9, "orc": 0.8, "catapult": 0.7}   # ИЗМЕНЕНО 26.12.2026, 19:45: лезут чаще (Никита не видел)
const GRAVITY := 11.0
var _climb := {}                      # что сейчас делает: {phase, t, T, z0, z1, y0, y1, vy, …}; пусто — обычная ходьба
var _climb_b := {}                    # предмет, на который решил лезть
var _climb_no: Array = []             # предметы, которые решил обойти

func _climb_look() -> void:
	var crusher := kind in ["cyclops", "golem"]
	if Blockers.LIST.is_empty() or (not crusher and (not CLIMB_CHANCE.has(kind) or _walk_anim.begins_with("crawl"))):
		return
	var p := Vector2(position.x, position.z)
	if _climb_b.is_empty():
		var b := Blockers.ahead(p, 5.0, 0.45)            # ИЗМЕНЕНО 26.12.2026, 19:40: решает раньше и «шире» — до того, как начал обходить
		if b.is_empty() or b.climb.is_empty() or _climb_no.has(b.c):
			return
		var yes: bool = b.climb.kind == "barrel" if crusher else (b.users < b.climb.max and randf() < CLIMB_CHANCE[kind])
		if not yes:
			_climb_no.append(b.c)              # помним место предмета, а не сам словарь: сравнить дешевле
			return
		_climb_b = b
		b.users += 1
		return
	# уже решил: идёт прямо; толкнули в сторону и предмета впереди больше нет — передумал
	var now := Blockers.ahead(p, 5.5, 0.45)
	if now.is_empty() or not is_same(now, _climb_b):
		_climb_release()
		return
	# решил лезть — плавно выходит на середину предмета, чтобы упереться в него, а не пройти по краю
	var lane: float = clampf(position.x, _climb_b.c.x - _climb_b.half.x * 0.5, _climb_b.c.x + _climb_b.half.x * 0.5)
	position.x = move_toward(position.x, lane, 1.2 * get_process_delta_time())
	p = Vector2(position.x, position.z)
	var near := Blockers.ahead(p, 0.5 if not crusher else BODY_R[kind], 0.2)
	if near.is_empty() or not is_same(near, _climb_b):
		return
	if crusher:
		Effects.play_sound("big_hit")
		_dust_at_feet()
		var b2 := _climb_b
		_climb_release()
		Blockers.smash(b2)
		return
	_climb = {"phase": "squat", "t": 0.0, "T": 0.14 if kind == "goblin" else 0.3}


func _climb_release() -> void:
	if not _climb_b.is_empty():
		_climb_b.users = maxi(_climb_b.users - 1, 0)
		_climb_no.append(_climb_b.c)
	_climb_b = {}


# Верх предмета под точкой z (x не меняется). −1 — предмета там уже нет
func _top(z: float) -> float:
	return Blockers.height(_climb_b, Vector2(position.x, z))


# НАЧАТЬ ПРЫЖОК на высоту y1 в точку z1. Скорость вверх — ровно такая, чтобы подняться на 22 см выше края: v = √(2·g·h).
#   Время — пока поднимется и опустится на край. Поэтому на высокую крышу прыжок дольше, чем на бочку.
func _climb_up(z1: float, y1: float, hands: bool) -> void:
	var rise := maxf(y1 - position.y, 0.0) + 0.22
	var vy := sqrt(2.0 * GRAVITY * rise)
	var time := (vy + sqrt(2.0 * GRAVITY * 0.22)) / GRAVITY
	_climb = {"phase": "up", "t": 0.0, "T": 0.9 if hands else time, "z0": position.z, "z1": z1, "y0": position.y, "y1": y1, "vy": vy, "hands": hands}


func _climb_step(delta: float) -> void:
	var c := _climb
	c.t += delta
	var k: float = clampf(c.t / c.get("T", 1.0), 0.0, 1.0)
	match c.phase:
		"squat":                                       # приседает и наклоняется — видно, что сейчас прыгнет
			_model.position.y = -0.2 * k
			_model.rotation.x = 0.35 * k
			if k >= 1.0:
				var z1 := position.z + 0.3
				while _top(z1) < 0.0 and z1 < position.z + 1.2:
					z1 += 0.1
				if _top(z1) < 0.0:                     # предмет уже убрали (сшиб громила)
					_climb_end()
					return
				_climb_up(z1 + 0.25 if _top(z1 + 0.25) > 0.0 else z1, _top(z1), kind != "goblin")
		"up":
			if c.hands:                                # карабкается: сначала тянется вверх, потом наваливается вперёд
				_play("crawl", 0.15, 2.2)
				position.y = lerpf(c.y0, c.y1, smoothstep(0.0, 0.8, k))
				position.z = lerpf(c.z0, c.z1, pow(k, 1.7))
				_model.position.y = 0.0
				_model.rotation.x = 1.0 * (1.0 - smoothstep(0.35, 1.0, k))
				if kind == "orc" and not c.has("luck") and k > 0.6:      # один из десяти срывается и падает на спину
					c["luck"] = randf()
					if c.luck < 0.1:
						position = Vector3(position.x, 0.0, c.z0 - 0.3)
						_climb_end()
						_stumble_fall()
						return
			else:                                      # прыжок: обычная формула броска y = v·t − g·t²/2
				position.y = c.y0 + c.vy * c.t - GRAVITY * c.t * c.t / 2.0
				position.z = lerpf(c.z0, c.z1, k)
				_model.position.y = -0.2 * (1.0 - k)
				_model.rotation.x = lerpf(0.35, 0.15, k)
			if k >= 1.0:
				position.y = c.y1
				Blockers.bump(_climb_b, 1.0 if kind != "goblin" else 0.6)
				Effects.play_sound("wall_hit" if _climb_b.climb.kind == "car" else "bite")
				_climb = {"phase": "walk", "t": 0.0, "hold": 0.14 if kind == "goblin" else 0.28}
		"walk":
			var here := _top(position.z)
			if c.t < c.hold:                           # выпрямляется после прыжка
				_model.position.y = -0.14 * (1.0 - c.t / c.hold)
				_model.rotation.x = 0.25
				_play(_walk_anim, 0.2, 0.4)
				return
			var move: float = speed * slow_mult * (0.75 if kind == "goblin" else 0.85) * delta
			var next := _top(position.z + 0.3)
			_model.position.y = 0.0
			_model.rotation.x = 0.22                   # идёт пригнувшись, балансирует
			_model.rotation.z = sin(_time * 7.0) * 0.06
			_model.rotation.y = 0.0
			if next < 0.0:                             # впереди край — спрыгивает: небольшой толчок вверх, дальше падает сам
				_climb = {"phase": "down", "t": 0.0, "vy": 1.6 if kind == "goblin" else 0.6, "y0": position.y, "z0": position.z, "vz": clampf(speed, 1.5, 3.2)}
				return
			if next > here + 0.12:                     # капот → крыша
				_climb_up(position.z + 0.45, next, kind != "goblin")
				_climb.T = minf(_climb.T, 0.7)
				return
			position.z += move
			progress += move
			position.y = move_toward(position.y, _top(position.z), delta * 4.0)      # крыша → капот: сползает плавно
			_animate_walk(move)
		"down":
			position.y = c.y0 + c.vy * c.t - GRAVITY * c.t * c.t / 2.0
			position.z = c.z0 + c.vz * c.t
			_model.rotation.x = 0.1
			var ground := 0.09 if absf(position.x) < 3.7 and position.z > -34.0 and position.z < 2.0 else 0.0
			if position.y <= ground:
				position.y = ground
				_dust_at_feet()
				_climb_release()
				_climb = {"phase": "land", "t": 0.0, "T": 0.22 if kind == "goblin" else 0.4}
		"land":                                        # гасит удар ногами: присел глубоко и встал
			_model.position.y = -0.28 * sin(k * PI)
			_model.rotation.x = 0.4 * sin(k * PI)
			if k >= 1.0:
				_climb_end()


# Закончил (или сорвался): обычная ходьба
func _climb_end() -> void:
	_climb_release()
	_climb = {}
	_model.position.y = 0.0
	_model.rotation.x = 0.0
	_model.rotation.z = 0.0
	_play(_walk_anim, 0.2)


# УБИЛИ НАВЕРХУ: тело скатывается к ближайшему краю и падает на землю, а не застывает на крыше
func _climb_fall() -> void:
	var b := _climb_b
	_climb = {}
	_climb_release()
	if b.is_empty() or position.y < 0.3:
		return
	var out := Blockers.push_out(Vector2(position.x, position.z), 0.6)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "position:x", position.x + out.x, 0.55)
	tw.tween_property(self, "position:z", position.z + out.y, 0.55)
	tw.tween_property(self, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# Повернуть тело в сторону движения (плавно). Прямо к стене — 0; шаг вбок — поворот на угол обхода.
# Ry(a) переводит «вперёд» (+Z) в (sin a, 0, cos a) → угол = atan2(вбок, вперёд).
# ИДЁТ ТУДА, КУДА СМОТРИТ (ИЗМЕНЕНО 29.12.2026, новая функция; Никита: «чтобы зомби не ходили наискосок без анимации:
#   если поворачивают в какую-то сторону — идут только туда»).
#   Что было: вперёд зомби шёл шагами, а вбок его просто СДВИГАЛО (к своей точке у стены, в обход соседа или машины) —
#   тело смотрело прямо, а ехало боком, как на коньках. Поворот тела шёл отдельно и не успевал.
#   Как сейчас: все желания за кадр (вперёд, вбок, к своей точке) складываем в одну стрелку «куда хочу».
#   Тело (_heading) поворачивается к ней не мгновенно, а не быстрее TURN_SPEED. И шаг делаем ВДОЛЬ ТЕЛА —
#   той же длины, что хотел пройти. Хочешь свернуть — сначала повернись, потом иди. Ноги и путь совпадают.
#   p0 — где зомби стоял в начале кадра.
const TURN_SPEED := 3.0              # радиан в секунду: на разворот на 45° уходит ~0.25 с
var _heading := 0.0                  # куда смотрит тело (0 — прямо к стене, + — вправо)

func _walk_heading(p0: Vector3, delta: float) -> void:
	var want := Vector2(position.x - p0.x, position.z - p0.z)    # куда сдвинуло всё вместе за этот кадр
	var dist := want.length()
	if dist < 0.00001:
		return
	var goal := clampf(atan2(want.x, maxf(want.y, 0.0001)), -1.2, 1.2)   # назад не ходят: не больше ~70° вбок
	_heading = move_toward(_heading, goal, TURN_SPEED * delta)
	position.x = _clamp_x(p0.x + sin(_heading) * dist)                  # шаг — вдоль тела
	position.z = p0.z + cos(_heading) * dist
	_blockers_push()                   # шаг вдоль тела мог задеть машину — вытолкнуть, как обычно
	_model.rotation.y = _heading


func _face_move(forward: float, side: float, delta: float) -> void:
	var want := atan2(side, maxf(forward, 0.0001)) if absf(side) > 0.0005 else 0.0
	want = clampf(want, -1.2, 1.2)
	_model.rotation.y = lerp_angle(_model.rotation.y, want, clampf(delta * 8.0, 0.0, 1.0))


# ===============================================================
# ПРОЦЕДУРНАЯ АНИМАЦИЯ
# ===============================================================
# Ходьба: ноги качаются вперёд-назад в противофазе (sin и −sin), руки — наоборот ногам,
# тело подпрыгивает дважды за шаг (|sin|). Медленные (циклоп, голем) — ещё и переваливаются с боку на бок.
# ИЗМЕНЕНО 22.12, 03:25 (отзыв Никиты: «плывут стоя, как роботы»).
# Было: шаги шли по таймеру и маленькие (0.35 рад) — издалека на телефоне не видно, ноги «скользили».
# Стало: фаза шага растёт ОТ ПРОЙДЕННОГО РАССТОЯНИЯ: прошёл длину шага (STRIDE) → сделал шаг.
# Поэтому замедлили врага (лёд, снег, ENEMY_SPEED_MULT) — он и шагает реже, ноги не скользят.
# Плюс: шаги шире, тело наклонено вперёд («наступают»), качается вверх-вниз и с боку на бок,
# руки машут сильнее. Каждый вид со своим характером (STYLE).
const STRIDE := {"goblin": 0.55, "orc": 0.8, "cyclops": 1.3, "golem": 1.0, "catapult": 0.8, "trebuchet": 1.1}   # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): + плевун, раздутый; бронированный — шаг человека
# [размах ног, размах рук, подпрыгивание, наклон вперёд, раскачка вбок]
const STYLE := {
	"goblin":  [0.85, 0.9, 0.10, 0.18, 0.05],   # мелкий, суетливый, бежит согнувшись
	"orc":     [0.65, 0.7, 0.12, 0.12, 0.07],   # широкий агрессивный шаг
	"cyclops": [0.50, 0.45, 0.22, 0.06, 0.20],  # ИЗМЕНЕНО 03:30: тяжёлый — сильно переваливается
	"golem":   [0.55, 0.40, 0.06, 0.06, 0.04],   # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): бронированный боец — тяжёлый, но человеческий шаг
	"catapult":  [0.60, 0.55, 0.08, 0.10, 0.10],   # плевун — шатается
	"trebuchet": [0.40, 0.30, 0.14, 0.02, 0.22],   # раздутый — короткие шаги, сильно переваливается с боку на бок  # ИЗМЕНЕНО 03:50 (Никита: «камни так не переваливаются, он бы свалился»): почти без качки — тяжёлые ровные шаги, земля под ним «вздрагивает»
}
var _walk_phase := 0.0


func _animate_walk(move: float) -> void:
	if _anim:
		# ИЗМЕНЕНО 23.12, 18:30 (Mixamo): скорость анимации = скорость зомби / скорость шага в анимации.
		# Идёт медленнее (снег, лёд) — и ноги переставляет медленнее, не «скользит».
		var cfg: Dictionary = SKIN[kind]
		var speed_now := move * Engine.physics_ticks_per_second
		var base: float = cfg.walk_speed
		if _walk_anim == "crawl":
			base = 0.45                   # ползком анимация проходит меньше за секунду
		elif _walk_anim == "crawl_run":
			base = 1.6
		var anim_speed: float = base * cfg.h / MIXAMO_H
		_play(_walk_anim, 0.2, clampf(speed_now / anim_speed, 0.4, 2.5))
		# ИЗМЕНЕНО 24.12, 03:05: «плетущийся» качается из стороны в сторону и сутулится (наклон вперёд).
		#   Качаем держатель _model: наклон вбок = синус от пройденного пути — в такт шагам.
		if _habit == "shamble":
			_shamble_phase += move * 2.2
			_model.rotation.z = sin(_shamble_phase) * 0.12 + _lurch_roll   # + крен заноса (27.12.2026)
			_model.rotation.x = 0.12
		return
	# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): плевун и раздутый ходят ногами, как все (раньше машины тут выходили)
	var stride: float = STRIDE.get(kind, 0.8) * scale.x
	_walk_phase += move / stride * PI          # один шаг (одна нога) = пол-оборота синуса
	var st: Array = STYLE.get(kind, STYLE["orc"])
	var swing := sin(_walk_phase)
	_rotate_part("Leg_L", Vector3(swing * st[0], 0, 0))
	_rotate_part("Leg_R", Vector3(-swing * st[0], 0, 0))
	_rotate_part("Arm_L", Vector3(-swing * st[1], 0, swing * 0.08))
	_rotate_part("Arm_R", Vector3(swing * st[1], 0, swing * 0.08))
	# подпрыгивание: два раза за цикл (каждая нога толкает тело вверх) → |sin|
	_model.position.y = absf(sin(_walk_phase)) * st[2]
	# наклон вперёд (к стене — враг идёт по +Z) + лёгкий «кивок» на каждом шаге
	_model.rotation.x = st[3] + absf(swing) * 0.04
	# переваливание с ноги на ногу
	_model.rotation.z = swing * st[4] + _lurch_roll   # + крен заноса (27.12.2026)
	# ИЗМЕНЕНО 03:30: тяжёлые (циклоп, голем) ещё и смещают вес тела на опорную ногу
	# (тело уходит вбок) и «проседают» при каждом шаге — видно, что им тяжело идти.
	if kind == "cyclops":
		_model.position.x = swing * 0.18
		_model.position.y -= (1.0 - absf(swing)) * 0.08   # в момент переноса ноги — просел
	elif kind == "golem":
		# ИЗМЕНЕНО 03:50: голем не качается, а ТОПАЕТ: корпус почти неподвижен,
		# в момент удара ноги о землю — короткий «толчок» вниз (как от тяжёлого шага)
		var stomp := pow(1.0 - absf(swing), 6.0)          # острый пик только в момент касания
		_model.position.y = -stomp * 0.07


# Крылья: машут вверх-вниз вокруг своей оси (Z), тело чуть подпрыгивает в такт взмахам.
func _animate_wings() -> void:
	var flap := sin(_time * 12.0)
	_rotate_part("Wing_L", Vector3(0, 0, flap * 0.7))
	_rotate_part("Wing_R", Vector3(0, 0, -flap * 0.7))
	_model.position.y = sin(_time * 12.0 - 1.0) * 0.12 + sin(_time * 1.7) * 0.25


func _rotate_part(part_name: String, offset: Vector3) -> void:
	var part := _part(part_name)
	if part:
		part.rotation = part.get_meta("rest_rot") + offset


func _reset_limbs() -> void:
	for part_name in ["Leg_L", "Leg_R", "Arm_L", "Arm_R"]:
		_rotate_part(part_name, Vector3.ZERO)
	_model.rotation.z = 0.0


# Удар по стене — у каждого вида свой:
#   гоблин — тычок ножом; циклоп — замах дубиной над головой и удар; голем — двумя кулаками;
#   гарпия — пикирует клювом. Урон наносим в момент «удара», а не замаха.
func _attack_animation() -> void:
	var tween := create_tween()
	if _anim and kind != "cyclops":
		# ИЗМЕНЕНО 23.12, 18:30 (Mixamo): удар — записанный удар актёра (attack) или укус (bite, у бегуна).
		# Урон — в момент, когда рука доходит до стены (~45% длины анимации), потом снова стойка.
		var name_a := "bite" if kind == "goblin" or _walk_anim.begins_with("crawl") else "attack"
		_play(name_a, 0.15, 1.3 if kind == "goblin" else 1.0)
		var length := _anim.get_animation(name_a).length / _anim.speed_scale
		tween.tween_interval(length * 0.45)
		tween.tween_callback(_hit_gate)
		tween.tween_interval(length * 0.55)
		tween.tween_callback(func(): if not _dead: _play(_walk_anim if _walk_anim.begins_with("crawl") else "idle", 0.25))
		return
	match kind:
		# ИЗМЕНЕНО 22.12, 04:00 (отзыв Никиты: «бьют стену как роботы, прямой рукой»).
		# Живое существо бьёт ВСЕМ ТЕЛОМ: замах = отклонился назад + развернул плечи + рука вверх,
		# удар = рывок корпусом вперёд + рука вниз (быстро!), потом пауза и медленный возврат.
		# Важно: замах медленный (TRANS_SINE, «набирает силу»), удар в 3 раза быстрее — так читается мощь.
		"goblin":
			# гоблин мелкий и нервный: короткий подскок-выпад и тычок ножом
			tween.tween_method(_pose.bind(-0.15, 0.2, -1.5, 0.0), 0.0, 1.0, 0.14).set_trans(Tween.TRANS_SINE)
			tween.tween_method(_pose.bind(0.35, -0.15, 0.5, 0.25), 0.0, 1.0, 0.07)
			tween.tween_callback(_hit_gate)
			tween.tween_method(_pose.bind(0.0, 0.0, 0.0, 0.0), 0.0, 1.0, 0.22)
		"orc":
			# орк: широкий замах дубиной из-за плеча
			tween.tween_method(_pose.bind(-0.22, 0.35, -2.7, 0.0), 0.0, 1.0, 0.38).set_trans(Tween.TRANS_SINE)
			tween.tween_interval(0.06)                                        # «завис» на замахе
			tween.tween_method(_pose.bind(0.38, -0.25, 0.7, 0.2), 0.0, 1.0, 0.11).set_trans(Tween.TRANS_QUAD)
			tween.tween_callback(_hit_gate)
			tween.tween_interval(0.12)
			tween.tween_method(_pose.bind(0.0, 0.0, 0.0, 0.0), 0.0, 1.0, 0.4).set_trans(Tween.TRANS_SINE)
		"cyclops":
			_cyclops_throw(tween)   # ИЗМЕНЕНО 04:00: циклоп не бьёт, а кидает камень с расстояния
		"golem":
			# голем: обе руки над головой, приседает — и обрушивает их на стену
			tween.tween_method(_pose_both.bind(-0.15, -2.6, 0.05), 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE)
			tween.tween_interval(0.1)
			tween.tween_method(_pose_both.bind(0.3, 0.5, -0.2), 0.0, 1.0, 0.14).set_trans(Tween.TRANS_QUAD)
			tween.tween_callback(_hit_gate)
			tween.tween_interval(0.25)
			tween.tween_method(_pose_both.bind(0.0, 0.0, 0.0), 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE)
		"harpy":
			# Сюда гарпия попадает, только если башен нет: клюёт стену
			tween.tween_property(_model, "position:z", -0.6, 0.12)
			tween.tween_callback(_hit_gate)
			tween.tween_property(_model, "position:z", 0.0, 0.3)
			_attacks_done += 1
			if _attacks_done >= HARPY_ATTACKS:
				tween.tween_interval(0.6)
				tween.tween_callback(_fly_away)


# ИЗМЕНЕНО 04:00: ПОЗА ВСЕГО ТЕЛА для удара. Плавно (t от 0 до 1) переводит из текущей позы в целевую:
#   lean  — наклон корпуса (+ вперёд к стене, − назад, замах)
#   twist — поворот плеч (разворот корпуса для размаха)
#   arm   — правая рука (− вверх, + вниз/вперёд)
#   drop  — на сколько присесть (опустить тело)
# Текущую позу запоминаем в _pose_from при t = 0, чтобы переходы шли один за другим без рывков.
var _pose_from := Vector4.ZERO
var _pose_now := Vector4.ZERO

func _pose(t: float, lean: float, twist: float, arm: float, drop: float) -> void:
	if t == 0.0:
		_pose_from = _pose_now
	var goal := Vector4(lean, twist, arm, drop)
	_pose_now = _pose_from.lerp(goal, t)
	_model.rotation.x = _pose_now.x
	_model.rotation.y = _pose_now.y
	_model.position.y = -_pose_now.w * 0.4
	_rotate_part("Arm_R", Vector3(_pose_now.z, 0, 0))
	_rotate_part("Arm_L", Vector3(-_pose_now.z * 0.25, 0, 0))   # левая рука чуть уравновешивает


# То же для двух рук сразу (голем, циклоп поднимает камень)
func _pose_both(t: float, lean: float, arms: float, drop: float) -> void:
	_pose(t, lean, 0.0, arms, drop)
	_rotate_part("Arm_L", Vector3(_pose_now.z, 0, 0))


# ИЗМЕНЕНО 04:00 (идея Никиты): ЦИКЛОП КИДАЕТ КАМНИ. Он останавливается в нескольких метрах
# от стены (game.gd: stop_z − CYCLOPS_THROW_DIST), наклоняется, выдирает камень из земли,
# поднимает его двумя руками над головой и швыряет в стену.
# Камень — шар, прикреплённый к правой руке (он двигается вместе с рукой, пока циклоп его держит).
var _rock: MeshInstance3D

func _cyclops_throw(tween: Tween) -> void:
	if _anim:
		_play("attack", 0.2, 0.8)   # ИЗМЕНЕНО 23.12, 18:30 (Mixamo): громила замахивается всем телом (анимация удара)
	# 1) наклонился к земле, руки вниз
	tween.tween_method(_pose_both.bind(0.35, 1.0, 0.6), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(_grab_rock)
	tween.tween_interval(0.15)
	# 2) выпрямился, камень над головой, отклонился назад (замах)
	tween.tween_method(_pose_both.bind(-0.25, -2.8, 0.0), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	tween.tween_interval(0.1)
	# 3) бросок: рывок корпусом вперёд, руки вперёд
	tween.tween_method(_pose_both.bind(0.3, -0.4, 0.05), 0.0, 1.0, 0.13).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(_release_rock)
	tween.tween_method(_pose_both.bind(0.0, 0.0, 0.0), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE)


func _grab_rock() -> void:
	if _dead:
		return
	var arm := _part("Arm_R")
	if _skel:
		# ИЗМЕНЕНО 23.12, 18:30 (Mixamo): у зомби Mixamo нет части Arm_R — камень цепляем к КОСТИ правой кисти
		# (BoneAttachment3D сам следует за костью, пока играет анимация)
		var hand := BoneAttachment3D.new()
		hand.bone_name = "mixamorig:RightHand"
		_skel.add_child(hand)
		arm = hand
	if arm == null:
		return
	_rock = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.75
	sphere.radial_segments = 7
	sphere.rings = 4
	_rock.mesh = sphere
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.52, 0.5, 0.47)   # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): обломок бетона, светлее камня
	_rock.material_override = m
	arm.add_child(_rock)
	_rock.position = Vector3(0.04, -0.69, -0.4)    # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): кисть громилы (zombies.py печатает ROCK_IN_HAND)
	if _skel:
		_rock.position = Vector3.ZERO
		_rock.scale = Vector3.ONE * 25.0   # скелет Mixamo в сантиметрах (масштаб 0.01) — камень увеличиваем
	# пыль из земли — камень выдран
	Effects.puff(world, global_position + Vector3(0, 0.2, 1.0), Vector3.UP, Color(0.5, 0.45, 0.38), 5, 0.3, 0.8)


func _release_rock() -> void:
	if _rock == null:
		return
	var from := _rock.global_position
	_rock.queue_free()
	_rock = null
	if _dead or not is_instance_valid(gate):
		return
	var wall_top: float = world.get("WALL_TOP") if world.get("WALL_TOP") != null else 3.0
	var x := clampf(position.x + randf_range(-1.0, 1.0), -7.0, 7.0)
	var land := Vector3(x, wall_top, world._arc_z(x, world.ARC_R) + randf_range(-0.4, 0.4))
	# hit_tower = null → камень бьёт по стене (у башен своей жизни нет)
	Effects.lob_boulder(world, from, land, null, gate_damage, gate, wall_top, 0.45, 2.5, 0.75)
	Effects.play_sound("big_hit")


func _set_arm_r(angle: float) -> void:
	_rotate_part("Arm_R", Vector3(angle, 0, 0))


func _set_both_arms(angle: float) -> void:
	_rotate_part("Arm_L", Vector3(angle, 0, 0))
	_rotate_part("Arm_R", Vector3(angle, 0, 0))


func _hit_gate() -> void:
	if _dead or not is_instance_valid(gate):
		return
	gate.take_damage(gate_damage)
	Effects.play_sound("big_hit" if kind in ["cyclops", "golem"] else "wall_hit")
	if kind in ["cyclops", "golem"]:
		Effects.puff(world, global_position + Vector3(0, 0.3, 0.8), Vector3.UP, Color(0.6, 0.55, 0.45), 6, 0.3, 0.9)
		if kind == "golem" and world.has_method("_shake_camera"):
			world._shake_camera(0.12, 0.25)
	if gate.spike_damage > 0.0:
		take_damage(gate.spike_damage, "spikes")


func _try_spit() -> void:
	for hero in get_tree().get_nodes_in_group("heroes"):
		var hero_3d := hero as Node3D
		if global_position.distance_to(hero_3d.global_position) < SPIT_RANGE and randf() < SPIT_CHANCE:
			Effects.acid_spit(world, global_position + Vector3(0, 1.4, 0), hero_3d, SPIT_DAMAGE)   # ИЗМЕНЕНО 29.12.2026: струя слизи, а не шарик
			return


# ===============================================================
# ПОЛОСКА HP НАД ГОЛОВОЙ (только у крупных: циклоп, голем)
# ===============================================================
func _build_hp_bar() -> void:
	var root := Node3D.new()
	root.position = Vector3(0, _type.height * _type.scale + 0.4, 0)
	add_child(root)
	_bar_root = root   # ИЗМЕНЕНО 04:15: запомнили, чтобы спрятать полоску при смерти
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(BAR_WIDTH + 0.08, 0.26)
	var bg := MeshInstance3D.new()
	bg.mesh = bg_mesh
	bg.material_override = _bar_material(Color(0.08, 0.08, 0.08), 0)
	root.add_child(bg)
	_bar_fill = QuadMesh.new()
	_bar_fill.size = Vector2(BAR_WIDTH, 0.18)
	var fill := MeshInstance3D.new()
	fill.mesh = _bar_fill
	fill.material_override = _bar_material(Color(0.9, 0.25, 0.2) if kind == "golem" else Color(0.95, 0.6, 0.2), 1)
	root.add_child(fill)


func _bar_material(color: Color, priority: int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = priority
	material.albedo_color = color
	return material


func _update_hp_bar() -> void:
	if _bar_fill == null:
		return
	var width := BAR_WIDTH * clampf(hp / max_hp, 0.0, 1.0)
	_bar_fill.size.x = maxf(width, 0.001)
	_bar_fill.center_offset = Vector3(-(BAR_WIDTH - width) / 2.0, 0, 0.01)


# ===============================================================
# ЭФФЕКТЫ ОТ КАРТ (их вызывают башни и снаряды)
# ===============================================================
func _current_color() -> Color:
	if _stun_timer > 0.0:
		return STUN_COLOR
	if _shock_timer > 0.0:
		return SHOCK_COLOR
	return NO_COLOR


func ignite(seconds: float, dps: float) -> void:
	_burn_timer = maxf(_burn_timer, seconds)
	_burn_dps = maxf(_burn_dps, dps)


# Отброс: крупные поддаются меньше (knock), голем — вообще нет
# ИЗМЕНЕНО 22.12, 05:05 (Никита: «враги иногда телепортируются назад — должно быть видно откидывание»).
# Было: position.z -= m — мгновенный прыжок назад за один кадр = «телепорт».
# Стало: откидывание длится KNOCK_TIME секунд. Каждый кадр (_knock_step) враг летит назад
# с убывающей скоростью (как от удара: быстро, потом тормозит), подлетает дугой над землёй
# и отклоняется корпусом назад. Пока его откидывает — он не идёт и не бьёт.
const KNOCK_TIME := 0.35
var _knock_left := 0.0      # сколько метров ещё пролететь назад
var _knock_t := 0.0         # сколько секунд осталось лететь

func knock_back(meters: float) -> void:
	var m: float = meters * _type.knock
	if m <= 0.0 or _sieging or not _climb.is_empty():
		return
	_knock_left += m
	_knock_t = KNOCK_TIME
	_at_gate = false
	_reset_limbs()


# Один кадр откидывания. Доля пути за кадр = delta / оставшееся время × 2 → путь убывает
# (быстрый старт, плавная остановка). Высота — парабола sin(PI·фаза): вверх и обратно на землю.
func _knock_step(delta: float) -> void:
	var share := clampf(delta / _knock_t * 2.0, 0.0, 1.0)
	var step := _knock_left * share
	position.z -= step
	progress = maxf(progress - step, 0.0)
	_knock_left -= step
	_knock_t -= delta
	var phase := 1.0 - clampf(_knock_t / KNOCK_TIME, 0.0, 1.0)
	_model.position.y = sin(phase * PI) * 0.35        # подлетел
	_model.rotation.x = -sin(phase * PI) * 0.45       # отклонился назад
	_rotate_part("Arm_L", Vector3(-1.2 * sin(phase * PI), 0, 0))   # руки взмахнули
	_rotate_part("Arm_R", Vector3(-1.2 * sin(phase * PI), 0, 0))
	if _knock_t <= 0.0:
		_knock_left = 0.0
		_model.position.y = 0.0
		_model.rotation.x = 0.0
		_dust_at_feet()                                # приземлился — пыль


func stun(seconds: float) -> void:
	_stun_timer = maxf(_stun_timer, seconds)
	_overlay.albedo_color = STUN_COLOR


func shock(seconds: float) -> void:
	_shock_timer = maxf(_shock_timer, seconds)
	if _stun_timer <= 0.0:
		_overlay.albedo_color = SHOCK_COLOR


const SOURCE_COLORS := {
	"gun:cannon": Color(1.0, 0.35, 0.3),     # пушка — красный
	"gun:gatling": Color(1.0, 0.9, 0.35),    # гатлинг — жёлтый
	"gun:mortar": Color(0.85, 0.6, 0.4),     # дробовик — медный
	"gun:flak": Color(0.45, 0.65, 1.0),      # зенитка — синий
	"gun:gauss": Color(0.8, 0.5, 1.0),       # гаусс — фиолетовый
	"gun:flamer": Color(1.0, 0.5, 0.1),      # огнемёт — оранжевый
	"fire": Color(1.0, 0.5, 0.1),            # горение
	"tesla": Color(0.4, 1.0, 0.9),           # тесла — бирюзовый
	"steam": Color(0.95, 0.97, 1.0),         # паровой клапан — белый
	"hero": Color(0.55, 0.9, 1.0),           # ИЗМЕНЕНО 26.12, 00:50: герои — голубой
	"spikes": Color(0.75, 0.75, 0.75),       # шипы стены — серый
}

static var KILLED_BY := {}   # источник урона → сколько добил (сбрасывается в начале боя)

# ЗАНОС (ИЗМЕНЕНО 27.12.2026): _lurch_wait — сколько ещё идёт ровно; _lurch_left — сколько ещё «ведёт»; _lurch_dir — куда (−1/+1).
#   Возвращает сдвиг вбок за этот кадр. Крен тела — плавно к ±0.22 рад, пока заносит, и обратно к 0.
var _lurch_wait := randf_range(1.0, 5.0)
var _lurch_left := 0.0
var _lurch_dir := 1.0
var _lurch_roll := 0.0
func _lurch_step(move: float, delta: float) -> float:
	if _lurch_left > 0.0:
		_lurch_left -= delta
	else:
		_lurch_wait -= delta
		if _lurch_wait <= 0.0:
			_lurch_wait = randf_range(2.0, 5.0)
			_lurch_left = randf_range(0.6, 1.3)
			_lurch_dir = -1.0 if randf() < 0.5 else 1.0
	var on := _lurch_left > 0.0
	_lurch_roll = lerpf(_lurch_roll, (-0.22 * _lurch_dir) if on else 0.0, minf(1.0, delta * 4.0))
	# сам крен применяет _animate_walk (прибавляет _lurch_roll к своему покачиванию)
	return _lurch_dir * move * 0.9 if on else 0.0


# ===============================================================
# БРОНЯ — ЩИТКИ (ИЗМЕНЕНО 29.12.2026, новый блок; Никита: «броня — маленький щиток над зомби, разбивается с анимацией,
#   со звуком "тынь", падает и исчезает; щитков столько, сколько брони — 2, 3, 4, 5; бронированные идут медленнее»).
#   Как работает: у зомби N щитков (armor_plates). Каждый держит ARMOR_PLATE_SHARE его здоровья. Урон сначала бьёт
#   ПОСЛЕДНИЙ щиток в ряду; кончился — щиток трескается → разлетается двумя половинками, звон, искры; остаток урона
#   идёт дальше (в следующий щиток, а когда щитков нет — в здоровье).
#   Чем броню бить: пушка, гаусс, взрывы — как обычно; пулемёт, огнемёт, Тесла, огонь — вполсилы (мелочь по металлу).
#   Скорость: −6 % за каждый щиток (5 щитков = −30 %).
# ===============================================================
const ARMOR_PLATE_SHARE := 0.25
const ARMOR_SLOW_PER_PLATE := 0.06
const ARMOR_WEAK := ["gun:gatling", "gun:flamer", "gun:tesla", "fire"]   # по броне — вполсилы
var armor_plates := 0                 # сколько щитков осталось
var _plate_hp := 0.0                  # прочность текущего (последнего) щитка
var _plate_max := 0.0
var _plate_tier := 1                  # вид щитка: 1 — сталь, 2 — тёмная сталь, 3 — золотистая (самые крепкие)
var _plate_sprites: Array = []        # картинки щитков над головой (слева направо)

# Надеть броню: n щитков (1…5). Зовёт game.gd при появлении зомби.
func set_armor(n: int) -> void:
	armor_plates = clampi(n, 0, 5)
	if armor_plates == 0:
		return
	_plate_tier = 1 if armor_plates <= 2 else (2 if armor_plates <= 4 else 3)
	_plate_max = max_hp * ARMOR_PLATE_SHARE
	_plate_hp = _plate_max
	speed *= 1.0 - ARMOR_SLOW_PER_PLATE * armor_plates
	var top: float = _type.height * _type.scale + (0.75 if _type.bar else 0.45)   # над полоской HP, если она есть
	if _habit == "crawl":
		top = 1.4                                  # ползун низкий — щитки над ним, а не в воздухе
	for i in armor_plates:
		var sp := Sprite3D.new()
		sp.texture = load("res://assets/ui/armor/shield_%d.png" % _plate_tier)
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.pixel_size = 0.0034                     # 128 px ≈ 0.43 м
		sp.no_depth_test = true
		sp.render_priority = 11
		sp.position = Vector3((i - (armor_plates - 1) * 0.5) * 0.4, top, 0)
		add_child(sp)
		_plate_sprites.append(sp)


# Урон по броне. Возвращает, сколько урона прошло дальше, в здоровье.
func _armor_absorb(amount: float, source: String) -> float:
	var weak := source in ARMOR_WEAK
	var left := amount
	while left > 0.0 and armor_plates > 0:
		var hit := left * (0.5 if weak else 1.0)        # сколько этот удар снимает с щитка
		if hit < _plate_hp:
			_plate_hp -= hit
			if _plate_hp < _plate_max * 0.5:            # половина прочности — щиток треснул
				var sp: Sprite3D = _plate_sprites[armor_plates - 1]
				sp.texture = load("res://assets/ui/armor/shield_%d_cracked.png" % _plate_tier)
			Effects.burst(world, global_position + Vector3(0, _type.height * _type.scale, 0), Color(0.85, 0.85, 0.8), 3)
			return 0.0
		left -= _plate_hp / (0.5 if weak else 1.0)      # щиток кончился — остаток урона идёт дальше
		_break_plate()
	return left


# Последний щиток разбит: две половинки разлетаются в стороны, крутятся, падают и тают; искры и «тынь».
func _break_plate() -> void:
	armor_plates -= 1
	var sp: Sprite3D = _plate_sprites.pop_back()
	var pos := sp.global_position
	sp.queue_free()
	Effects.play_sound("armor_break")
	Effects.burst(world, pos, Color(1.0, 0.9, 0.6), 10)
	for side in 2:
		var half := Sprite3D.new()
		half.texture = load("res://assets/ui/armor/shield_%d_half%d.png" % [_plate_tier, side])
		half.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		half.pixel_size = 0.0034
		half.no_depth_test = true
		half.render_priority = 11
		world.add_child(half)
		half.global_position = pos
		var dir := -1.0 if side == 0 else 1.0
		var tw := half.create_tween().set_parallel(true)
		tw.tween_property(half, "global_position", pos + Vector3(dir * 0.6, 0.3, 0), 0.18).set_ease(Tween.EASE_OUT)
		tw.tween_property(half, "rotation:z", dir * -1.6, 0.6)
		tw.chain().tween_property(half, "global_position:y", pos.y - 2.0, 0.42).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(half, "modulate:a", 0.0, 0.42)
		tw.chain().tween_callback(half.queue_free)
	if armor_plates > 0:
		_plate_hp = _plate_max
	speed /= 1.0 - ARMOR_SLOW_PER_PLATE * (armor_plates + 1)   # без щитка — чуть легче идти
	speed *= 1.0 - ARMOR_SLOW_PER_PLATE * armor_plates


func take_damage(amount: float, source: String = "") -> void:
	if _dead:
		return
	if source.begins_with("gun") and _shock_timer > 0.0:   # ИЗМЕНЕНО 05:50: теперь «gun:<башня>»
		amount *= 1.25
	if armor_plates > 0:                                    # ИЗМЕНЕНО 29.12.2026: сначала броня
		amount = _armor_absorb(amount, source)
		if amount <= 0.0:
			return
	hp -= amount
	# ИЗМЕНЕНО 05:50: цвет цифры — по тому, КТО попал (своя краска у каждой башни, как акцент башни
	# в задании ChatGPT). Горение — мелкие оранжевые цифры (тикает часто).
	var number_color: Color = SOURCE_COLORS.get(source, Color(1, 0.9, 0.4))
	var number_size := 72
	if source == "fire":
		number_size = 48
	Effects.damage_number(world, global_position + Vector3(0, _type.height * _type.scale * 0.8, 0), amount, number_color, number_size)
	# Вспышка: плёнка поверх модели на миг белая, потом обратно
	_overlay.albedo_color = Color(1, 1, 1, 0.6)
	create_tween().tween_property(_overlay, "albedo_color", _current_color(), 0.15)
	_update_hp_bar()
	if hp <= 0.0:
		# ИЗМЕНЕНО 27.12.2026 (Никита: «монстры иногда умирают сами по себе»): запоминаем, ЧТО добило —
		#   статистика по источникам смерти за бой (KILLED_BY), чтобы найти «невидимый» урон.
		KILLED_BY[source] = KILLED_BY.get(source, 0) + 1
		_die()
		return
	# ИЗМЕНЕНО 26.12.2026, 13:25: вздрагивает от заметного попадания (от 6 % здоровья) не чаще раза в 1.6 с, иначе пулемёт держал бы его на месте.
	#   Огонь, шипы, летуны, бронированные и те, кто уже бьёт стену или стреляет, — без остановки.
	if amount >= max_hp * 0.06 and _flinch_cd <= 0.0 and not flying and not _at_gate and not _sieging and _climb.is_empty() \
			and kind != "golem" and source not in ["fire", "spikes"]:
		_flinch_t = FLINCH
		_flinch_cd = 1.6


# ===============================================================
# СМЕРТЬ — у каждого вида своя анимация
# ===============================================================
func _die() -> void:
	_dead = true
	_climb_fall()                  # был на машине — тело скатится на землю
	remove_from_group("enemies")   # сразу: башни больше не целятся
	remove_from_group("enemies_leaving")
	died.emit(self)                # опыт — сразу, анимация — потом
	if _bar_root:
		_bar_root.visible = false  # ИЗМЕНЕНО 04:15: мёртвому полоска HP не нужна
	_overlay.albedo_color = NO_COLOR
	# ИЗМЕНЕНО 24.12, 03:30 (Никита: «кровь падает; примерно 50 на 50 — их просто разрывает на куски»):
	#   у КАЖДОГО — фонтан крови. Наземных пеших (не летун, не голем-броня, не раздутый) в половине
	#   случаев РАЗРЫВАЕТ: модель исчезает сразу, во все стороны летят куски (_gib).
	_blood_spray()
	if not flying and kind in ["goblin", "orc", "cyclops", "catapult"] and randf() < 0.5:
		_gib()
		return
	# ИЗМЕНЕНО 27.12.2026, 23:45 (Никита: «зомби очень долго пропадают — пусть сразу пропадают, и в бою, и в вылазках»):
	#   больше никаких трупов, которые 4 секунды лежат и уходят под землю. Убит → короткий «хлоп» (0.15 с)
	#   и исчезает. Плюс это ускоряет бой: мёртвые не висят в сцене и не рисуются (было до 40 тел сразу).
	if kind == "trebuchet":
		_acid_pop()
	_vanish()
	return
	if _anim:
		# ИЗМЕНЕНО 23.12, 18:30 (Mixamo): смерть — записанное падение актёра (death или dying, случайно)
		if kind == "trebuchet":
			_acid_pop()
		# ИЗМЕНЕНО 25.12, 00:55 (Никита: «ползающие умирают — встают и падают; так не надо: они просто роняют
		#   голову и руки и умирают»): у ползуна своя смерть — без записанного падения (там актёр стоит).
		if _walk_anim.begins_with("crawl"):
			_crawl_death()
			return
		_skinned_death(kind in ["cyclops", "golem", "trebuchet"])
		return
	match kind:
		"golem":
			# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): бронированный: пластины Rock_* слетают, сам падает
			_shed_plates()
			_living_death(true)
		"cyclops":
			_living_death(true)    # ИЗМЕНЕНО 04:15: было _topple() — падал как доска
		"harpy":
			_fall_from_sky()
		"trebuchet":
			_acid_pop()            # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): раздутый лопается облаком кислоты
			_living_death(true)
		"catapult":
			_living_death(false)   # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): плевун умирает как человек
		_:
			_living_death(false)   # ИЗМЕНЕНО 04:15: гоблин, орк — было _goblin_fall() («игрушечно»)


# ГОЛЕМ РАССЫПАЕТСЯ. Идея: каждый камень (MeshInstance3D) отцепляем от голема и вешаем прямо в мир,
# сохранив его мировое положение (global_transform). Потом каждому даём свою траекторию:
#   — по горизонтали: разлёт от центра голема наружу (случайная сила);
#   — по вертикали: вверх и вниз до земли (две части твина — «подбросило и упало»);
#   — вращение: случайное кувыркание.
# Через 2 секунды камни уходят под землю и удаляются. Плюс пыль, звук обвала, тряска камеры.
func _crumble() -> void:
	Effects.play_sound("crumble")
	if world.has_method("_shake_camera"):
		world._shake_camera(0.3, 0.6)
	var center := global_position
	for mesh in _meshes:
		var xform := mesh.global_transform
		mesh.get_parent().remove_child(mesh)
		world.add_child(mesh)
		mesh.global_transform = xform
		var start := mesh.global_position
		var out := Vector3(start.x - center.x, 0, start.z - center.z)
		if out.length() < 0.1:
			out = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		out = out.normalized() * randf_range(0.8, 2.5)
		var peak := start.y + randf_range(0.3, 1.2)
		var t := randf_range(0.6, 0.9)
		var fly := mesh.create_tween().set_parallel(true)
		fly.tween_property(mesh, "global_position:x", start.x + out.x, t)
		fly.tween_property(mesh, "global_position:z", start.z + out.z, t)
		fly.tween_property(mesh, "rotation", mesh.rotation + Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)), t)
		var up_down := mesh.create_tween()
		up_down.tween_property(mesh, "global_position:y", peak, t * 0.35).set_ease(Tween.EASE_OUT)
		up_down.tween_property(mesh, "global_position:y", 0.25, t * 0.65).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		up_down.tween_interval(2.0)
		up_down.tween_property(mesh, "global_position:y", -1.5, 1.2)   # уходят под землю
		up_down.tween_callback(mesh.queue_free)
	Effects.puff(world, center + Vector3(0, 1.0, 0), Vector3.UP, Color(0.55, 0.52, 0.48), 16, 0.6, 1.6)
	Effects.burst(world, center + Vector3(0, 1.5, 0), Color(0.42, 0.4, 0.37), 20, 0.2)
	queue_free()


# ИЗМЕНЕНО (новая функция): ГОБЛИН ПАДАЕТ и лежит трупиком.
#   1. Отлетает чуть назад от удара (0.4 м) и опрокидывается на спину или на бок — направление
#      случайное, поэтому трупы лежат по-разному, а не одинаково «по линейке».
#   2. При ударе о землю — маленький подскок (TRANS_BOUNCE) и облачко пыли.
#   3. Лежит 4 секунды, потом медленно уходит в землю и исчезает.
# Ноги/руки при этом замирают в последней позе — так поза выглядит естественнее.
const CORPSE_TIME := 4.0


# ИЗМЕНЕНО 27.12.2026, 23:45: МГНОВЕННОЕ ИСЧЕЗНОВЕНИЕ убитого.
#   1) звук смерти и зелёные брызги;
#   2) за 0.15 с тело чуть подпрыгивает и сжимается в точку (scale → 0.05) — глаз видит «хлоп», а не мигание;
#   3) queue_free — узел удаляется из сцены.
func _vanish() -> void:
	Effects.play_sound("enemy_death")
	Effects.burst(world, global_position + Vector3(0, 0.9 * scale.y, 0), Color(0.33, 0.48, 0.18), 8, 0.1)
	var t := create_tween().set_parallel(true)
	t.tween_property(self, "scale", scale * 0.05, 0.15).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	t.tween_property(self, "position:y", position.y + 0.3, 0.15)
	t.chain().tween_callback(queue_free)


func _goblin_fall() -> void:
	Effects.play_sound("enemy_death")
	Effects.burst(world, global_position + Vector3(0, 0.8, 0), Color(0.33, 0.48, 0.18), 6, 0.08)
	var fall := Vector3(-PI / 2, 0, randf_range(-0.6, 0.6))      # на спину, чуть с поворотом
	if randf() < 0.4:
		fall = Vector3(randf_range(-0.3, 0.3), 0, PI / 2 * (1 if randf() < 0.5 else -1))  # на бок
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_model, "rotation", fall, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:z", position.z - 0.4, 0.3).set_ease(Tween.EASE_OUT)  # -Z = назад от стены
	tween.tween_property(_model, "position:y", 0.15, 0.45)
	tween.chain().tween_callback(_dust_at_feet)
	tween.chain().tween_interval(CORPSE_TIME)
	tween.chain().tween_property(_model, "position:y", -1.2, 1.5).set_ease(Tween.EASE_IN)   # уходит в землю
	tween.chain().tween_callback(queue_free)


# ===============================================================
# ИЗМЕНЕНО 22.12, 04:15 (отзыв Никиты: «умирают как игрушки — просто падают»).
# ЖИВАЯ СМЕРТЬ в 4 фазы (как в фильмах/играх, «анимация смерти» = история из нескольких кадров):
#   1) УДАР: отшатнулся назад, руки вскинуты (0.15 с, быстро — от попадания)
#   2) ПОДКОСИЛИСЬ НОГИ: тело оседает, колени (ноги) сгибаются вперёд, голова-корпус клонится (0.35 с)
#   3) ПАДЕНИЕ: валится назад или лицом вперёд, УСКОРЯЯСЬ (EASE_IN — как под тяжестью),
#      удар о землю — один небольшой отскок, а не «попрыгунчик» (TRANS_BOUNCE убран)
#   4) ОБМЯК: руки и ноги разбросаны в стороны, лежит; потом медленно уходит в землю.
# heavy = тяжёлый (циклоп): всё медленнее, сначала падает НА КОЛЕНИ, удар о землю трясёт камеру.
# ===============================================================
func _living_death(heavy: bool) -> void:
	Effects.play_sound("enemy_death")
	Effects.burst(world, global_position + Vector3(0, 0.8 * scale.y, 0), Color(0.33, 0.48, 0.18), 6, 0.08)
	var k := 1.8 if heavy else 1.0                     # во сколько раз медленнее
	var backward := randf() < 0.6                      # 60% — навзничь, 40% — лицом вперёд
	var fall_x := -PI / 2 if backward else PI / 2
	var side := randf_range(-0.35, 0.35)               # чуть заваливается вбок — не идеально ровно
	var t := create_tween()
	# 1) удар — отшатнулся
	t.tween_method(_death_pose.bind(-0.3, -1.6, 0.0, 0.0, 0.0), 0.0, 1.0, 0.15 * k).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "position:z", position.z - 0.35, 0.2 * k).set_ease(Tween.EASE_OUT)
	# 2) ноги подкосились — оседает (тяжёлый — прямо на колени)
	t.tween_method(_death_pose.bind(0.25 if heavy else 0.15, 0.4, 1.1 if heavy else 0.7, 0.45 if heavy else 0.25, side * 0.3), 0.0, 1.0, 0.35 * k).set_trans(Tween.TRANS_SINE)
	if heavy:
		t.tween_callback(_dust_at_feet)
		t.tween_interval(0.35)                          # постоял на коленях
	# 3) падение с ускорением
	t.tween_method(_death_pose.bind(fall_x * 1.06, 0.0, 0.3, 0.35 if heavy else 0.2, side), 0.0, 1.0, 0.45 * k).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(_death_impact.bind(heavy, backward))
	# маленький отскок от земли (6% поворота) и 4) обмяк — руки/ноги в стороны
	t.tween_method(_death_pose.bind(fall_x, 0.0, 0.15, 0.3 if heavy else 0.18, side, 0.7), 0.0, 1.0, 0.25 * k).set_trans(Tween.TRANS_SINE)
	t.tween_interval(CORPSE_TIME)
	t.tween_property(_model, "position:y", -2.5 if heavy else -1.2, 1.5).set_ease(Tween.EASE_IN)   # уходит в землю
	t.tween_callback(queue_free)


# ИЗМЕНЕНО 23.12, 18:30 (Mixamo): смерть зомби Mixamo: анимация падения, лёгкий откат назад от удара, брызги,
# полежал CORPSE_TIME секунд — и ушёл под землю.
func _skinned_death(heavy: bool) -> void:
	Effects.play_sound("enemy_death")
	Effects.burst(world, global_position + Vector3(0, 1.0, 0), Color(0.33, 0.48, 0.18), 6, 0.08)
	_model.rotation = Vector3.ZERO
	var anim_name := "death" if randf() < 0.5 else "dying"
	_play(anim_name, 0.1, 0.8 if heavy else 1.0)
	var length := _anim.get_animation(anim_name).length / _anim.speed_scale
	var t := create_tween()
	t.tween_property(self, "position:z", position.z - 0.4, 0.25).set_ease(Tween.EASE_OUT)
	t.tween_interval(maxf(length - 0.25, 0.1))
	t.tween_callback(func():
		_anim.pause()                        # замер в последнем кадре — лежит
		if heavy:
			_dust_at_feet())
	t.tween_interval(CORPSE_TIME)
	t.tween_property(_model, "position:y", -2.5 if heavy else -1.5, 1.5).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)


# ИЗМЕНЕНО 25.12, 00:55: СМЕРТЬ ПОЛЗУНА — он и так лежит, поэтому просто «обмякает»:
#   1) анимация ползания замирает на текущем кадре (_anim.pause) — тело остаётся в позе на земле;
#   2) за 0.5 с голова падает лицом вниз, руки опускаются и разъезжаются в стороны (повороты костей
#      скелета ДОБАВЛЯЮТСЯ к замершей позе — умножение кватернионов: поза × поворот);
#   3) тело чуть оседает к земле. Потом, как у всех, — полежал и ушёл под землю.
const CRAWL_DROP := {"mixamorig_Head": Vector3(0.7, 0, 0), "mixamorig_Neck": Vector3(0.35, 0, 0),
	"mixamorig_LeftArm": Vector3(0, 0, 0.6), "mixamorig_RightArm": Vector3(0, 0, -0.6),
	"mixamorig_LeftForeArm": Vector3(0, 0, 0.4), "mixamorig_RightForeArm": Vector3(0, 0, -0.4)}

func _crawl_death() -> void:
	Effects.play_sound("enemy_death")
	_anim.pause()
	var start := {}                                   # кость → поворот в замершей позе
	if _skel:
		for b in CRAWL_DROP:
			var i := _skel.find_bone(b)
			if i >= 0:
				start[i] = [_skel.get_bone_pose_rotation(i), CRAWL_DROP[b]]
	var t := create_tween()
	t.set_parallel(true)
	t.tween_method(func(k: float):
		for i in start:
			var e: Vector3 = start[i][1] * k
			_skel.set_bone_pose_rotation(i, start[i][0] * Quaternion.from_euler(e)), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_model, "position:y", _model.position.y - 0.08, 0.5)
	t.chain().tween_interval(CORPSE_TIME)
	t.chain().tween_property(_model, "position:y", -1.5, 1.5).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(queue_free)


# Поза умирающего (плавный переход t: 0 → 1 из текущей позы):
#   body  — наклон всего тела (− назад, + вперёд; ±PI/2 = лежит)
#   arms  — руки (− вверх, + вниз)
#   legs  — ноги согнуты вперёд («колени»)
#   sink  — насколько тело осело (доля роста)
#   roll  — завал вбок;  limp — руки/ноги разбросаны в стороны (обмяк)
var _dp_from := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var _dp_now := PackedFloat32Array([0, 0, 0, 0, 0, 0])

func _death_pose(t: float, body: float, arms: float, legs: float, sink: float, roll: float, limp: float = 0.0) -> void:
	if t == 0.0:
		_dp_from = _dp_now.duplicate()
		_dp_from[0] = _model.rotation.x                 # начинаем с той позы, в которой его убили
	var goal := [body, arms, legs, sink, roll, limp]
	for i in 6:
		_dp_now[i] = lerpf(_dp_from[i], goal[i], t)
	_model.rotation.x = _dp_now[0]
	_model.rotation.z = _dp_now[4]
	_model.position.y = -_dp_now[3] * 0.8
	_rotate_part("Arm_L", Vector3(_dp_now[1], 0, -_dp_now[5]))
	_rotate_part("Arm_R", Vector3(_dp_now[1] * 0.8, 0, _dp_now[5]))
	_rotate_part("Leg_L", Vector3(_dp_now[2], 0, -_dp_now[5] * 0.4))
	_rotate_part("Leg_R", Vector3(_dp_now[2] * 0.7, 0, _dp_now[5] * 0.4))


# Удар тела о землю: пыль туда, куда упал (голова далеко от ног), тяжёлый — звук и тряска
func _death_impact(heavy: bool, backward: bool) -> void:
	var dir := -1.0 if backward else 1.0
	var h: float = _type.height * 0.6
	Effects.puff(world, global_position + Vector3(0, 0.2, dir * h), Vector3.UP, Color(0.55, 0.5, 0.4), 10 if heavy else 5, 0.4 if heavy else 0.25, 1.1)
	if heavy:
		Effects.play_sound("big_hit")
		if world.has_method("_shake_camera"):
			world._shake_camera(0.15, 0.3)


func _dust_at_feet() -> void:
	Effects.puff(world, global_position + Vector3(0, 0.2, 0), Vector3.UP, Color(0.55, 0.5, 0.4), 4, 0.25, 0.8)


# ЦИКЛОП ПАДАЕТ НАВЗНИЧЬ: поворот на 90° назад вокруг X, удар о землю (пыль, звук), потом уходит в землю.
func _topple() -> void:
	Effects.play_sound("enemy_death")
	var tween := create_tween()
	tween.tween_property(_model, "rotation:x", -PI / 2, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_topple_hit)
	tween.tween_interval(1.2)
	tween.tween_property(_model, "position:y", -2.0, 1.0)
	tween.tween_callback(queue_free)


func _topple_hit() -> void:
	Effects.play_sound("big_hit")
	Effects.puff(world, global_position + Vector3(0, 0.3, -1.5), Vector3.UP, Color(0.6, 0.55, 0.45), 10, 0.45, 1.2)


# ГАРПИЯ ПАДАЕТ С НЕБА, кувыркаясь, и выбивает облачко перьев о землю.
func _fall_from_sky() -> void:
	Effects.play_sound("enemy_death")
	Effects.burst(world, global_position, Color(0.4, 0.28, 0.35), 10, 0.1)
	var tween := create_tween()
	tween.tween_property(self, "position:y", 0.2, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(_model, "rotation", Vector3(2.5, 0, 6.0), 0.7)
	tween.tween_callback(_feathers_on_ground)
	tween.tween_property(self, "scale", Vector3(1, 0.05, 1), 0.3)
	tween.tween_callback(queue_free)


# ===============================================================
# ИЗМЕНЕНО (21:20): ГАРПИЯ-БОМБАРДИРОВЩИК
# ===============================================================
# ИЗМЕНЕНО 25.12, 19:30 (ChatGPT, задание 4, часть C): вместо чугунного ядра — КИСЛОТНЫЙ ПУЗЫРЬ (fx/harpy_drop.png).
#   Картинку рисует Effects.acid_sac — та же функция делает и падающий пузырь, поэтому они одинаковые.
func _build_bomb() -> void:
	_bomb = Effects.acid_sac(0.5)
	_bomb.position = Vector3(0, -0.5, 0.05)
	_model.add_child(_bomb)
	_skin_harpy()


# КОЖА ЛЕТУНА: на части модели с материалом «Skin» и «Web» (перепонка крыла) кладём текстуру больной кожи.
#   Триплан: у модели нет развёртки, картинка проецируется с трёх сторон. НЕ по мировым координатам
#   (world_triplanar выключен), иначе при полёте узор «плыл» бы по телу.
#   Материалы общие на всех летунов (static) — не плодим новые на каждого.
static var _harpy_mats := {}

func _skin_harpy() -> void:
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == _bomb or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var old := mi.mesh.surface_get_material(i)
			if old == null or not old.resource_name in ["Skin", "Web"]:
				continue
			if not _harpy_mats.has(old.resource_name):
				var m := StandardMaterial3D.new()
				m.albedo_texture = load("res://assets/textures/tex_harpy_skin.png")
				m.normal_enabled = true
				m.normal_texture = load("res://assets/textures/tex_harpy_skin_n.png")
				m.albedo_color = Color(1.25, 1.1, 1.05) if old.resource_name == "Skin" else Color(1.0, 0.75, 0.8)
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 0.9
				m.roughness = 0.75
				m.cull_mode = BaseMaterial3D.CULL_DISABLED       # крыло тонкое — видно с обеих сторон
				_harpy_mats[old.resource_name] = m
			mi.set_surface_override_material(i, _harpy_mats[old.resource_name])


# ИЗМЕНЕНО (решение Никиты 23:40): ВСЕ гарпии несут ядро. Летит к случайной точке стены
# (чаще — к башне), бросает ядро, КАК ТОЛЬКО оказалась над стеной, и летит дальше —
# вперёд или вбок, куда придётся. Ядро падает на башню (если под ней башня) или на стену.
func _pick_tower() -> void:
	var towers := get_tree().get_nodes_in_group("heroes")
	if not towers.is_empty() and randf() < 0.6:
		_target_tower = towers.pick_random()
		target_x = _target_tower.global_position.x
	else:
		_target_tower = null
		target_x = randf_range(-6.5, 6.5)            # просто над стеной
	_escape_x = target_x + randf_range(-7.0, 7.0)  # куда полетит после броска — случайно


func _harpy_fly(delta: float) -> void:
	if not _dropped:
		position.y = move_toward(position.y, BOMB_HEIGHT, delta * 1.5)
		if is_instance_valid(_target_tower) and _target_tower.is_in_group("heroes"):
			target_x = _target_tower.global_position.x
		# Над стеной? Z стены в этом X — у game.gd (_arc_z); stop_z — где наземные упираются в стену
		if position.z >= stop_z + BOMB_LEAD:
			_drop_bomb()
	else:
		target_x = _escape_x
		position.y = move_toward(position.y, BOMB_HEIGHT + 2.0, delta * 2.0)
		if position.z >= ESCAPE_Z:
			queue_free()             # улетела за край экрана


# Бросок: ядро падает вниз под гарпией. Под ней башня (ближе BOMB_HIT_RADIUS) — урон башне,
# иначе — урон стене и вмятина (решает Effects._bomb_landed).
func _drop_bomb() -> void:
	_dropped = true
	_bomb.visible = false
	remove_from_group("enemies")    # после броска гарпия «вне боя» — волна не ждёт, пока она улетит
	add_to_group("enemies_leaving") # но зенитка ещё может её сбить (см. hero.gd → _find_target)
	var wall_top: float = world.get("WALL_TOP") if world.get("WALL_TOP") != null else 3.0
	var wall_z: float = world._arc_z(position.x, world.ARC_R) if world.has_method("_arc_z") else stop_z + 1.0
	var land := Vector3(position.x + randf_range(-0.3, 0.3), wall_top, wall_z + randf_range(-0.5, 0.5))
	# Какая башня ближе всего к месту падения
	var hit_tower = null
	for t in get_tree().get_nodes_in_group("heroes"):
		if Vector2(land.x - t.global_position.x, land.z - t.global_position.z).length() < Effects.BOMB_HIT_RADIUS:
			hit_tower = t
			land.y = t.global_position.y + 1.0
	Effects.drop_bomb(world, _bomb.global_position, land, hit_tower, BOMB_DAMAGE, gate, wall_top)


# ИЗМЕНЕНО (новая функция): гарпия улетает обратно в лес (опыта за неё не дают)
func _fly_away() -> void:
	if _dead:
		return
	_dead = true
	remove_from_group("enemies")
	# ИЗМЕНЕНО (21:21): не разворачивается — улетает ВПЕРЁД над замком и вбок
	var tween := create_tween()
	var side := 6.0 if randf() < 0.5 else -6.0
	tween.tween_property(self, "position", position + Vector3(side, 4, 14), 2.5).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


func _feathers_on_ground() -> void:
	Effects.burst(world, global_position + Vector3(0, 0.2, 0), Color(0.55, 0.4, 0.45), 12, 0.08)


# ИЗМЕНЕНО 23.12, 01:50 (Last Wall):
# СЛЕТАЮТ ПЛАСТИНЫ БРОНИ. Берём только части с именем Rock_* (нагрудник, наплечники, наколенники),
# отцепляем их от зомби и кидаем в мир — как камни голема в _crumble, только без удаления самого врага.
# Остальное тело падает «живой смертью».
func _shed_plates() -> void:
	Effects.play_sound("crumble")
	var center := global_position
	for item in _meshes.duplicate():
		var mesh := item as MeshInstance3D   # duplicate() теряет тип — указываем явно
		if not String(mesh.name).begins_with("Rock_"):
			continue
		_meshes.erase(mesh)
		var xform := mesh.global_transform
		mesh.get_parent().remove_child(mesh)
		world.add_child(mesh)
		mesh.global_transform = xform
		mesh.material_overlay = null
		var start := mesh.global_position
		var out := Vector3(start.x - center.x, 0, start.z - center.z)
		if out.length() < 0.1:
			out = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		out = out.normalized() * randf_range(0.8, 1.8)
		var t := randf_range(0.5, 0.8)
		var fly := mesh.create_tween().set_parallel(true)
		fly.tween_property(mesh, "global_position:x", start.x + out.x, t)
		fly.tween_property(mesh, "global_position:z", start.z + out.z, t)
		fly.tween_property(mesh, "rotation", mesh.rotation + Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)), t)
		var up_down := mesh.create_tween()
		up_down.tween_property(mesh, "global_position:y", start.y + randf_range(0.3, 0.9), t * 0.35).set_ease(Tween.EASE_OUT)
		up_down.tween_property(mesh, "global_position:y", 0.08, t * 0.65).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		up_down.tween_interval(CORPSE_TIME)
		up_down.tween_property(mesh, "global_position:y", -1.0, 1.2)
		up_down.tween_callback(mesh.queue_free)


# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): РАЗДУТЫЙ ЛОПАЕТСЯ: зелёные брызги и облако кислоты.
func _acid_pop() -> void:
	var c := global_position + Vector3(0, 1.6, 0)
	Effects.burst(world, c, ACID_COLOR, 26, 0.18)
	Effects.puff(world, c, Vector3.UP, Color(0.45, 0.7, 0.2), 10, 0.5, 1.4)
	Effects.play_sound("big_hit")


const ACID_COLOR := Color(0.49, 1.0, 0.23)   # #7CFF3A — цвет заразы во всей игре


# ===============================================================
# ИЗМЕНЕНО (23:40, новый раздел): КАТАПУЛЬТА ГОБЛИНОВ
# ===============================================================
# ИЗМЕНЕНО (решение Никиты 23:47): осадными машинами управляют ОРКИ (не гоблины).
# Катапульту толкают 2 орка, требушет — 3 орка (позади рамы).
func _build_crew() -> void:
	# ИЗМЕНЕНО 22.12, 04:20 (Никита: «катапультами и требушетом должны управлять орки»).
	# Орки были, но стояли ЗА рамой и с камеры их было не видно. Теперь они идут ПО БОКАМ машины
	# (их видно сверху), крупнее, толкают раму руками и шагают (ноги — как у обычных врагов).
	# Позиции — в координатах модели машины (у неё свой масштаб _type.scale, поэтому делим на него).
	var spots: Array = [Vector3(-1.25, 0, 0.6), Vector3(1.25, 0, 0.6)] if kind == "catapult" \
		else [Vector3(-1.7, 0, 1.4), Vector3(1.7, 0, 1.4), Vector3(-1.7, 0, -0.6), Vector3(1.7, 0, -0.6)]
	for spot in spots:
		var g: Node3D = MODELS.orc.instantiate()
		g.position = spot
		g.scale = Vector3.ONE * (0.95 / _type.scale)        # в мире орк-толкач ≈ 0.95 обычного орка
		g.rotation.y = PI                                   # смотрит туда же, куда едет машина
		_model.add_child(g)
		g.set_meta("phase", randf() * TAU)
		for m in g.find_children("*", "MeshInstance3D", true, false):
			m.set_meta("rest_rot", m.rotation)
			m.material_overlay = _overlay                   # подсветка попадания — и на орках
		_crew.append(g)


# ИЗМЕНЕНО 04:20: шаг орка-толкача. walking = машина едет (ноги шагают, руки упёрты вперёд в раму),
# иначе стоят у машины и «работают» (крутят ворот — руки ходят по кругу).
func _crew_animate(walking: bool) -> void:
	for g in _crew:
		var ph: float = _time * (7.0 if walking else 3.0) + g.get_meta("phase")
		var sw := sin(ph)
		for m in g.find_children("*", "MeshInstance3D", true, false):
			var rest: Vector3 = m.get_meta("rest_rot")
			match String(m.name):
				"Leg_L": m.rotation = rest + Vector3((sw * 0.6) if walking else 0.0, 0, 0)
				"Leg_R": m.rotation = rest + Vector3((-sw * 0.6) if walking else 0.0, 0, 0)
				"Arm_L": m.rotation = rest + (Vector3(-1.3 + sw * 0.1, 0, 0) if walking else Vector3(-0.9 + sin(ph) * 0.6, 0, 0))
				"Arm_R": m.rotation = rest + (Vector3(-1.3 - sw * 0.1, 0, 0) if walking else Vector3(-0.9 + cos(ph) * 0.6, 0, 0))
		g.rotation.x = -0.25 if walking else 0.0              # налегли на раму всем телом
		g.position.y = absf(sw) * 0.06 if walking else 0.0


# Едет к стене; колёса крутятся, гоблины подпрыгивают. За SIEGE_DISTANCE до стены — встаёт.
func _catapult_roll(delta: float) -> void:
	# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): у плевуна/раздутого нет колёс — цикл ничего не найдёт, его оставили для старых машин
	for k in 4:
		var wheel := _part("Wheel_%d" % k)
		if wheel:
			# ИЗМЕНЕНО 22.12, 05:05 (Никита: «колёса крутятся горизонтально, как волчок»).
			# Было: rotate_object_local(UP) — вокруг «своей» оси Y, но Blender при экспорте применил
			# повороты, и своя ось Y колеса стала вертикальной → колесо вертелось как волчок.
			# Стало: вращаем в осях машины вокруг X — это ось-поперечина, на которой сидят колёса.
			# Знак +: верх колеса уходит вперёд (+Z), как у колеса, катящегося по земле.
			wheel.rotate(Vector3.RIGHT, speed * delta / 0.35)
	_crew_animate(true)        # ИЗМЕНЕНО 04:20: орки шагают и толкают (у зомби _crew пуст — ничего не делает)
	# ИЗМЕНЕНО 22.12, 04:50 (решение Никиты): дальность — в ДОЛЯХ поля, а не в метрах.
	# Поле = от места появления (_start_z, край леса) до стены (stop_z).
	# Катапульта встаёт на 1/4 поля от стены, требушет — на половине поля.
	var field: float = stop_z - _start_z
	var share := 0.5 if kind == "trebuchet" else 0.25
	var arrived := position.z >= stop_z - field * share
	# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «зомби стреляют внутри предметов, а не на дороге»): встаёт стрелять только на чистом месте.
	#   Рядом машина или бочка — идёт дальше, пока не найдёт свободную землю (но не ближе 5 м к стене).
	if arrived and position.z < stop_z - 5.0 and Blockers.push_out(Vector2(position.x, position.z), 1.1) != Vector2.ZERO:
		arrived = false
	if arrived:
		_sieging = true
		_attack_timer = 1.5                      # катапульте — быстро поставить
		_reset_limbs()                           # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): остановился — встал ровно
		_model.position.y = 0.0
		_model.rotation = Vector3.ZERO
		for g in _crew:
			g.position.y = 0.0
		if kind == "trebuchet":
			_attack_timer = TREBUCHET_SETUP
			_trebuchet_setup()


# Выстрел: рычаг резко взлетает вперёд, валун летит дугой в случайную точку стены/башню,
# рычаг медленно взводится обратно (гоблины крутят ворот).
func _catapult_fire() -> void:
	var arm := _part("Arm")
	if arm == null:
		_spit_acid()     # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): у зомби нет рычага — он плюёт сам
		return
	var tw := create_tween()
	tw.tween_method(func(a): _rotate_part("Arm", Vector3(a, 0, 0)), 0.0, -2.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_launch_boulder)
	tw.tween_method(func(a): _rotate_part("Arm", Vector3(a, 0, 0)), -2.0, 0.0, 2.5).set_trans(Tween.TRANS_SINE)
	Effects.play_sound("wall_hit")


# ТРЕБУШЕТ СОБИРАЮТ: рычаг медленно поднимается (взводят), гоблины стучат молотками, летит пыль.
# Всё это время его можно разбить — он не стреляет, пока не закончится TREBUCHET_SETUP.
func _trebuchet_setup() -> void:
	if _part("Arm") == null:
		_bloat_up()      # ИЗМЕНЕНО 23.12, 01:50 (Last Wall): раздутый не собирает машину, а раздувается
		return
	_rotate_part("Arm", Vector3(0.9, 0, 0))     # сначала рычаг опущен вперёд (не готов)
	var tw := create_tween()
	tw.tween_method(func(a): _rotate_part("Arm", Vector3(a, 0, 0)), 0.9, 0.0, TREBUCHET_SETUP - 0.5)
	for g in _crew:
		var hop: Tween = g.create_tween().set_loops(int(TREBUCHET_SETUP / 0.6))
		hop.tween_property(g, "position:y", 0.15, 0.3)
		hop.tween_property(g, "position:y", 0.0, 0.3)
		hop.tween_callback(func():
			if not _dead:
				Effects.puff(world, g.global_position + Vector3(0, 0.3, 0), Vector3.UP, Color(0.6, 0.55, 0.45), 1, 0.2, 0.6))


# ИЗМЕНЕНО 23.12, 01:50 (Last Wall):
# ПЛЕВОК КИСЛОТОЙ (плевун и раздутый). Как бросок, но телом:
#   1) запрокинул голову и корпус назад, руки в стороны (набирает кислоту) — 0.5 с;
#   2) резкий рывок вперёд — в этот момент вылетает сгусток (_launch_boulder);
#   3) медленно выпрямился.
# Наклон делаем поворотом всей модели вокруг X (_model.rotation.x): минус — назад, плюс — вперёд.
func _spit_acid() -> void:
	var big := kind == "trebuchet"
	if _anim:
		_play("scream", 0.15)   # ИЗМЕНЕНО 23.12, 18:30 (Mixamo): набирает кислоту — запрокидывается с криком
	var tw := create_tween()
	tw.tween_property(_model, "rotation:x", -0.45, 0.5).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(_set_both_arms, 0.0, -0.9, 0.5)
	tw.tween_property(_model, "rotation:x", 0.35, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_launch_boulder)
	tw.tween_callback(func(): Effects.burst(world, global_position + Vector3(0, 2.6 if big else 2.0, 0.6), ACID_COLOR, 8, 0.1))
	tw.tween_property(_model, "rotation:x", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(_set_both_arms, -0.9, 0.0, 0.8)
	Effects.play_sound("hiss")


# РАЗДУТЫЙ НАБИРАЕТ КИСЛОТУ: TREBUCHET_SETUP секунд пульсирует (дышит), с каждым вдохом чуть
# больше, по нему бегают зелёные брызги. Пока раздувается — не плюёт, его можно убить.
func _bloat_up() -> void:
	var base := _model.scale
	var tw := create_tween().set_loops(int(TREBUCHET_SETUP / 1.2))
	tw.tween_property(_model, "scale", base * Vector3(1.12, 1.03, 1.12), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_model, "scale", base, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		if not _dead:
			Effects.burst(world, global_position + Vector3(0, 1.4, 0.4), ACID_COLOR, 3, 0.06))


func _launch_boulder() -> void:
	if _dead:
		return
	var wall_top: float = world.get("WALL_TOP") if world.get("WALL_TOP") != null else 3.0
	var towers := get_tree().get_nodes_in_group("heroes")
	var target_tower = null
	var land: Vector3
	if not towers.is_empty() and randf() < 0.5:
		target_tower = towers.pick_random()
		land = target_tower.global_position + Vector3(randf_range(-1.2, 1.2), 1.0, randf_range(-0.5, 0.5))
	else:
		var x := clampf(position.x + randf_range(-3.0, 3.0), -7.0, 7.0)
		land = Vector3(x, wall_top, world._arc_z(x, world.ARC_R) + randf_range(-0.5, 0.5))
	var hit_tower = null
	for t in towers:
		if Vector2(land.x - t.global_position.x, land.z - t.global_position.z).length() < Effects.BOMB_HIT_RADIUS:
			hit_tower = t
	if hit_tower == null:
		land.y = wall_top
	var big := kind == "trebuchet"
	# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): летит не камень, а сгусток кислоты изо рта (высота рта ≈ рост модели)
	var from := global_position + Vector3(0, _type.height * 0.85, 0.6)
	Effects.lob_boulder(world, from, land, hit_tower, gate_damage, gate, wall_top, 0.6 if big else 0.3, 12.0 if big else 6.0, 2.6 if big else 1.6, ACID_COLOR)


# ИЗМЕНЕНО (23.12 18:20): НОВАЯ функция — чистим root motion прямо в Godot.
# Почему: в анимациях Mixamo бёдра (кость Hips) за цикл уезжают вперёд (у ходьбы на ~1.5 м).
#   Наш код и так двигает зомби вперёд, а когда цикл заканчивается, анимация прыгает в начало —
#   и бёдра (а с ними всё тело) «телепортируются» назад. Отсюда рывок назад каждую секунду.
# Как: в дорожке позиции Hips смотрим каждую ось (x, y, z). Если от первого до последнего кадра
#   ось сдвинулась больше чем на 15 см — это движение вперёд, а не покачивание. Эту ось во всех
#   кадрах ставим равной первому кадру. Вертикаль (присел, встал) не трогаем — она в цикле
#   возвращается назад сама, поэтому разница маленькая.
# Анимации общие для всех зомби одной модели, поэтому чистим один раз (запоминаем в _root_fixed).
static var _root_fixed := {}

func _strip_root_motion(player: AnimationPlayer) -> void:
	for anim_name in player.get_animation_list():
		var anim := player.get_animation(anim_name)
		if _root_fixed.has(anim.get_instance_id()):
			continue
		_root_fixed[anim.get_instance_id()] = true
		for t in anim.get_track_count():
			if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
				continue
			if not str(anim.track_get_path(t)).ends_with("Hips"):
				continue
			var n := anim.track_get_key_count(t)
			if n < 2:
				continue
			var first: Vector3 = anim.track_get_key_value(t, 0)
			var last: Vector3 = anim.track_get_key_value(t, n - 1)
			var flat := Vector3(absf(last.x - first.x) > 15.0, absf(last.y - first.y) > 15.0, absf(last.z - first.z) > 15.0)
			if flat == Vector3.ZERO:
				continue
			for k in n:
				var v: Vector3 = anim.track_get_key_value(t, k)
				if flat.x > 0.0: v.x = first.x
				if flat.y > 0.0: v.y = first.y
				if flat.z > 0.0: v.z = first.z
				anim.track_set_key_value(t, k, v)



# ===============================================================
# ИЗМЕНЕНО 24.12, 03:30: КРОВЬ И РАЗРЫВ НА КУСКИ
# ===============================================================
# Фонтан крови: тёмно-красные капли вылетают вверх-в стороны и падают (гравитация), тают на земле.
func _blood_spray() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 26
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -12.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(0.36, 0.02, 0.06, 1.0))   # ИЗМЕНЕНО 03:58: бордовее
	fade.set_color(1, Color(0.2, 0.0, 0.03, 0.0))
	p.color_ramp = fade
	var m := SphereMesh.new()
	m.radius = 0.06
	m.height = 0.12
	m.radial_segments = 5
	m.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	m.material = mat
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(p)
	p.global_position = global_position + Vector3(0, 1.0 * _type.get("height", 1.8) * 0.5, 0)
	p.emitting = true
	world.get_tree().create_timer(1.3).timeout.connect(p.queue_free)


# Разрыв: тело прячем, вместо него 7–10 кусков (тёмная плоть/одежда цвета зомби, красные края)
#   летят дугой: вверх и в стороны, кувыркаются, падают на землю, лежат и через 4 с уходят в землю.
#   Модель скелета не «режем» — это дорого; куски — простые бруски, но с кровью и разлётом это читается.
func _gib() -> void:
	Effects.play_sound("gore")                        # ИЗМЕНЕНО 26.12.2026, 12:35
	var h: float = _type.get("height", 1.8)
	if _model:
		_model.visible = false
	Effects.play_sound("enemy_death")
	# ИЗМЕНЕНО 27.12.2026 (игрушечный стиль): вместо красного мяса — мультяшные зелёные ошмётки слизи и серые лоскуты
	var flesh := [Color(0.45, 0.85, 0.25), Color(0.35, 0.7, 0.2), Color(0.5, 0.5, 0.45), Color(0.55, 0.95, 0.3)]
	if not Style.TOY:          # ИЗМЕНЕНО 28.12.2026: реалистичный стиль — тёмное мясо и кровь, как было
		flesh = [Color(0.3, 0.32, 0.25), Color(0.3, 0.08, 0.1), Color(0.22, 0.2, 0.18), Color(0.34, 0.03, 0.07)]
	var origin := global_position + Vector3(0, h * 0.5, 0)
	for k in randi_range(7, 10):
		var chunk := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(randf_range(0.12, 0.3), randf_range(0.1, 0.4), randf_range(0.1, 0.25)) * (h / 1.8)
		chunk.mesh = b
		var cm := StandardMaterial3D.new()
		cm.albedo_color = flesh[k % flesh.size()]
		cm.roughness = 0.6
		chunk.material_override = cm
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(chunk)
		chunk.global_position = origin + Vector3(randf_range(-0.2, 0.2), randf_range(-0.3, 0.3), randf_range(-0.2, 0.2))
		var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		var dist := randf_range(0.8, 2.6)
		var land := chunk.global_position + dir * dist
		land.y = b.size.y * 0.5
		var up := chunk.global_position.y + randf_range(0.6, 1.6)
		var t := chunk.create_tween().set_parallel(true)
		var fly := randf_range(0.45, 0.7)
		t.tween_property(chunk, "global_position:x", land.x, fly)
		t.tween_property(chunk, "global_position:z", land.z, fly)
		t.tween_property(chunk, "global_position:y", up, fly * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		t.tween_property(chunk, "global_position:y", land.y, fly * 0.6).set_delay(fly * 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(chunk, "rotation", Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)), fly)
		t.chain().tween_interval(4.0)
		t.chain().tween_property(chunk, "global_position:y", -0.4, 1.0)
		t.chain().tween_callback(chunk.queue_free)
	# пара капель крови крупнее — «ошмётки»
	Effects.burst(world, origin, Color(0.5, 1.0, 0.3), 18, 0.09)   # ИЗМЕНЕНО 27.12.2026: брызги слизи вместо крови
	# сам узел врага — убрать чуть позже (лужа крови рисуется в game.gd → _on_enemy_died)
	get_tree().create_timer(0.1).timeout.connect(queue_free)
