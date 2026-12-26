# castle.gd — ИЗМЕНЕНО (18.12.2026, 20:44, новый файл): ЗАМОК МЕЖДУ ЗАБЕГАМИ (3D, первый набросок).
#
# Что тут есть:
#   - двор замка: брусчатка, стены по периметру с башенками, ворота спереди, главная башня сзади;
#   - ТРУБЫ: медные трубы вдоль стен и над дорогой, с фланцами и вентилями (паровая сеть замка);
#   - 7 ПЛОЩАДОК под здания (список зданий — Profile.BUILDINGS). Пустая площадка — латунная рамка и «+»;
#   - ЗДАНИЯ из простых фигур: котёл, лесопилка (крутится пила), литейная (дым и огонь), рынок,
#     патронный завод (едет лента с ящиками), мастерская стен (кран), лаборатория (светится купол);
#   - ЧЕЛОВЕЧКИ: маленькие рабочие ходят между площадками и носят ящики, брёвна и мешки;
#   - анимация ОТКРЫТИЯ ЗАМКА (ворота распахиваются, камера въезжает во двор).
#
# Нажатие на площадку → сигнал plot_selected(id). Окно постройки рисует hub.gd.
extends Node3D

signal plot_selected(id: String)

const Effects = preload("res://scripts/td/effects.gd")
const CastleLifeScript = preload("res://scripts/castle/castle_life.gd")   # ИЗМЕНЕНО (22:26): дорожки, ларьки, стража

# Где стоят площадки (x, z). Порядок = порядок в Profile.BUILDINGS не важен — по id.
const PLOTS := {
	# ИЗМЕНЕНО (решение Никиты 23:54): домик по центру убран — площадок 6. Паровой котёл теперь
	# живёт в КОРОЛЕВСКОМ ЗАМКЕ (донжоне): нажми на донжон → окно «Королевский замок» (id "boiler").
	# ИЗМЕНЕНО (19.12, 00:43): здания сдвинуты к стенам (x ±7 → ±10) — в центре площадь-ярмарка
	# ИЗМЕНЕНО (решение Никиты 21.12, 20:51): замок КРУГЛЫЙ и больше (радиус 24 м, центр z = −6).
	# Здания — по кругу на расстоянии 13 м от центра, между площадью и стеной (углы 30°, −10°, −50°
	# и зеркально). Спереди — дорога от ворот к площади, сзади — Королевский замок.
	# ИЗМЕНЕНО 24.12, 01:40 (Никита: «здания не по центру вразброс, а у стен — рядом вдоль стены»):
	#   Стена прямоугольная: изнутри x от −22 до 22, z от −30 (зад) до 16 (ворота).
	#   Здания стоят РЯДАМИ в 5 м от стен: левый ряд x = −17, правый x = 17 (по 6 участков, шаг 6.5 м),
	#   и один участок у задней стены слева от штаба. Центр двора свободен: площадь, кольцо танка, улица.
	# ИЗМЕНЕНО 25.12, 23:30 (План 1): участков 7 вместо 13 (штаб — отдельно, KEEP_POS). Ряды те же, шаг 6.5 → 9 м:
	#   здания не сливаются в сплошную стенку, и будет место для подсказок-голограмм.
	"radio": Vector3(-17.0, 0, -22.0),    "lab": Vector3(17.0, 0, -22.0),
	"market": Vector3(17.0, 0, -13.0),    # слева напротив — вертолётная площадка радиовышки (PAD_POS)
	"armory": Vector3(-17.0, 0, -4.0),    "sawmill": Vector3(17.0, 0, -4.0),
	"workshop": Vector3(-17.0, 0, 5.0),   "power": Vector3(17.0, 0, 5.0),
}
# Вертолётная площадка — больше не отдельное здание, а часть Радиовышки: построил вышку → рядом появилась
#   площадка того же уровня. На ней садится вертолёт (castle_outpost.gd). Нажатие на неё открывает Радиовышку.
const PAD_POS := Vector3(-17.0, 0, -13.0)
const PLOT_SIZE := 5.0
# ИЗМЕНЕНО (решение Никиты 21.12, 22:50): ЗАПАС МЕСТА под будущие здания. Две площадки впереди,
# между главной улицей и стеной (слева и справа). Пока это просто размеченный участок: колышки
# с верёвкой и утоптанная земля. Дорожки, ларьки и пятна на них не заходят (castle_life считает
# их «площадками»). Когда появится новое здание — переносим его id из RESERVED_PLOTS в PLOTS.
const RESERVED_PLOTS := {
	# ИЗМЕНЕНО 08:40: оба запасных участка заняты (каменоломня, электростанция)
}
const CENTER := Vector3(0, 0, -6)                # ИЗМЕНЕНО (20:51): центр круглого замка
const RADIUS := 24.0                              # СРЕДНИЙ радиус стены (середина толщины), м
# ИЗМЕНЕНО (решение Никиты 21.12, 22:24): стена НЕ идеальный круг — радиус «гуляет» вокруг среднего:
#   r(угол) = 24 + (2.6·sin(2·угол + P1) + 1.3·sin(3·угол + P2)) × (1 − гаситель у ворот).
#   Синусы плавные → углов нет; проверено: самый крутой изгиб — радиус поворота ~13 м, вагонетка
#   проходит дугой. У ворот (угол 90°) гаситель = 1 → там стена ровная, ворота стоят на прямом участке.
#   Радиус от 20.3 до 27.7 м; сзади (за донжоном) стена выпирает — там место для Королевского замка.
const WALL_P1 := 4.54
const WALL_P2 := 0.52
const HILL := 0.0                                 # ИЗМЕНЕНО 23.12, 23:20 (Никита: «холмик убираем»): база на ровной земле (было 1.4 м). Все, кто читает HILL (поля вокруг, танк, грузовик), сами опустились/поднялись
const SLOPE := 7.0                                # ширина земляного откоса снаружи стены
const CAMERA_LOOK := Vector3(0, 0, -6)
const CAMERA_POS := Vector3(0, 47, 37)            # выше и дальше — замок стал больше
const ROOF := Color(0.26, 0.28, 0.3)              # ИЗМЕНЕНО 23.12, 04:20 (Last Wall): крыши — тёмная сталь (было: медь с патиной)
const EraScript = preload("res://scripts/castle/castle_era.gd")
const TexLib = preload("res://scripts/castle/tex_lib.gd")
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")   # ИЗМЕНЕНО 24.12, 00:25: пятна-тени
const MeshMerge = preload("res://scripts/castle/mesh_merge.gd")   # ИЗМЕНЕНО (22.12, 02:40): склейка ради FPS
const SteamScript = preload("res://scripts/castle/castle_steam.gd")
const BeltsScript = preload("res://scripts/castle/castle_belts.gd")   # ИЗМЕНЕНО (23:45): конвейеры и руки-роботы   # ИЗМЕНЕНО (21.12, 23:35): трубы пара   # ИЗМЕНЕНО (22:16): текстуры ChatGPT
const CrowdScript = preload("res://scripts/castle/castle_crowd.gd")
# ИЗМЕНЕНО (решение Никиты 19.12, 00:38): НАДПИСЕЙ НАД ЗДАНИЯМИ НЕТ. Название, уровень и склад
# видно только в окне, которое открывается по нажатию на здание (hub.gd → окно здания).
# Таблички в коде оставлены (выключены) — true вернёт их.
const SHOW_LABELS := false
const GATE_HALF_W := 3.7                         # ИЗМЕНЕНО 24.12, 03:55: половина проёма ворот (было 2.6)
const GATE_SCALE := 1.42                         # ИЗМЕНЕНО 24.12, 03:55: модель ворот шире во столько раз
const KEEP_ID := "boiler"                        # ИЗМЕНЕНО (23:54): здание-донжон (делает пар)
# ИЗМЕНЕНО (00:43): ПЛОЩАДЬ-ЯРМАРКА в центре двора (круг из брусчатки, по кругу — ларьки)
const PLAZA_CENTER := Vector3(0, 0, -6)
const PLAZA_R := 6.5
const COURT_CENTER := Vector3(0, 0, -6)          # центр двора — для «наружу/внутрь» у стен
const WALL_H := 3.3                               # высота стены до дорожки на ней
# ИЗМЕНЕНО (00:43): КАМЕРА — щипок двумя пальцами = приближение/отдаление, один палец = сдвиг.
# Камера всегда смотрит сверху-сбоку на точку _cam_target; расстояние = смещение × _cam_zoom.
# ИЗМЕНЕНО (решение Никиты 21.12, 22:58): ближе 0.55 не пускаем — иначе видно, что люди low-poly
# (цилиндр + шарик). С 0.55 они читаются как живые фигурки — иллюзия города сохраняется.
const ZOOM_MIN := 0.3    # ИЗМЕНЕНО 24.12, 01:50 (Никита: «приближать больше»): было 0.55
const ZOOM_MAX := 1.5
# ИЗМЕНЕНО (22:58): ПЛАВНАЯ КАМЕРА.
#  • Пальцы меняют не саму камеру, а ЦЕЛЬ (_goal_target, _goal_zoom). Камера каждый кадр подъезжает
#    к цели на долю пути (CAM_SMOOTH) — получается мягкое «догоняние» вместо рывков.
#  • ИНЕРЦИЯ: отпустил палец после быстрого движения — карта ещё немного едет и плавно тормозит.
#  • РЕЗИНКА: щипком можно чуть «перетянуть» за предел (до ZOOM_MIN × 0.9), отпустил — камера
#    мягко пружинит обратно. Так игрок ЧУВСТВУЕТ границу, а не упирается в стену.
const CAM_SMOOTH := 12.0          # чем больше — тем быстрее камера догоняет цель
const FLING_DECAY := 4.0          # как быстро гаснет инерция после отпускания
const ZOOM_STRETCH := 0.9         # насколько можно перетянуть зум щипком (резинка)
const FLING_MAX := 35.0           # самая быстрая инерция, м/с
# ИЗМЕНЕНО 22.12, 06:55 (Никита: «камеру водить слишком далеко — только в пределах замка»):
# точка, на которую смотрит камера, ходит только над самим замком (центр замка (0, −6), радиус ~24).
# Отдаление (зум) не трогаем — издалека всё равно видно поля и дороги вокруг.
const PAN_LIMIT_X := 14.0     # ИЗМЕНЕНО 07:20: замок шире (×1.18)
const PAN_MIN_Z := -18.0
const PAN_MAX_Z := 6.0
const TAP_SLOP := 14.0                            # сдвинул палец меньше 14 px — это «нажатие», а не «тащу»
var steam_factor := 0.4   # ИЗМЕНЕНО 08:20: пара нет — механизмы крутятся спокойно, всегда одинаково           # ИЗМЕНЕНО (23:35): 0.2…1 — как быстро крутятся механизмы (от давления пара)
var _steam: Node3D                # паровая сеть (castle_steam.gd)
var _belts: Node3D                # конвейеры между заводами (castle_belts.gd)
var _cam_target := CAMERA_LOOK
var _cam_zoom := 1.0
var _goal_target := CAMERA_LOOK   # ИЗМЕНЕНО (22:58): куда камера едет
var _goal_zoom := 1.0
var _fling := Vector3.ZERO        # скорость инерции, м/с
var _pan_velocity := Vector3.ZERO # скорость пальца во время перетаскивания (сглаженная), м/с
var _last_drag_us := 0            # время прошлого события «тащу» (микросекунды)
var _cam_live := true             # false — пока идёт заставка «въезд в ворота», камерой управляет она
var _touches := {}                                # номер пальца → где он сейчас (экран)
var _drag_dist := 0.0                             # сколько пикселей проехал палец с момента нажатия
var _pinch_start := 0.0
var _zoom_start := 1.0
var _stone_mat_cache := {}                        # цвет → материал камня (не плодить одинаковые)
# ИЗМЕНЕНО (21.12, 22:12): текстуры от ChatGPT (sketches/textures → assets/textures/gpt_*.png).
# Каждая — 1024×1024, бесшовная; размер тайла в метрах — из его заметок (_notes.txt).
# ИЗМЕНЕНО 23.12, 04:20 (Last Wall): каменная кладка → бетон (стены базы, башни, штаб)
const STONE_TEX = preload("res://assets/textures/tex_concrete.png")             # стены: тайл 3×3 м
const MOSSY_TEX = preload("res://assets/textures/tex_concrete.png")             # башни: бетон
const KEEP_TEX = preload("res://assets/textures/tex_concrete.png")              # (донжона больше нет — штаб из модели)
const COBBLE_TEX = preload("res://assets/textures/tex_asphalt.png")             # площадь: асфальт
const CROWD_SOUND = preload("res://assets/sounds/crowd_loop.wav")
# ИЗМЕНЕНО (решение Никиты 22.12, 01:46): СПОКОЙНЫЙ фон замка вместо гула толпы — ветер, далёкий пар,
# стук молота кузнеца, птицы, колокол часов (синтез: tools/make_ambient.py)
const AMBIENT_SOUND = preload("res://assets/sounds/castle_ambient.wav")
const OutsideScript = preload("res://scripts/castle/castle_outside.gd")
var _crowd: AudioStreamPlayer
# ИЗМЕНЕНО 26.12.2026, 13:20 (Никита: «круг в центре убрать, на его месте здания; главное здание с флагом убрать — штаб строим сами»):
#   Штаб переехал в самый центр базы. Пока не построен — пустая площадка со знаком «офицерская фуражка».
const KEEP_POS := Vector3(0, 0, -6)             # центр донжона (теперь — штаба)
const ModelTex = preload("res://scripts/castle/model_tex.gd")
const Maps = preload("res://scripts/td/maps.gd")   # ИЗМЕНЕНО 23.12, 05:20: текстура земли (_tex)   # ИЗМЕНЕНО 23.12, 04:20 (Last Wall): текстуры на модели по имени материала
# id здания в игре → имя модели (bld_<имя>_1.glb / _3.glb)
# ИЗМЕНЕНО 24.12, 01:25: модели зданий ПО КОНЦЕПТАМ ChatGPT (36–49) — blender_scripts/outpost_buildings.py,
#   файлы bld2_<имя>_<уровень>.glb, отдельная модель на КАЖДЫЙ из 3 уровней (раньше — 2 варианта на 5 уровней).
# ИЗМЕНЕНО 25.12, 23:30: 7 зданий на участках (модели убранных зданий остались в папке, но больше не загружаются)
const BUILDING_MODELS := {"sawmill": "scrapyard", "market": "tradepost", "workshop": "engineering", "lab": "lab",
	"power": "generators", "radio": "radio", "armory": "armory"}
# ИЗМЕНЕНО (23:58): насколько стены выгнуты наружу. Наклон у угла = 2·выгиб/полудлина:
#   боковые 2.6 м на полудлину 20 м → 0.26 ≈ 15°; передняя/задняя 1.9 м на 14 м → 0.27 ≈ 15°.
const FRONT_BULGE := 1.9
const SIDE_BULGE := 2.6
const BACK_BULGE := 1.9
var _towers_top: Array = []                      # ИЗМЕНЕНО (20:51): верхушки башен — для флагов
var _keep_smokers: Array = []                    # трубы донжона: дымят, когда котёл построен
var _front_turrets: Array = []                   # [узел, фаза] — башни на передней стене, медленно поворачиваются

var camera: Camera3D
var _building_nodes := {}        # id → Node3D здания
var _spinners: Array = []        # [узел, ось, скорость] — всё, что крутится (пилы, шестерни)
var _smokers: Array = []         # [точка, цвет, интервал, таймер] — трубы, из которых идёт дым/пар
var _workers: Array = []         # рабочие
var _belt_boxes: Array = []      # ящики на ленте патронного завода
var _gate_doors: Array = []
var _labels := {}                # id → Label3D с названием/уровнем
var _time := 0.0
var _watch_spots: Array = []     # ИЗМЕНЕНО 23.12, 23:00: места вышек (для castle_outpost.gd)
var _outpost: Node3D             # ИЗМЕНЕНО 23.12, 23:00: военный аванпост — вышки, фонари, техника
var _life: Node3D                # ИЗМЕНЕНО (22:26): дорожки, ларьки, стражники (castle_life.gd)


# ===============================================================
# ИЗМЕНЕНО 22.12, 06:40 (решение Никиты): ДЕНЬ И НОЧЬ.
# Полный круг — DAY_LENGTH секунд (по реальным часам: Time.get_unix_time — кто бы ни зашёл, день идёт
# дальше, а не начинается заново). Фаза 0…1: 0 — рассвет, 0.25 — полдень, 0.5 — закат, 0.75 — полночь.
# sun_h = sin(2π·фаза) — «высота солнца» (−1…1). Из неё:
#   night = насколько сейчас ночь (0 днём … 1 глубокой ночью), плавно через закат/рассвет;
#   все цвета неба, тумана, окружения и солнца — lerp между ДНЁМ и НОЧЬЮ, а на закате/рассвете
#   добавляется оранжевый (dusk — пик, когда солнце у горизонта).
# Ночью фонари светят ярче (castle_era.gd читает castle.night) и включаются точечные огни.
# ===============================================================
const DAY_LENGTH := 360.0     # секунд на сутки (6 минут)
var night := 0.0              # 0 день … 1 ночь (читают фонари)
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D

func _update_day_night() -> void:
	if _env == null:
		return
	var phase := fmod(Time.get_unix_time_from_system() / DAY_LENGTH, 1.0)
	if OS.has_environment("CASTLE_PHASE"):                         # для проверки: задать время суток вручную
		phase = float(OS.get_environment("CASTLE_PHASE"))
	var sun_h := sin(TAU * phase)
	night = clampf(smoothstep(0.15, -0.35, sun_h), 0.0, 1.0)
	var dusk := clampf(1.0 - absf(sun_h) / 0.35, 0.0, 1.0)       # 1 — солнце у горизонта
	# ИЗМЕНЕНО 23.12, 23:15 (Никита: «мрачная атмосфера»): палитра холоднее и пасмурнее.
	#   Днём — серое небо и приглушённое солнце (никакого яркого розово-песочного полдня);
	#   ночью — тёмно-серо-синий, но не «синька»: окружение менее насыщенное, чтобы жёлтые фонари
	#   и лучи прожекторов были главным светом. Каждая строка — lerp(ДЕНЬ, НОЧЬ, night).
	dark = night               # ИЗМЕНЕНО 24.12, 05:25: «настоящая» ночь 0…1 — по ней включаются фонари и прожекторы
	night = maxf(night, 0.2)   # даже в полдень немного сумрачно
	_sky_mat.sky_top_color = Color(0.36, 0.4, 0.46).lerp(Color(0.03, 0.04, 0.07), night)
	var horizon := Color(0.58, 0.6, 0.62).lerp(Color(0.09, 0.1, 0.14), night)
	_sky_mat.sky_horizon_color = horizon.lerp(Color(0.62, 0.42, 0.3), dusk * 0.6)
	_env.fog_light_color = Color(0.4, 0.43, 0.47).lerp(Color(0.08, 0.09, 0.13), night).lerp(Color(0.45, 0.36, 0.32), dusk * 0.4)
	# ИЗМЕНЕНО 24.12, 18:00: туман теперь «по глубине» — здесь это МАКСИМАЛЬНАЯ плотность вдали (0…1),
	#   а не скорость роста: днём 0.8, ночью/на закате гуще — 0.95.
	_env.fog_density = lerpf(0.8, 0.95, maxf(night, dusk * 0.6))
	# ИЗМЕНЕНО 24.12, 02:45: «земля» неба у горизонта = цвет тумана — там, где кончается земля, небо продолжает
	#   её тем же цветом, шва и черноты нет.
	# ИЗМЕНЕНО 24.12, 03:50 (Никита: «ночью туман в форпосте»): «высотный» туман — у самой земли гуще,
	#   выше 2 м почти нет. Это часть обычного тумана (те же вычисления в каждом пикселе) — почти бесплатно.
	_env.fog_height = 2.0
	_env.fog_height_density = lerpf(0.0, 0.35, night)
	if _outpost:
		_outpost.set_mist(night)
	_sky_mat.ground_horizon_color = _env.fog_light_color
	_sky_mat.ground_bottom_color = _env.fog_light_color.darkened(0.2)
	_env.ambient_light_color = Color(0.62, 0.65, 0.7).lerp(Color(0.26, 0.29, 0.38), night)
	# ИЗМЕНЕНО 24.12, 05:25 (Никита: «ночью плохо видно — видно только то, на что падает свет фонаря или
	#   прожектора»): ночью общий свет почти гаснет (заливка 0.3 → 0.06, луна 0.18 → 0.05). Всё, что вне
	#   световых конусов, тонет в темноте; настоящие SpotLight прожекторов и OmniLight фонарей
	#   (castle_outpost.gd) выхватывают куски базы — и зомби за стеной, если на них попал луч.
	# ИЗМЕНЕНО 26.12.2026, 11:20 (Никита: «слишком тёмная ночь, трудно видно»): ночная заливка 0.06 → 1.5, луна 0.05 → 1.6.
	#   Ночь осталась синей и холодной, но здания и стены теперь читаются, а фонари — тёплые пятна на этом фоне.
	_env.ambient_light_energy = lerpf(0.95, 1.9, dark)   # ИЗМЕНЕНО 24.12, 18:00: днём 0.3 → 0.26 (тени глубже)
	_env.tonemap_exposure = lerpf(1.55, 2.6, dark)         # ИЗМЕНЕНО 26.12.2026, 13:00: ночью «глаз привыкает» — кадр вдвое ярче, стены и здания видны
	_sun.light_color = Color(0.92, 0.92, 0.9).lerp(Color(1.0, 0.68, 0.45), dusk).lerp(Color(0.55, 0.62, 0.85), night)
	_sun.light_energy = lerpf(2.6, 1.6, dark)           # ИЗМЕНЕНО 24.12, 18:00: днём 1.15 → 1.45 — объём и контраст           # ИЗМЕНЕНО 24.12, 05:25: ночью — почти темно (см. выше)
	_set_glow(dark)                                       # ИЗМЕНЕНО 24.12, 05:25: окна и лампы светятся только ночью
	_sun.rotation_degrees.x = lerpf(-24.0, -44.0, clampf(absf(sun_h), 0.0, 1.0))   # ИЗМЕНЕНО 24.12, 00:30: солнце ниже (было до −58°) — тени длиннее и заметнее сверху


func _ready() -> void:
	_make_wall_shape(Profile.get_castle_seed())   # ИЗМЕНЕНО 07:20: форма стены — до всего остального
	_build_environment()
	_build_ground_and_walls()
	# ИЗМЕНЕНО (решение Никиты 21.12): труб на стенах больше нет — не сочетаются с замком
	for id in PLOTS:
		_build_plot(id)
		refresh_building(id, false)
	for id in RESERVED_PLOTS:           # ИЗМЕНЕНО (22:50): размеченные пустые участки
		_build_reserved(RESERVED_PLOTS[id])
	_build_keep_label()                 # ИЗМЕНЕНО (23:54): табличка над донжоном
	_build_wall_details(Profile.get_castle_seed())   # ИЗМЕНЕНО 07:05: плющ, цветы, деревянные галереи
	refresh_building(KEEP_ID, false)
	# ИЗМЕНЕНО (22:26): дорожки/ларьки/стража. Раскладка — по зерну игрока (своя у каждого, не меняется)
	_life = CastleLifeScript.new()
	_life.plots = PLOTS.merged(RESERVED_PLOTS)   # ИЗМЕНЕНО (22:50): запасные участки тоже «заняты»
	_life.plot_size = PLOT_SIZE
	_life.wall_x = side_wall_x          # ИЗМЕНЕНО (23:58): форма выгнутых стен
	_life.back_z = back_wall_z
	_life.plaza_center = PLAZA_CENTER  # ИЗМЕНЕНО (00:43): ларьки — по кругу площади
	_life.plaza_r = PLAZA_R
	_life.castle_center = CENTER       # ИЗМЕНЕНО (20:51): круглый замок
	_life.castle_radius = RADIUS
	_life.wall_r = wall_r                # ИЗМЕНЕНО (22:24): стена неровная — радиус по углу
	_life.keep_rect = Rect2(KEEP_POS.x - 7.5, KEEP_POS.z - 4.0, 15.0, 8.5)
	add_child(_life)
	_life.build(Profile.get_castle_seed())
	# ИЗМЕНЕНО (решение Никиты 21.12, 23:25): ПАРОВАЯ СЕТЬ — трубы от котлов замка к башням и зданиям
	# ИЗМЕНЕНО 22.12, 08:20 (решение Никиты): ПАРА и ТРУБ больше нет — паровая сеть не строится.
	# _steam = SteamScript.new()
	# add_child(_steam)
	# _steam.setup(self)
	# ИЗМЕНЕНО (решение Никиты 21.12, 23:38): КОНВЕЙЕРЫ как в Factorio + роботические руки у зданий
	# ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): конвейеры и руки-роботы между зданиями УБРАНЫ.
	# _belts = BeltsScript.new()
	# add_child(_belts)
	# _belts.setup(self)
	# ИЗМЕНЕНО (22:12): горожане гуляют по дорожкам, птицы кружат, голуби на площади — город живой
	var crowd = CrowdScript.new()
	crowd.life = _life
	crowd.castle = self
	add_child(crowd)
	# _spawn_workers(12)   # ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): ЛЮДЕЙ В ЗАМКЕ НЕТ — сильно грузили телефон
	_build_banners_and_flags()   # ИЗМЕНЕНО (23:53)
	_build_plaza()               # ИЗМЕНЕНО (00:43): площадь-ярмарка
	# ИЗМЕНЕНО (20:51): ПРИМЕТЫ ЭПОХИ — рельсы и паровая вагонетка на стене, дирижабль над донжоном,
	# механические стражи у ворот, фонари, расчёты у турелей (castle_era.gd)
	var era = EraScript.new()
	era.castle = self
	add_child(era)
	# ИЗМЕНЕНО 23.12, 23:00: ВОЕННЫЙ АВАНПОСТ — вышки с прожекторами, фонари, танк, грузовик (castle_outpost.gd)
	_outpost = preload("res://scripts/castle/castle_outpost.gd").new()
	_outpost.castle = self
	_outpost.watch_spots = _watch_spots
	add_child(_outpost)
	_outpost.build()
	var outside = OutsideScript.new()   # ИЗМЕНЕНО (00:43): поля, лес, дороги, повозки вокруг замка
	outside.gate_z = _front_z(0.0)
	outside.castle_center = CENTER
	outside.castle_radius = 38.0          # ИЗМЕНЕНО 23.12, 23:10: углы прямоугольника + дорога патруля танка — пустырь не заходит на неё          # ИЗМЕНЕНО (22:24): самый дальний край стены + откос холма
	outside.gate_z = _front_z(0.0) + SLOPE   # дорога начинается у подножия холма
	outside.position.y = -HILL            # всё вокруг замка — ниже, замок на холме
	add_child(outside)
	# ИЗМЕНЕНО (решение Никиты 22.12, 01:16): гул толпы в замке УБРАН — звучал как неприятный шум.
	# Функция _start_crowd_sound() оставлена: если найдём красивый звук города — включим обратно.
	#_start_crowd_sound()
	# ИЗМЕНЕНО 22.12, 08:00 (решение Никиты): вместо одной петли — живые звуки по кусочкам
	# (кузнец, пила, птицы, вороны, совы, пар, огонь литейной, колокол) — castle_sound.gd
	#_start_crowd_sound(AMBIENT_SOUND, -14.0)
	var snd = preload("res://scripts/castle/castle_sound.gd").new()
	snd.castle = self
	add_child(snd)
	call_deferred("_merge_static")              # ИЗМЕНЕНО (02:40): когда всё построено — склеить неподвижное


# ИЗМЕНЕНО (отзыв Никиты 22.12, 02:32 — «FPS просаживается на телефоне»): склеиваем неподвижные
# куски в замке и во всех его частях (двор, поля, эпоха, трубы, ленты) — см. mesh_merge.gd.
func _merge_static() -> void:
	var total := MeshMerge.merge_tree(self)
	print("Склеено неподвижных деталей: ", total)
	_merge_buildings()   # ИЗМЕНЕНО 24.12, 06:10
	# ИЗМЕНЕНО (02:55): на средней/низкой графике тень отбрасывают только склеенные крупные части
	# (стены, здания, деревья) — мелкие движущиеся фигурки без тени: тени рисуются ВТОРЫМ проходом
	# и удваивают работу видеокарты.
	if Settings.graphics != "high":
		for mi in find_children("*", "MeshInstance3D", true, false):
			if mi.name != "Merged":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ===============================================================
# СВЕТ, НЕБО, КАМЕРА
# ===============================================================
func _build_environment() -> void:
	var env := Environment.new()
	# ИЗМЕНЕНО (решение Никиты 21.12, 20:51): ВЕЧЕР — «газовый свет». Тёплое низкое солнце против
	# холодной синеватой тени и тумана; окна и фонари светятся (glow). Темнее, но читается.
	# ИЗМЕНЕНО (22:12): по ключевым артам ChatGPT — ЗАКАТ: небо от тёмно-синего сверху к оранжевому
	# у горизонта (ProceduralSkyMaterial), тёплое солнце, сиреневато-серый туман в долине.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.24, 0.34)
	sky_mat.sky_horizon_color = Color(0.62, 0.56, 0.5)    # ИЗМЕНЕНО 23.12, 05:00 (Last Wall): пасмурный горизонт (было оранжевое)
	sky_mat.ground_horizon_color = Color(0.45, 0.36, 0.32)
	sky_mat.ground_bottom_color = Color(0.18, 0.17, 0.16)
	# ИЗМЕНЕНО 24.12, 02:15 (Никита: «погода пасмурная»): ОБЛАКА. У ProceduralSkyMaterial есть sky_cover —
	#   картинка облаков, натянутая на небо. Делаем её из шума (NoiseTexture2D + FastNoiseLite, seamless —
	#   без шва). Рисуется вместе с небом, бесплатно; на телефоне — та же одна отрисовка неба.
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var clouds := NoiseTexture2D.new()
	clouds.width = 512
	clouds.height = 256
	clouds.seamless = true
	clouds.noise = noise
	var ramp := Gradient.new()                       # шум → облака: тёмные места прозрачны, светлые — облако
	ramp.set_color(0, Color(0, 0, 0, 1))
	ramp.set_color(1, Color(1, 1, 1, 1))
	ramp.set_offset(0, 0.35)
	clouds.color_ramp = ramp
	sky_mat.sky_cover = clouds
	sky_mat.sky_cover_modulate = Color(0.62, 0.64, 0.68, 0.95)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_light_color = Color(0.34, 0.33, 0.4)      # сиреневато-серая дымка (тёмная — не «засвечивает»)
	env.fog_sky_affect = 0.3
	# ИЗМЕНЕНО 24.12, 18:00: туман по глубине (Look): база и ближние руины чистые (до 70 м — ноль),
	#   к 420 м дымка до 85% — горы и хайвей тонут, как раньше. Плотность ниже меняет _update_day_night.
	Look.apply(env, 70.0, 420.0, 0.85, 1.12, 1.12, 1.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.7)   # тени — прохладные, но не синие
	env.ambient_light_energy = 0.5
	env.glow_enabled = true                           # светящиеся окна/фонари/эфир «расплываются»
	env.glow_intensity = 0.9
	env.glow_hdr_threshold = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	_env = env            # ИЗМЕНЕНО 06:40: для смены дня и ночи
	_sky_mat = sky_mat
	var sun := DirectionalLight3D.new()
	# ИЗМЕНЕНО 24.12, 18:40 (Никита: «где добавить тени»): поворот солнца 40° → −60°. Раньше свет шёл
	#   «от камеры вдаль», и тень каждого здания пряталась за самим зданием — сверху её не было видно.
	#   Теперь свет слева-спереди: тени падают ВПРАВО и чуть вдаль — у каждого дома, вышки, танка видна тень.
	sun.rotation_degrees = Vector3(-28, -60, 0)       # низкое солнце — длинные тени (свет слева-спереди: фасады освещены)
	sun.light_color = Color(1.0, 0.76, 0.56)          # закатное солнце (не слишком оранжевое — трава остаётся зелёной)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	_sun = sun
	camera = Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = 42
	add_child(camera)
	# ИЗМЕНЕНО (23:54): камера выше и дальше — чтобы влезла выгнутая передняя стена с башнями
	camera.look_at_from_position(CAMERA_POS, CAMERA_LOOK, Vector3.UP)


# ===============================================================
# ДВОР, СТЕНЫ, ВОРОТА, ГЛАВНАЯ БАШНЯ
# ===============================================================
func _build_ground_and_walls() -> void:
	# Брусчатка: тёмный пол + светлые «плитки» дороги по центру
	_build_court_floor()   # ИЗМЕНЕНО (00:43): пол двора — точно по форме овальных стен (снаружи — луг)
	# _build_hill()        # ИЗМЕНЕНО 23.12, 23:20: холма нет — откос и пандус у ворот не строим
	# ИЗМЕНЕНО (22:27): ГЛАВНАЯ УЛИЦА — лента из старых плит (path_strip_flagstone от ChatGPT):
	# от ворот до площади и от площади до донжона; на стыках — круглые «перекрёстки» (path_crossing).
	var gate_z := _front_z(0.0)
	var street_a: Array = []
	var street_b: Array = []
	var z := gate_z - 0.5
	while z > PLAZA_CENTER.z + PLAZA_R - 0.3:
		street_a.append(Vector3(0, 0, z))
		z -= 0.5
	z = PLAZA_CENTER.z - PLAZA_R + 0.3
	while z > KEEP_POS.z + 3.6:
		street_b.append(Vector3(0, 0, z))
		z -= 0.5
	# ИЗМЕНЕНО 24.12, 02:10: главная улица — асфальт (раньше плиты); перекрёстки-картинки убраны
	for street in [street_a, street_b]:
		_asphalt(street, 4.2)
	_build_roads()
	var stone := Color(0.38, 0.39, 0.42)              # ИЗМЕНЕНО (20:51): сине-серый камень
	# ИЗМЕНЕНО (решение Никиты 21.12, 20:51): СТЕНА — КРУГ радиусом RADIUS вокруг CENTER.
	# Точки по кругу каждые ~1.6 м (угол шага = 1.6 / R); спереди (угол 90° — к камере) проём ворот.
	# Угол a: точка = центр + (cos a, 0, sin a) × R; a = 90° — это +Z, т.е. ворота.
	# ИЗМЕНЕНО 24.12, 03:55 (Никита: «пошире ворота — грузовик с кузовом не проходит аккуратно»): проём 5.2 → 7.4 м
	var gate_half := asin(GATE_HALF_W / RADIUS)        # половина проёма ворот в радианах
	var pts: Array = []
	var steps := int(TAU * RADIUS / 1.6)
	# ИЗМЕНЕНО 23.12, 23:00: стена прямоугольная — к равномерным углам добавляем ТОЧНЫЕ углы прямоугольника,
	#   иначе соседние точки «срезали» бы угол стены хордой. Углы сортируем и строим стену по порядку.
	var angs: Array = []
	for k in steps + 1:
		angs.append(PI / 2 + gate_half + (TAU - 2 * gate_half) * k / steps)
	for deg in corner_degs():
		angs.append(deg_to_rad(deg))
	angs.sort()
	for ang in angs:
		pts.append(_on_wall(ang))
	_wall_curve(pts, stone)
	# 8 круглых башен по кругу (у ворот — две надвратные башни)
	# ИЗМЕНЕНО 07:20: башни — на изломах стены (каждая 4-я вершина) + две надвратные.
	# ИЗМЕНЕНО 07:20 (решение Никиты): НА ВСЕХ башнях наверху — пушки, которые поворачиваются.
	var tower_degs: Array = [81.0, 99.0]
	# ИЗМЕНЕНО 23.12, 23:00: вышки — в 4 углах прямоугольника и посередине боковых и задней стены
	tower_degs.append_array(corner_degs())
	# ИЗМЕНЕНО 24.12, 07:35 (Никита: «слишком много башен — только 4 по углам базы, посередине стен убрать»):
	#   вышки посередине боковых и задней стены (0°, 180°, 270°) больше не ставим.
	for deg in tower_degs:
		var p := _on_wall(deg_to_rad(deg))
		# ИЗМЕНЕНО 24.12, 03:55 (Никита: «башни у ворот стоят криво — должны быть квадратом, под 90°»):
		#   надвратные башни больше не берут место «по углу на дуге» — ставим их ровно по бокам проёма,
		#   на линии передней стены, без поворота.
		var gate_tower: bool = deg == 81.0 or deg == 99.0
		if gate_tower:
			var gx := (GATE_HALF_W + 1.8) * (1.0 if deg == 81.0 else -1.0)
			p = Vector3(gx, 0, _front_z(0.0))
		var big := true
		# ИЗМЕНЕНО 23.12, 23:00 (Никита: «башни — военные вышки, прожекторы, пулемёты»): боковые башни
		#   больше не бетонные блоки — на их местах castle_outpost.gd ставит стальные вышки с прожектором.
		#   Две надвратные (81° и 99°) остаются боевыми — с пушками.
		if deg != 81.0 and deg != 99.0:
			_watch_spots.append(p)
			continue
		# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): вышка — квадратный бетонный блок (было: круглая каменная башня)
		var tw := _box(Vector3(3.6, 5.6, 3.6), p + Vector3(0, 2.8, 0), stone.darkened(0.05))
		tw.rotation.y = 0.0                     # ИЗМЕНЕНО 03:55: ровно, грани параллельны стене
		tw.material_override = ModelTex._material("Concrete")   # ИЗМЕНЕНО 24.12, 00:45: бетон аванпоста вместо каменной кладки
		if big:
			# ИЗМЕНЕНО 22.12, 06:55 (решение Никиты): НАДВРАТНЫЕ БАШНИ — БОЕВЫЕ. Вместо конусной крыши —
			# открытая площадка с зубцами и пушкой (модель из боя), которая поворачивает ствол (см. _gate_guns)
			_gate_tower_gun(p, stone)
			if deg != 81.0 and deg != 99.0:
				_towers_top.append(p + Vector3(0, 6.6, 0))   # флаг — на боковых башнях (у ворот не мешаем пушкам)
		else:
			_cone(2.5, 2.2, p + Vector3(0, 6.7, 0), ROOF)
			_towers_top.append(p + Vector3(0, 7.8, 0))
	# ИЗМЕНЕНО (решение Никиты 23:54): ДОНЖОН — дом короля — шире и глубже (было 8×5 м, стало 13×7 м):
	# главный корпус, крыша-конус, две боковые круглые башни, балкон с латунными перилами, окна.
	# ИЗМЕНЕНО 23.12, 04:20 (Last Wall): вместо королевского донжона — ШТАБ базы: модель bld_hq_3 (контейнеры,
	# мачта, флаг, мешки), увеличенная в 2.3 раза, чтобы занимать то же место (13×7 м). Старый код
	# донжона ниже выключен (if false) — оставлен, чтобы было видно, что было.
	_build_hq()
	_build_gate()


# РАЗМЕРЫ ЗДАНИЙ (ИЗМЕНЕНО 26.12.2026, 13:20; Никита: «здания разного размера»): [ширина, высота]. Раньше все были 1.15 × 1.25 — ряд
#   выглядел как набор одинаковых кубиков. Казарма и склад — длинные и низкие, лаборатория выше, лавка торговца маленькая.
const SIZES := {"armory": [1.4, 1.15], "sawmill": [1.35, 1.3], "workshop": [1.25, 1.4], "lab": [1.1, 1.55],
	"power": [1.05, 1.1], "radio": [1.15, 1.45], "market": [0.92, 1.0]}

func _size_of(id: String) -> Vector3:
	var k: Array = SIZES.get(id, [1.15, 1.25])
	return Vector3(k[0], k[1], k[0])


var _hq_node: Node3D = null    # ИЗМЕНЕНО 24.12, 01:25: модель штаба — меняется с уровнем

func _build_hq() -> void:
	# ИЗМЕНЕНО 24.12, 01:25: штаб по концепту ChatGPT 36 — своя модель на каждый уровень (bld2_hq_1/2/3).
	#   Штаб «не построен» (уровень 0) — всё равно стоит маленький контейнер 1-го уровня.
	if _hq_node:
		_hq_node.queue_free()
	var level := Profile.building_level(KEEP_ID)
	var root := Node3D.new()
	_hq_node = root
	root.position = KEEP_POS
	add_child(root)
	if level == 0:                                    # ИЗМЕНЕНО 26.12.2026, 13:20: штаба ещё нет — площадка со знаком
		root.scale = Vector3(1.7, 1.0, 1.7)
		_make_wild_plot(root, KEEP_ID.hash(), KEEP_ID)
		return
	root.add_child(BlobShadow.make(Vector2(15.0, 13.0), 0.55))
	var hq: Node3D = load("res://assets/models/buildings/bld2_hq_%d.glb" % clampi(level, 1, 3)).instantiate()
	hq.scale = Vector3.ONE * (1.75 + 0.12 * mini(level, 5))    # с уровнем штаб растёт
	hq.rotation.y = PI          # перед модели (Blender +Y = Godot −Z) поворачиваем к воротам (+Z)
	root.add_child(hq)
	ModelTex.apply(hq)


func _build_old_keep(stone: Color, keep_stone: Color) -> void:
	_stoneify(_box(Vector3(13, 8, 7), KEEP_POS + Vector3(0, 4, 0), keep_stone), KEEP_TEX)   # ИЗМЕНЕНО (00:43): каменная кладка
	_box(Vector3(13.4, 0.5, 7.4), KEEP_POS + Vector3(0, 8.2, 0), stone.darkened(0.2))     # карниз
	for x in range(-6, 7, 2):                                                               # зубцы по краю крыши
		_box(Vector3(0.9, 0.7, 0.6), KEEP_POS + Vector3(x, 8.8, 3.4), keep_stone)
	_cone(5.5, 3.6, KEEP_POS + Vector3(0, 10.2, 0), ROOF)
	for side in [-1.0, 1.0]:
		_stoneify(_cyl(1.6, 1.8, 10.0, KEEP_POS + Vector3(side * 6.8, 5.0, 2.6), keep_stone, 12), KEEP_TEX)
		_cone(2.0, 2.4, KEEP_POS + Vector3(side * 6.8, 11.2, 2.6), ROOF)
		for y in [3.5, 6.2]:                                                                # окна-бойницы с тёплым светом
			_box(Vector3(0.5, 1.0, 0.2), KEEP_POS + Vector3(side * 3.5, y, 3.55), Color(1.0, 0.75, 0.35))
	_box(Vector3(4.5, 0.3, 1.4), KEEP_POS + Vector3(0, 3.6, 4.1), stone.darkened(0.15))     # балкон
	_box(Vector3(4.5, 0.6, 0.1), KEEP_POS + Vector3(0, 4.05, 4.75), Color(0.82, 0.62, 0.26))
	_box(Vector3(2.4, 3.2, 0.3), KEEP_POS + Vector3(0, 1.6, 3.55), Color(0.36, 0.24, 0.14))   # большая дверь
	for x in [-3.5, 3.5]:                                                                   # трубы котла (пар)
		var chimney := _cyl(0.4, 0.45, 3.0, KEEP_POS + Vector3(x, 9.5, -1.5), Color(0.3, 0.28, 0.27), 8)
		_keep_smokers.append(chimney)
	# ИЗМЕНЕНО 07:20 (Никита): вместо крутящейся шестерни — НЕПОДВИЖНЫЙ УЗОР из шестерёнок на фасаде
	# донжона (латунь и медь, разные размеры, зубья «входят» друг в друга — как механизм часов).
	for gp in [[1.2, Vector3(0, 6.0, 3.62)], [0.7, Vector3(-1.75, 6.55, 3.6)], [0.55, Vector3(1.6, 5.2, 3.6)],
			[0.4, Vector3(-1.3, 5.0, 3.61)], [0.45, Vector3(1.45, 6.9, 3.61)], [0.3, Vector3(-2.3, 5.75, 3.62)]]:
		var gr := _gear(gp[0], KEEP_POS + gp[1], Color(0.82, 0.62, 0.26) if gp[0] > 0.5 else Color(0.72, 0.4, 0.22))
		gr.rotation.z = randf() * TAU            # зубья в разных положениях — естественнее


# ИЗМЕНЕНО 23.12, 04:20 (Last Wall): ворота базы — раньше этот код шёл сразу после донжона, теперь отдельная функция
func _build_gate() -> void:
	# ИЗМЕНЕНО 24.12, 00:40 (Никита: «ворота — более реальные модели»): ворота по концепту ChatGPT
	#   04_main_gate — модель op_gate.glb (outpost_props.py): бетонные столбы с полосами, ферма с лампами,
	#   маячок, шлагбаум снаружи и две СДВИЖНЫЕ створки Door_L / Door_R (раньше — распашные двери контейнера).
	#   Модель «смотрит» в −Z (вглубь), а шлагбаум должен быть снаружи (+Z) — поворачиваем на 180°.
	# ИЗМЕНЕНО 24.12, 02:30: ворота 3 уровней (концепты 33–35) — уровень = уровень Инженерного цеха
	#   (он и так «укрепляет стену»). 0–1 → двери контейнера, 2 → стальные створки, 3 → крепостные.
	if _gate_node:
		_gate_node.queue_free()
	_gate_doors.clear()
	_gate_door_home.clear()
	var gate_level := clampi(Profile.building_level("workshop"), 1, 3)
	var gate: Node3D = load("res://assets/models/outpost/op_gate_%d.glb" % gate_level).instantiate()
	_gate_node = gate
	gate.position = Vector3(0, 0, _front_z(0.0))
	gate.rotation.y = PI
	gate.scale = Vector3(GATE_SCALE, 1.0, 1.0)   # ИЗМЕНЕНО 24.12, 03:55: ворота шире (под новый проём)
	add_child(gate)
	ModelTex.apply(gate)
	for door_name in ["Door_L", "Door_R"]:
		var door := gate.find_child(door_name, true, false) as Node3D
		if door:
			_gate_doors.append(door)
			_gate_door_home.append(door.position)
	# ИЗМЕНЕНО 24.12, 02:30: стрела шлагбаума (отдельный узел «Boom» в модели ворот)
	_gate_boom = gate.find_child("Boom", true, false) as Node3D


var _gate_door_home: Array = []   # ИЗМЕНЕНО 24.12, 00:40: где створки стоят закрытыми
var _gate_boom: Node3D            # ИЗМЕНЕНО 24.12, 02:30: стрела шлагбаума (ссылка из переменной — mesh_merge её не склеит)


# ИЗМЕНЕНО 24.12, 02:30 (Никита: «шлагбаум поднимается, когда машина проходит»):
#   стрела лежит вдоль −X от столбика; поворот вокруг Z на −90° поднимает её конец вертикально вверх.
#   Поднимается быстро (0.8 с), опускается медленнее с лёгким «отскоком» в конце (TRANS_BACK).
func set_boom_open(open: bool) -> void:
	if _gate_boom == null:
		return
	var t := create_tween()
	if open:
		t.tween_property(_gate_boom, "rotation:z", -PI / 2.0 * 0.95, 0.8).set_trans(Tween.TRANS_SINE)
	else:
		t.tween_property(_gate_boom, "rotation:z", 0.0, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
var _gate_node: Node3D = null      # ИЗМЕНЕНО 24.12, 02:30: модель ворот — меняется с уровнем Инженерного цеха


# ИЗМЕНЕНО 24.12, 00:40: открыть/закрыть ворота. Створка уезжает вбок на 2.5 м — в ту сторону, где она
#   стоит (знак её X), то есть за столб. Время — сколько секунд едет. Возвращает твин (для цепочек).
func set_gate_open(open: bool, time: float = 1.4) -> Tween:
	var tween := create_tween().set_parallel(true)
	for k in _gate_doors.size():
		var home: Vector3 = _gate_door_home[k]
		var side := signf(home.x)
		var target := home + Vector3(side * 2.5, 0, 0) if open else home
		tween.tween_property(_gate_doors[k], "position", target, time).set_trans(Tween.TRANS_SINE)
	return tween


func _build_gate_old() -> void:
	# ИЗМЕНЕНО 24.12, 00:40: старые распашные ворота-контейнер и решётка — оставлены для истории (не вызывается)
	# Ворота: две створки в проёме передней стены (открываются при «открытии замка»)
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(2.5 * side, 0, _front_z(2.5))
		add_child(pivot)
		# ИЗМЕНЕНО 22.12, 06:55 (решение Никиты): ЖЕЛЕЗНЫЕ ВОРОТА (стимпанк) — створки из листового железа
		# на клёпках, латунные полосы-усилители, по центру створки — шестерня-замок.
		# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): створки — двери морского контейнера (как ворота в бою): гофра, запорные штанги
		var door := _box(Vector3(2.5, 3.4, 0.3), Vector3(-1.25 * side, 1.7, 0), Color.WHITE, pivot)
		door.material_override = ModelTex._material("Container")
		for x in [0.4, 0.8, 1.2, 1.6, 2.0]:
			_box(Vector3(0.09, 3.2, 0.36), Vector3(-x * side, 1.7, 0), Color(0.2, 0.24, 0.2), pivot)       # рёбра гофры
		for x in [0.7, 1.8]:
			_box(Vector3(0.06, 3.3, 0.44), Vector3(-x * side, 1.7, 0), Color(0.18, 0.18, 0.2), pivot)     # штанги
			_box(Vector3(0.3, 0.07, 0.5), Vector3(-(x + 0.12) * side, 1.4, 0), Color(0.18, 0.18, 0.2), pivot)
		_gate_doors.append(pivot)
	# Подъёмная решётка (portcullis) — поднята над проёмом, видны нижние зубья. Железные прутья.
	var grate := Node3D.new()
	grate.position = Vector3(0, 3.2, _front_z(0.0) - 0.45)
	add_child(grate)
	for k in 7:
		_box(Vector3(0.12, 1.6, 0.12), Vector3(-2.1 + k * 0.7, 0.8, 0), Color(0.22, 0.22, 0.24), grate)
		_box(Vector3(0.16, 0.25, 0.16), Vector3(-2.1 + k * 0.7, -0.12, 0), Color(0.22, 0.22, 0.24), grate)   # зубья вниз
	for y in [0.3, 1.1]:
		_box(Vector3(4.6, 0.12, 0.14), Vector3(0, y, 0), Color(0.22, 0.22, 0.24), grate)
	# ворот с цепью сбоку проёма
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): латунный ворот-шестерня у ворот убран


# ===============================================================
# ТРУБЫ: вдоль боковых стен, поперёк над дорогой, вертикальные стояки у котла
# ===============================================================
func _build_pipes() -> void:
	var copper := Color(0.72, 0.4, 0.22)
	var brass := Color(0.85, 0.63, 0.25)
	# ИЗМЕНЕНО (23:58): трубы идут вдоль выгнутых стен — кусками между точками кривой
	for sgn in [-1.0, 1.0]:
		var z := 10.0
		while z > -26.0:
			var z2 := maxf(z - 4.0, -26.0)
			var a := Vector3(sgn * (side_wall_x(z) - 1.4), 0, z)
			var b := Vector3(sgn * (side_wall_x(z2) - 1.4), 0, z2)
			_pipe(a + Vector3(0, 1.4, 0), b + Vector3(0, 1.4, 0), 0.22, copper, brass)
			_pipe(a + Vector3(0, 2.3, 0), b + Vector3(0, 2.3, 0), 0.14, copper.darkened(0.15), brass)
			z = z2
	# ИЗМЕНЕНО (решение Никиты 23:53): труба-«палка» поперёк двора УБРАНА — только мешала
	# Вентили на трубе (красные колёсики)
	for z in [-20.0, -2.0, 6.0]:
		for sgn in [-1.0, 1.0]:
			var wheel := _cyl(0.3, 0.3, 0.06, Vector3(sgn * (side_wall_x(z) - 1.1), 1.4, z), Color(0.7, 0.12, 0.1), 10)
			wheel.rotation.z = PI / 2


# Труба от a до b: цилиндр + латунные фланцы каждые 3 м
func _pipe(a: Vector3, b: Vector3, radius: float, color: Color, flange: Color) -> void:
	var length := a.distance_to(b)
	var pipe := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 8
	pipe.mesh = cyl
	pipe.material_override = _mat(color, 0.6)
	add_child(pipe)
	pipe.position = (a + b) / 2.0
	# Цилиндр по умолчанию вертикальный (ось Y) → поворачиваем его вдоль a→b
	var dir := (b - a).normalized()
	pipe.basis = Basis(Quaternion(Vector3.UP, dir))
	var count := int(length / 3.0)
	for k in count + 1:
		var ring := MeshInstance3D.new()
		var rc := CylinderMesh.new()
		rc.top_radius = radius * 1.4
		rc.bottom_radius = radius * 1.4
		rc.height = 0.15
		rc.radial_segments = 8
		ring.mesh = rc
		ring.material_override = _mat(flange, 0.5)
		add_child(ring)
		ring.position = a.lerp(b, float(k) / maxf(count, 1))
		ring.basis = pipe.basis


# ИЗМЕНЕНО (22:50): ЗАПАСНОЙ УЧАСТОК — как настоящая разметка стройки в старом городе:
# утоптанная земля (текстура двора, чуть темнее), 4 деревянных колышка по углам и верёвка между ними.
# Ни таблички, ни «+» — нажать на него пока нельзя, это просто зарезервированное место.
func _build_reserved(pos: Vector3) -> void:
	var ground := _box(Vector3(PLOT_SIZE, 0.04, PLOT_SIZE), pos + Vector3(0, 0.03, 0), Color.WHITE)
	ground.material_override = TexLib.mat("courtyard", Color(0.78, 0.74, 0.7))
	var wild := Node3D.new()                     # ИЗМЕНЕНО 06:35: пустырь вместо картинки-рамки
	wild.position = pos
	add_child(wild)
	_make_wild_plot(wild, int(pos.x * 1000.0 + pos.z))
	var half := PLOT_SIZE / 2
	var corners := [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half), Vector3(-half, 0, half)]
	for k in 4:
		var a: Vector3 = pos + corners[k]
		var b: Vector3 = pos + corners[(k + 1) % 4]
		_box(Vector3(0.12, 0.7, 0.12), a + Vector3(0, 0.35, 0), Color(0.45, 0.32, 0.2))      # колышек
		var rope := _box(Vector3(0.03, 0.03, a.distance_to(b)), (a + b) / 2 + Vector3(0, 0.55, 0), Color(0.75, 0.66, 0.48))
		rope.rotation.y = atan2(b.x - a.x, b.z - a.z)                                       # верёвка от колышка к колышку


# ===============================================================
# ПЛОЩАДКИ: каменная плита с латунной рамкой, табличка с названием, «+» если пусто
# ===============================================================
func _build_plot(id: String) -> void:
	var pos: Vector3 = PLOTS[id]
	# ИЗМЕНЕНО 24.12, 01:40: коричневая плита и жёлтая рамка под зданием убраны — у моделей своё основание
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96
	label.outline_size = 18
	label.modulate = Color(1.0, 0.88, 0.55)
	label.position = pos + Vector3(0, 4.6, PLOT_SIZE / 2)
	label.visible = SHOW_LABELS
	add_child(label)
	_labels[id] = label


func _update_label(id: String) -> void:
	var level := Profile.building_level(id)
	var name_text := tr(Profile.BUILDINGS[id].name)
	_labels[id].text = ("+ " + name_text) if level == 0 else ("%s  %s" % [name_text, tr("Lv. %d") % level])
	_labels[id].modulate = Color(0.75, 0.75, 0.75) if level == 0 else Color(1.0, 0.88, 0.55)
	# ИЗМЕНЕНО (22:14): вторая строка — сколько накопилось на складе. Полный склад — зелёная надпись.
	if level > 0 and not Profile.BUILDINGS[id].produce.is_empty():
		var have := Profile.stored(id)
		for res in have:
			_labels[id].text += "\n%s %d %s" % ["▲", have[res], tr(Profile.RES_NAMES[res])]
		if Profile.is_storage_full(id):
			_labels[id].text += "  " + tr("FULL!")
			_labels[id].modulate = Color(0.55, 1.0, 0.55)


# ИЗМЕНЕНО (22:14): обновить все таблички (хаб зовёт раз в секунду)
func refresh_labels() -> void:
	for id in _labels:
		_update_label(id)


# Перестроить здание на площадке по текущему уровню. animate — «стройка»: здание вырастает из земли.
func refresh_building(id: String, animate: bool = true) -> void:
	if _steam and animate:
		_steam.rebuild()           # ИЗМЕНЕНО (23:35): новое здание → новый отвод трубы, другое давление
		_belts.rebuild()           # ИЗМЕНЕНО (23:45): новое здание → новые ленты и рука-робот
		_steam.call_deferred("merge_after_rebuild")   # ИЗМЕНЕНО (02:40): и снова склеить
		_belts.call_deferred("merge_after_rebuild")
	if id == KEEP_ID:
		# Донжон стоит всегда; «построенный» котёл — это дым из его труб
		_update_label(id)
		if animate:
			_build_hq()   # ИЗМЕНЕНО 24.12, 01:25: улучшили штаб — новая модель уровня
		var built := Profile.building_level(id) > 0
		_smokers = _smokers.filter(func(s): return not _keep_smokers.has(s[0]))
		if built:
			for chimney in _keep_smokers:
				_smokers.append([chimney, Color(0.92, 0.92, 0.95), 0.7, randf()])
			if animate:
				Effects.play_sound("build")
		return
	if _building_nodes.has(id):
		var old: Node3D = _building_nodes[id]
		_spinners = _spinners.filter(func(s): return is_instance_valid(s[0]) and not old.is_ancestor_of(s[0]))
		_smokers = _smokers.filter(func(s): return not old.is_ancestor_of(s[0]))
		_belt_boxes = _belt_boxes.filter(func(b): return not old.is_ancestor_of(b))
		old.queue_free()
		_building_nodes.erase(id)
	_update_label(id)
	if id == "radio":
		_refresh_pad()                     # ИЗМЕНЕНО 25.12, 23:30: площадка вертолёта растёт вместе с вышкой
	if animate:
		_merge_buildings.call_deferred()   # ИЗМЕНЕНО 24.12, 06:10: после стройки — пересклеить здания
	var level := Profile.building_level(id)
	if level == 0:
		# ИЗМЕНЕНО (решение Никиты 22.12, 01:46): пустой участок — нарисованная рамка «место для стройки»
		# (build_plot_marker от ChatGPT: латунные столбики, верёвка, табличка) — видно, куда строить
		# ИЗМЕНЕНО 22.12, 06:35 (Никита: «место для дома — картинка, а должно быть необлагороженное место»):
		# вместо нарисованной рамки — 3D «пустырь» (см. _make_wild_plot).
		var wild := Node3D.new()
		wild.position = PLOTS[id]
		add_child(wild)
		_make_wild_plot(wild, id.hash(), id)
		_building_nodes[id] = wild
		return
	var root := Node3D.new()
	root.position = PLOTS[id]
	add_child(root)
	_building_nodes[id] = root
	var grow := 1.0 + 0.12 * (level - 1)       # с уровнем здание чуть выше и больше
	root.scale = _size_of(id)     # ИЗМЕНЕНО 26.12.2026, 13:20: у каждого здания свой размер (SIZES).  Раньше: ИЗМЕНЕНО 22.12, 07:20 (Никита): здания на 15% больше и выше
	# ИЗМЕНЕНО 23.12, 04:20 (Last Wall): здания базы — модели по эскизам (blender_scripts/base_buildings.py).
	# Уровни 1–2 → вариант _1 («на коленке»), уровень 3 и выше → _3 (укреплённый).
	# Модель «смотрит» перед собой (−Z); поворачиваем её лицом к центру двора.
	# ИЗМЕНЕНО 24.12, 00:25: под каждым зданием — мягкое тёмное пятно (как затенение у основания).
	#   Здание «стоит» на земле даже на «Низкой» графике, где тени от солнца нет.
	root.add_child(BlobShadow.make(Vector2(PLOT_SIZE * 1.6, PLOT_SIZE * 1.6), 0.5))   # ИЗМЕНЕНО 24.12, 02:10: шире плиты — тень видна вокруг основания
	# ИЗМЕНЕНО 24.12, 04:05: ВТОРОЕ пятно — «тень от солнца»: вытянуто и сдвинуто в сторону, куда светит солнце.
	#   Видно даже на «Низкой» графике, где настоящих теней нет. Направление берём у самого солнца:
	#   свет идёт вдоль −Z его поворота; нам нужна горизонтальная часть этого вектора.
	var light_dir: Vector3 = -_sun.global_transform.basis.z if _sun else Vector3(-0.55, -0.6, -0.83)
	var flat := Vector3(light_dir.x, 0, light_dir.z).normalized()
	var drop := BlobShadow.make(Vector2(PLOT_SIZE * 1.1, PLOT_SIZE * 2.0), 0.38)
	drop.position = flat * PLOT_SIZE * 0.55 + Vector3(0, 0.035, 0)
	drop.rotation.y = atan2(flat.x, flat.z)
	root.add_child(drop)
	if BUILDING_MODELS.has(id):
		var model: Node3D = load("res://assets/models/buildings/bld2_%s_%d.glb" % [BUILDING_MODELS[id], clampi(level, 1, 3)]).instantiate()
		# ИЗМЕНЕНО 24.12, 01:25: размер уже заложен в модель каждого уровня (плита 3.4 / 4.2 / 4.8 м) — не масштабируем
		var face := plot_facing(id)
		model.rotation.y = atan2(-face.x, -face.z)
		root.add_child(model)
		ModelTex.apply(model)
		for point in model.find_children("SmokePoint*", "Node3D", true, false):
			_smokers.append([point, Color(0.35, 0.35, 0.37), 0.5, randf()])   # дым генераторов — тёмный
		for spin in model.find_children("Spin_*", "Node3D", true, false):
			_spinners.append([spin, Vector3(0, 1, 0), 1.5])
	else:
		match id:
			"boiler": _make_boiler(root, grow)
			"sawmill": _make_sawmill(root, grow)
			"foundry": _make_foundry(root, grow)
			"market": _make_market(root, grow)
			"ammo": _make_ammo(root, grow)
			"workshop": _make_workshop(root, grow)
			"lab": _make_lab(root, grow)
			"quarry": _make_quarry(root, grow)   # ИЗМЕНЕНО 08:25
			"power": _make_power(root, grow)     # ИЗМЕНЕНО 08:40
	if id == "workshop" and animate:
		_build_gate()                         # ИЗМЕНЕНО 24.12, 02:30: улучшили Инженерный цех — ворота крепче
	_build_wires.call_deferred()             # ИЗМЕНЕНО 09:00: провода — к новому/улучшенному зданию
	if animate:
		# Стройка: из-под земли, с «пружинкой», пыль и звук
		root.scale = Vector3(1, 0.01, 1)
		var tween := root.create_tween()
		# ИЗМЕНЕНО 25.12, 23:30: растём до 1.15 × 1.25, как все здания. Было Vector3.ONE — новое здание оставалось меньше соседних
		tween.tween_property(root, "scale", _size_of(id), 1.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Effects.puff(self, root.position + Vector3(0, 0.5, 0), Vector3.UP, Color(0.6, 0.55, 0.48), 14, 0.6, 1.4)
		Effects.play_sound("build")


# ИЗМЕНЕНО 25.12, 23:30: ВЕРТОЛЁТНАЯ ПЛОЩАДКА при Радиовышке. Строит модель площадки нужного уровня (нет вышки — нет площадки).
# Кладём её в _building_nodes под своим именем "pad": тогда _merge_buildings склеит её вместе со зданиями
# и она не добавит лишних команд рисования.
func _refresh_pad() -> void:
	if _building_nodes.has("pad"):
		_building_nodes["pad"].queue_free()
		_building_nodes.erase("pad")
	var level := Profile.building_level("radio")
	if level == 0:
		return
	var root := Node3D.new()
	root.position = PAD_POS
	add_child(root)
	root.scale = Vector3(1.15, 1.0, 1.15)            # как у зданий, но не выше: вертолёт садится на высоту 0.35 м
	var model: Node3D = load("res://assets/models/buildings/bld2_helipad_%d.glb" % clampi(level, 1, 3)).instantiate()
	model.rotation.y = -PI / 2.0                     # лицом во двор (к +X), как весь левый ряд
	root.add_child(model)
	ModelTex.apply(model)
	_building_nodes["pad"] = root


# ===============================================================
# ЗДАНИЯ (простые фигуры). Координаты — от центра площадки.
# ===============================================================
func _make_boiler(root: Node3D, g: float) -> void:
	_box(Vector3(4, 1.0, 3.6), Vector3(0, 0.5, 0), Color(0.5, 0.26, 0.2), root)                 # кирпичное основание
	var tank := _cyl(1.4, 1.4, 3.0 * g, Vector3(0, 1.0 + 1.5 * g, 0), Color(0.72, 0.4, 0.22), 14, root)
	tank.rotation.z = 0.0
	_cyl(1.45, 1.45, 0.2, Vector3(0, 1.4, 0), Color(0.85, 0.63, 0.25), 14, root)                # латунные обручи
	_cyl(1.45, 1.45, 0.2, Vector3(0, 1.0 + 2.6 * g, 0), Color(0.85, 0.63, 0.25), 14, root)
	var chimney := _cyl(0.35, 0.4, 3.0, Vector3(1.3, 1.0 + 3.0 * g + 0.5, -0.8), Color(0.25, 0.24, 0.24), 8, root)
	_smokers.append([chimney, Color(0.92, 0.92, 0.95), 0.5, 0.0])                              # пар
	var gauge := _cyl(0.3, 0.3, 0.08, Vector3(0, 1.0 + 1.6 * g, 1.42), Color(1.0, 0.9, 0.6), 12, root)
	gauge.rotation.x = PI / 2
	gauge.material_override = _glow(Color(1.0, 0.85, 0.5))


func _make_sawmill(root: Node3D, g: float) -> void:
	_box(Vector3(4.2, 2.0 * g, 3.2), Vector3(0, 1.0 * g, -0.4), Color(0.45, 0.3, 0.18), root)   # деревянный сарай
	var roof := _box(Vector3(4.6, 0.25, 2.2), Vector3(0, 2.0 * g + 0.5, -0.9), Color(0.35, 0.2, 0.12), root)
	roof.rotation.x = 0.45
	var roof2 := _box(Vector3(4.6, 0.25, 2.2), Vector3(0, 2.0 * g + 0.5, 0.1), Color(0.35, 0.2, 0.12), root)
	roof2.rotation.x = -0.45
	var saw := _cyl(0.9, 0.9, 0.06, Vector3(1.2, 1.0, 1.6), Color(0.75, 0.75, 0.78), 16, root)  # круглая пила
	saw.rotation.z = PI / 2
	_spinners.append([saw, Vector3(0, 1, 0), 8.0])
	for k in 3:                                                                                   # штабель брёвен
		var log_node := _cyl(0.25, 0.25, 2.0, Vector3(-1.2, 0.25 + k * 0.45, 1.7 - (k % 2) * 0.2), Color(0.5, 0.33, 0.18), 8, root)
		log_node.rotation.z = PI / 2


func _make_foundry(root: Node3D, g: float) -> void:
	_box(Vector3(4.2, 2.6 * g, 3.6), Vector3(0, 1.3 * g, 0), Color(0.3, 0.2, 0.18), root)       # тёмный кирпич
	var door := _box(Vector3(1.4, 1.2, 0.1), Vector3(0, 0.7, 1.82), Color(1.0, 0.5, 0.1), root)   # печь светится
	door.material_override = _fire_glow(Color(1.0, 0.45, 0.1), 2.5)   # ИЗМЕНЕНО 08:00: живой огонь
	for x in [-1.2, 1.2]:
		var chimney := _cyl(0.35, 0.45, 3.5 * g, Vector3(x, 2.6 * g + 1.7 * g, -1.0), Color(0.22, 0.2, 0.2), 8, root)
		_smokers.append([chimney, Color(0.25, 0.22, 0.2), 0.4, randf()])                         # чёрный дым


# ИЗМЕНЕНО 22.12, 07:30 (Никита: «рынок — показать, что это рынок, знаки»):
# три ларька с навесами + ВЫВЕСКА на столбе (кованый кронштейн, доска с золотой монетой и мешком),
# флажки-гирлянда, бочки, ящики, товар на прилавках, весы.
func _make_market(root: Node3D, g: float) -> void:
	var colors := [Color(0.8, 0.2, 0.15), Color(0.2, 0.45, 0.75), Color(0.85, 0.7, 0.2)]
	var goods := [Color(0.9, 0.35, 0.2), Color(0.55, 0.75, 0.3), Color(0.95, 0.8, 0.35)]
	for k in 3:
		var x := -1.5 + k * 1.5
		_box(Vector3(1.2, 0.9, 1.0), Vector3(x, 0.45, 0.6), Color(0.45, 0.3, 0.18), root)        # прилавок
		for j in 3:                                                                                 # товар на прилавке
			_sphere(0.13, Vector3(x - 0.35 + j * 0.35, 0.98, 0.6), goods[(k + j) % 3], root)
		for p in [-0.55, 0.55]:
			_cyl(0.05, 0.05, 1.8 * g, Vector3(x + p, 0.9 * g, 0.1), Color(0.3, 0.2, 0.12), 5, root)
		var awning := _box(Vector3(1.4, 0.1, 1.3), Vector3(x, 1.8 * g, 0.4), colors[k], root)   # навес
		awning.rotation.x = 0.25
	# весы на среднем прилавке
	_cyl(0.03, 0.03, 0.4, Vector3(0, 1.1, 0.9), Color(0.82, 0.62, 0.26), 5, root)
	_box(Vector3(0.5, 0.03, 0.03), Vector3(0, 1.3, 0.9), Color(0.82, 0.62, 0.26), root)
	for x in [-0.25, 0.25]:
		_cyl(0.09, 0.06, 0.04, Vector3(x, 1.18, 0.9), Color(0.82, 0.62, 0.26), 8, root)
	# вывеска: столб + кронштейн + доска + золотая монета и мешок
	_cyl(0.07, 0.09, 3.2 * g, Vector3(-2.7, 1.6 * g, 1.2), Color(0.2, 0.2, 0.22), 6, root)
	_box(Vector3(0.9, 0.06, 0.06), Vector3(-2.3, 3.1 * g, 1.2), Color(0.2, 0.2, 0.22), root)
	_box(Vector3(0.8, 0.6, 0.08), Vector3(-2.1, 2.65 * g, 1.2), Color(0.45, 0.3, 0.18), root)
	var coin := _cyl(0.2, 0.2, 0.05, Vector3(-2.25, 2.65 * g, 1.26), Color(1.0, 0.8, 0.25), 12, root)
	coin.rotation.x = PI / 2
	_sphere(0.17, Vector3(-1.93, 2.6 * g, 1.27), Color(0.6, 0.45, 0.28), root)                   # мешок
	# гирлянда флажков над прилавками
	for k in 7:
		var f := _box(Vector3(0.18, 0.22, 0.02), Vector3(-2.0 + k * 0.67, 2.0 * g + absf(k - 3) * 0.04, 1.05), colors[k % 3], root)
		f.rotation.z = PI / 4
	# ящики и бочки
	for k in 4:
		_box(Vector3(0.6, 0.6, 0.6), Vector3(-1.6 + k * 1.0, 0.3, -1.4), Color(0.55, 0.38, 0.2), root)
	for x in [1.9, 2.4]:
		_cyl(0.3, 0.27, 0.75, Vector3(x, 0.38, -0.2), Color(0.45, 0.3, 0.18), 10, root)
	# ИЗМЕНЕНО 07:40 (Никита: «рынок побольше, выше, повозки»): крытый ряд позади ларьков (выше всех) +
	# телега с товаром сбоку.
	_box(Vector3(4.6, 2.6 * g, 1.2), Vector3(0, 1.3 * g, -2.0), Color(0.55, 0.42, 0.3), root)       # крытый ряд
	var roof := _box(Vector3(4.9, 0.12, 1.8), Vector3(0, 2.6 * g + 0.35, -1.85), Color(0.6, 0.25, 0.18), root)
	roof.rotation.x = -0.35
	for x in [-1.6, 0.0, 1.6]:
		_box(Vector3(0.9, 1.2, 0.06), Vector3(x, 1.0, -1.38), Color(0.25, 0.18, 0.12), root)       # проёмы лавок
	var cart := Node3D.new()
	cart.position = Vector3(2.6, 0, 1.3)
	cart.rotation.y = 0.4
	root.add_child(cart)
	_box(Vector3(1.0, 0.35, 1.6), Vector3(0, 0.6, 0), Color(0.5, 0.36, 0.22), cart)
	for z in [-0.5, 0.5]:
		for side in [-1.0, 1.0]:
			var w := _cyl(0.3, 0.3, 0.08, Vector3(side * 0.55, 0.3, z), Color(0.3, 0.22, 0.14), 10, cart)
			w.rotation.z = PI / 2
	for k in 3:
		_sphere(0.18, Vector3(-0.2 + k * 0.2, 0.9, -0.3 + k * 0.3), [Color(0.9, 0.5, 0.2), Color(0.55, 0.75, 0.3), Color(0.9, 0.8, 0.3)][k], cart)
	_box(Vector3(0.06, 0.06, 1.4), Vector3(0, 0.55, 1.4), Color(0.45, 0.3, 0.18), cart)            # оглобля


# ИЗМЕНЕНО 22.12, 07:30 (Никита: «патронный завод сделан странно — продумать»):
# ЦЕХ из красного кирпича с пилообразной крышей (стеклянные скаты светятся), высокая труба с
# латунными кольцами и дымом, над воротами — латунный СНАРЯД-вывеска, рампа с лентой (ящики едут
# в цех), козловой кран, пирамида снарядов.
func _make_ammo(root: Node3D, g: float) -> void:
	var brick := Color(0.55, 0.28, 0.2)
	_box(Vector3(4.4, 2.2 * g, 2.8), Vector3(0, 1.1 * g, -0.8), brick, root)                    # цех
	_box(Vector3(4.6, 0.2, 3.0), Vector3(0, 2.2 * g + 0.05, -0.8), Color(0.3, 0.28, 0.27), root)   # карниз
	for k in 3:                                                                                   # пилообразная крыша
		var tooth := _box(Vector3(1.4, 0.12, 1.3), Vector3(-1.45 + k * 1.45, 2.2 * g + 0.5, -0.8), Color(0.3, 0.3, 0.32), root)
		tooth.rotation.z = 0.55
		var glass := _box(Vector3(0.05, 0.75, 1.2), Vector3(-0.85 + k * 1.45, 2.2 * g + 0.45, -0.8), Color(1.0, 0.8, 0.45), root)
		glass.material_override = _fire_glow(Color(1.0, 0.78, 0.4), 1.2)   # цех работает и ночью — окна мерцают
	_box(Vector3(1.4, 1.4 * g, 0.1), Vector3(0, 0.7 * g, 0.62), Color(0.2, 0.18, 0.17), root)      # ворота цеха
	var shell := _cyl(0.22, 0.22, 0.8, Vector3(0, 1.75 * g, 0.75), Color(0.85, 0.63, 0.25), 10, root)   # снаряд-вывеска
	shell.rotation.z = PI / 2
	var tip := _cyl(0.0, 0.22, 0.35, Vector3(0.57, 1.75 * g, 0.75), Color(0.72, 0.4, 0.22), 10, root)
	tip.rotation.z = -PI / 2
	var chimney := _cyl(0.32, 0.4, 3.4 * g, Vector3(1.8, 1.7 * g + 1.0, -1.8), brick.darkened(0.15), 10, root)
	for y in [0.9, 1.9, 2.9]:
		_cyl(0.42, 0.42, 0.1, Vector3(1.8, y * g + 1.0, -1.8), Color(0.82, 0.62, 0.26), 10, root)
	_smokers.append([chimney, Color(0.6, 0.58, 0.58), 0.6, 0.0])
	# ИЗМЕНЕНО 08:05 (решение Никиты): ленты-конвейера нет и тут — вместо неё штабель ящиков у ворот цеха
	for k in 5:
		_box(Vector3(0.5, 0.4, 0.5), Vector3(-1.6 + (k % 3) * 0.55, 0.2 + (k / 3) * 0.4, 1.3), Color(0.45, 0.5, 0.25), root)
	for x in [-2.1, 2.1]:                                                                          # козловой кран
		_box(Vector3(0.12, 2.6 * g, 0.12), Vector3(x, 1.3 * g, 1.75), Color(0.82, 0.62, 0.26), root)
	_box(Vector3(4.4, 0.15, 0.15), Vector3(0, 2.6 * g, 1.75), Color(0.82, 0.62, 0.26), root)
	_box(Vector3(0.35, 0.3, 0.3), Vector3(-0.8, 2.4 * g, 1.75), Color(0.3, 0.3, 0.32), root)
	for row in 3:                                                                                  # пирамида снарядов
		for k in 3 - row:
			var sh := _cyl(0.13, 0.13, 0.55, Vector3(-2.3 + k * 0.28 + row * 0.14, 0.15 + row * 0.24, -2.5), Color(0.85, 0.63, 0.25), 8, root)
			sh.rotation.z = PI / 2


# ИЗМЕНЕНО 22.12, 07:40 (Никита: «мастерская стен — добывать глину, печи»):
# КАРЬЕР ГЛИНЫ (яма с бурой глиной и лужей, лопата, тачка), КУПОЛЬНАЯ ПЕЧЬ для обжига кирпича
# (светящийся зев, труба с дымом), стеллаж сушки (ряды сырых кирпичей), штабеля готового кирпича
# и каменных блоков, кран над штабелем (поворачивается).
func _make_workshop(root: Node3D, g: float) -> void:
	var clay := Color(0.55, 0.36, 0.24)
	# карьер: тёмная яма + ободок, глина, лужица
	var pit := _cyl(1.1, 0.8, 0.3, Vector3(-1.4, 0.05, 1.1), clay.darkened(0.35), 12, root)
	_cyl(1.25, 1.25, 0.12, Vector3(-1.4, 0.12, 1.1), clay, 12, root)                              # ободок карьера
	_cyl(0.45, 0.45, 0.03, Vector3(-1.2, 0.2, 1.2), Color(0.35, 0.45, 0.55), 10, root)          # лужа
	var shovel := _box(Vector3(0.05, 1.0, 0.05), Vector3(-0.6, 0.55, 1.5), Color(0.45, 0.3, 0.18), root)
	shovel.rotation.z = 0.4
	_box(Vector3(0.6, 0.3, 0.4), Vector3(-0.2, 0.3, 1.9), Color(0.4, 0.3, 0.2), root)              # тачка
	# печь-купол
	var kiln := _sphere(1.0, Vector3(1.2, 0.5, -0.8), Color(0.6, 0.35, 0.25), root)
	kiln.scale = Vector3(1.0, 1.1 * g, 1.0)
	var mouth := _box(Vector3(0.6, 0.5, 0.1), Vector3(1.2, 0.45, 0.2), Color(1.0, 0.5, 0.15), root)
	mouth.material_override = _fire_glow(Color(1.0, 0.45, 0.12), 2.0)                               # огонь в зеве
	var chimney := _cyl(0.2, 0.25, 1.8 * g, Vector3(1.6, 1.4 * g + 0.5, -1.2), Color(0.45, 0.3, 0.25), 8, root)
	_smokers.append([chimney, Color(0.55, 0.52, 0.5), 0.8, 0.0])
	# стеллаж сушки: две полки с рядами сырых (светлых) кирпичей
	for shelf in 2:
		_box(Vector3(1.8, 0.06, 0.5), Vector3(-1.2, 0.45 + shelf * 0.5, -1.4), Color(0.45, 0.3, 0.18), root)
		for k in 6:
			_box(Vector3(0.22, 0.12, 0.4), Vector3(-2.0 + k * 0.3, 0.55 + shelf * 0.5, -1.4), Color(0.72, 0.55, 0.42), root)
	# штабель готового кирпича (красный) и каменных блоков
	for k in 6:
		_box(Vector3(0.5, 0.3, 0.5), Vector3(0.4 + (k % 3) * 0.52, 0.15 + (k / 3) * 0.3, 1.4), Color(0.62, 0.3, 0.22), root)
	# кран над штабелем (поворачивается)
	_cyl(0.12, 0.15, 3.6 * g, Vector3(2.2, 1.8 * g, 1.6), Color(0.3, 0.3, 0.32), 8, root)
	var arm_pivot := Node3D.new()
	arm_pivot.position = Vector3(2.2, 3.6 * g, 1.6)
	root.add_child(arm_pivot)
	_box(Vector3(0.15, 0.15, 2.4), Vector3(0, 0, -0.8), Color(0.85, 0.63, 0.25), arm_pivot)
	_cyl(0.02, 0.02, 1.4, Vector3(0, -0.7, -1.8), Color(0.2, 0.2, 0.2), 4, arm_pivot)
	_box(Vector3(0.5, 0.3, 0.5), Vector3(0, -1.5, -1.8), Color(0.62, 0.3, 0.22), arm_pivot)
	_spinners.append([arm_pivot, Vector3(0, 1, 0), 0.25])


# ===============================================================
# ИЗМЕНЕНО 22.12, 08:40 (решение Никиты): ЭЛЕКТРОСТАНЦИЯ. Кирпичный машинный зал с медными
# шинами, перед ним 3 высоких КАТУШКИ ТЕСЛЫ (медная обмотка-кольца, латунный шар наверху).
# Между шарами соседних катушек «играет» МОЛНИЯ: ломаная из нескольких светящихся отрезков,
# каждые ~0.07 с её изломы перерисовываются случайно (так молния дрожит и мечется),
# иногда разряд «перескакивает» на другую пару катушек или гаснет на миг. Ночью — ярче.
# ===============================================================
const ARC_SEGS := 7
var _arcs: Array = []          # {a, b (концы, мировые), segs (узлы-отрезки), timer}

func _make_power(root: Node3D, g: float) -> void:
	var brick := Color(0.5, 0.3, 0.24)
	_box(Vector3(3.6, 2.0 * g, 2.0), Vector3(0, 1.0 * g, -1.3), brick, root)                    # машинный зал
	var roof := _box(Vector3(3.9, 0.12, 2.4), Vector3(0, 2.0 * g + 0.25, -1.3), Color(0.3, 0.3, 0.34), root)
	roof.rotation.x = 0.12
	for x in [-1.1, 0.0, 1.1]:                                                                    # окна-светятся голубым
		var w := _box(Vector3(0.5, 0.7, 0.05), Vector3(x, 1.1 * g, -0.27), Color(0.6, 0.9, 1.0), root)
		w.material_override = _fire_glow(Color(0.55, 0.85, 1.0), 1.2)
	_box(Vector3(3.6, 0.08, 0.08), Vector3(0, 1.9 * g, -0.25), Color(0.72, 0.4, 0.22), root)      # медная шина
	var tops: Array = []
	for k in 3:
		var x := -1.5 + k * 1.5
		var z := 0.9 + (0.25 if k == 1 else 0.0)
		var h := (2.6 + (0.4 if k == 1 else 0.0)) * g
		_cyl(0.28, 0.34, 0.35, Vector3(x, 0.18, z), Color(0.3, 0.3, 0.32), 10, root)            # изолятор-подставка
		_cyl(0.16, 0.2, h, Vector3(x, h / 2.0 + 0.3, z), Color(0.72, 0.4, 0.22), 10, root)    # медный стержень
		for y in range(4):                                                                       # кольца обмотки
			_cyl(0.3 - y * 0.03, 0.3 - y * 0.03, 0.06, Vector3(x, 0.7 + y * h * 0.2, z), Color(0.82, 0.62, 0.26), 12, root)
		var ball := _sphere(0.3, Vector3(x, h + 0.45, z), Color(0.82, 0.62, 0.26), root)
		tops.append(ball)
	# молнии между соседними шарами (концы считаем позже, когда здание встало в мир)
	for k in 2:
		var arc := {"ta": tops[k], "tb": tops[k + 1], "segs": [], "timer": 0.0, "on": true}
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.7, 0.95, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.55, 0.9, 1.0)
		mat.emission_energy_multiplier = 3.0
		for s in ARC_SEGS:
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.06, 0.06, 1.0)
			seg.mesh = bm
			seg.material_override = mat
			seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(seg)            # отрезки — прямо в замке (мировые координаты), не в здании
			arc.segs.append(seg)
		arc["mat"] = mat
		_arcs.append(arc)


# Перерисовать молнии: ломаная от шара A к шару B. Внутренние точки — на прямой A→B плюс случайный
# сдвиг (больше в середине: sin(π·t)). Каждый отрезок — вытянутый брусок между двумя соседними точками.
# ===============================================================
# ИЗМЕНЕНО 22.12, 09:00 (эпоха РАННЕГО ЭЛЕКТРИЧЕСТВА): ПРОВОДА НА СТОЛБАХ от электростанции
# к каждому построенному зданию — как в городах 1880-х. Провода висят высоко (4 м) — люди и телеги
# проходят под ними, ничего не перегораживают. Провод провисает: высота в точке t (0…1) =
#   прямая между концами − SAG·4·t·(1−t)   (парабола: 0 на концах, максимум провиса посередине).
# Длинный пролёт (> 11 м) — посередине деревянный столб с перекладиной и синими стеклянными изоляторами.
# ===============================================================
const WIRE_SAG := 0.7
var _wires: Node3D

func _build_wires() -> void:
	if _wires:
		_wires.queue_free()
		_wires = null
	if Profile.building_level("power") <= 0:
		return
	_wires = Node3D.new()
	add_child(_wires)
	# ИЗМЕНЕНО 09:10: провода идут ЦЕПОЧКОЙ от здания к соседнему зданию по кругу (как улица столбов),
	# а не «звездой» через площадь — над площадью и дорогами проводов и столбов нет.
	# Порядок по кругу: угол здания вокруг центра замка (atan2). Соседние здания ~9 м — без доп. столбов.
	var ids: Array = []
	for id in PLOTS:
		if Profile.building_level(id) > 0:
			ids.append(id)
	ids.sort_custom(func(x, y): return atan2(PLOTS[x].z - CENTER.z, PLOTS[x].x - CENTER.x) < atan2(PLOTS[y].z - CENTER.z, PLOTS[y].x - CENTER.x))
	var tops := {}
	for id in ids:
		var c: Vector3 = PLOTS[id]
		var out := Vector3(c.x - CENTER.x, 0, c.z - CENTER.z).normalized()
		var top := c + out * (PLOT_SIZE / 2.0 + 0.6) + Vector3(0, 4.2, 0)   # столб — за зданием, со стороны стены
		_pole(top)
		tops[id] = top
	for i in ids.size():
		var a_id: String = ids[i]
		var b_id: String = ids[(i + 1) % ids.size()]
		if a_id == b_id or tops[a_id].distance_to(tops[b_id]) > 20.0:   # ИЗМЕНЕНО 25.12, 23:30: было 14 — участки стали реже
			continue                                                   # большой разрыв (у ворот/донжона) — не тянем
		_cable(tops[a_id], tops[b_id])


func _cable(a: Vector3, b: Vector3) -> void:
	var n := 10
	var prev := a
	for k in range(1, n + 1):
		var t := float(k) / n
		var p := a.lerp(b, t) - Vector3(0, WIRE_SAG * 4.0 * t * (1.0 - t), 0)
		var seg := _box(Vector3(0.04, 0.04, prev.distance_to(p)), (prev + p) / 2.0, Color(0.12, 0.11, 0.1), _wires)
		seg.look_at_from_position((prev + p) / 2.0, p, Vector3.UP)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prev = p


func _pole(top: Vector3) -> void:
	_cyl(0.09, 0.12, top.y, Vector3(top.x, top.y / 2.0, top.z), Color(0.38, 0.27, 0.17), 6, _wires)
	_box(Vector3(1.0, 0.1, 0.1), top + Vector3(0, -0.15, 0), Color(0.38, 0.27, 0.17), _wires)
	for x in [-0.4, 0.4]:
		var ins := _cyl(0.06, 0.08, 0.16, top + Vector3(x, -0.03, 0), Color(0.35, 0.6, 0.85), 6, _wires)
		ins.material_override = _fire_glow(Color(0.3, 0.55, 0.8), 0.3)   # синее стекло изолятора


func _update_arcs(delta: float) -> void:
	for arc in _arcs:
		if not is_instance_valid(arc.ta) or not is_instance_valid(arc.tb):
			for s in arc.segs:
				if is_instance_valid(s):
					s.queue_free()
			arc.segs.clear()
			continue
		arc.timer -= delta
		if arc.timer > 0.0:
			continue
		arc.timer = randf_range(0.05, 0.09)
		arc.on = randf() > 0.12                                   # иногда разряд гаснет на миг
		var a: Vector3 = arc.ta.global_position
		var b: Vector3 = arc.tb.global_position
		var pts: Array = [a]
		for i in range(1, ARC_SEGS):
			var t := float(i) / ARC_SEGS
			var j := sin(PI * t) * 0.45
			pts.append(a.lerp(b, t) + Vector3(randf_range(-j, j), randf_range(-j, j) + sin(PI * t) * 0.25, randf_range(-j, j)))
		pts.append(b)
		for i in ARC_SEGS:
			var s: MeshInstance3D = arc.segs[i]
			s.visible = arc.on
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			s.global_position = (p0 + p1) / 2.0
			if p0.distance_to(p1) > 0.001:
				s.look_at(p1, Vector3.UP if absf((p1 - p0).normalized().y) < 0.95 else Vector3.RIGHT)
			s.scale = Vector3(1, 1, p0.distance_to(p1))
		arc.mat.emission_energy_multiplier = randf_range(2.0, 4.0) * (1.0 + night)


# ИЗМЕНЕНО 22.12, 08:25: КАМЕНОЛОМНЯ — уступчатый карьер (ступени серого камня), каменные блоки
# на земле и на телеге, деревянный подъёмный кран-«журавль» с блоком на верёвке (качается),
# навес с инструментами, кучи щебня.
func _make_quarry(root: Node3D, g: float) -> void:
	var rock := Color(0.55, 0.54, 0.52)
	for k in 3:                                                                                   # уступы карьера
		_stoneify(_box(Vector3(3.6 - k * 0.9, 0.55 * g, 2.0 - k * 0.4), Vector3(-0.6 + k * 0.3, 0.28 * g + k * 0.55 * g, -1.0 - k * 0.15), rock.darkened(k * 0.05), root))
	for p in [Vector3(1.4, 0.3, 0.6), Vector3(0.7, 0.3, 1.2), Vector3(1.5, 0.75, 0.9)]:          # блоки камня
		_stoneify(_box(Vector3(0.7, 0.55, 0.55), p, rock.lightened(0.05), root))
	for k in 6:                                                                                   # щебень
		_box(Vector3(0.2, 0.15, 0.2), Vector3(-1.8 + k * 0.25, 0.08, 1.5 + (k % 2) * 0.2), rock.darkened(0.1), root)
	# кран-журавль: столб и качающаяся стрела с блоком на верёвке
	_cyl(0.1, 0.13, 3.2 * g, Vector3(-1.9, 1.6 * g, 0.6), Color(0.42, 0.29, 0.18), 6, root)
	var arm := Node3D.new()
	arm.position = Vector3(-1.9, 3.1 * g, 0.6)
	root.add_child(arm)
	_box(Vector3(0.12, 0.12, 2.6), Vector3(0, 0, 0.6), Color(0.48, 0.33, 0.2), arm)
	_cyl(0.02, 0.02, 1.4, Vector3(0, -0.7, 1.8), Color(0.75, 0.66, 0.48), 4, arm)
	_box(Vector3(0.5, 0.4, 0.4), Vector3(0, -1.5, 1.8), rock, arm)
	_spinners.append([arm, Vector3(0, 1, 0), 0.2])
	# навес с кирками
	for x in [1.2, 2.2]:
		_box(Vector3(0.1, 1.6, 0.1), Vector3(x, 0.8, -1.9), Color(0.42, 0.29, 0.18), root)
	var roof := _box(Vector3(1.4, 0.08, 1.0), Vector3(1.7, 1.65, -1.75), Color(0.35, 0.22, 0.16), root)
	roof.rotation.x = 0.3
	var pick := _box(Vector3(0.05, 0.8, 0.05), Vector3(1.5, 0.5, -2.0), Color(0.42, 0.29, 0.18), root)
	pick.rotation.z = 0.25
	_box(Vector3(0.4, 0.06, 0.06), Vector3(1.6, 0.9, -2.0), Color(0.5, 0.5, 0.52), root)


# ИЗМЕНЕНО 22.12, 07:40 (Никита: «исследовательский центр — научные здания»):
# ГЛАВНЫЙ КОРПУС с колоннами и латунной табличкой; ОБСЕРВАТОРИЯ — башня с куполом и телескопом;
# КАТУШКА ТЕСЛА с эфирной сферой (светится); стеклянная ТЕПЛИЦА с растениями-«образцами»;
# антенна-флюгер на крыше.
func _make_lab(root: Node3D, g: float) -> void:
	var wall := Color(0.62, 0.6, 0.58)
	_box(Vector3(3.2, 2.0 * g, 2.4), Vector3(-0.6, 1.0 * g, -0.6), wall, root)                    # корпус
	_box(Vector3(3.5, 0.25, 2.7), Vector3(-0.6, 2.0 * g + 0.1, -0.6), Color(0.35, 0.32, 0.3), root)   # карниз
	var roof := _box(Vector3(3.4, 0.15, 1.6), Vector3(-0.6, 2.0 * g + 0.6, -0.15), Color(0.3, 0.35, 0.42), root)
	roof.rotation.x = 0.55
	for x in [-1.8, -1.0, -0.2, 0.6]:                                                              # колонны у входа
		_cyl(0.1, 0.12, 1.6 * g, Vector3(x, 0.8 * g, 0.75), Color(0.85, 0.83, 0.78), 8, root)
	_box(Vector3(0.9, 0.3, 0.05), Vector3(-0.6, 1.7 * g, 0.62), Color(0.82, 0.62, 0.26), root)     # табличка
	# обсерватория: башня + купол + телескоп
	_cyl(0.75, 0.8, 2.6 * g, Vector3(1.5, 1.3 * g, -1.2), wall.darkened(0.1), 12, root)
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.85
	sphere.height = 0.85
	sphere.is_hemisphere = true
	dome.mesh = sphere
	dome.material_override = _mat_for(Color(0.72, 0.4, 0.22))
	dome.position = Vector3(1.5, 2.6 * g, -1.2)
	root.add_child(dome)
	var scope := _cyl(0.12, 0.18, 1.4, Vector3(1.5, 2.6 * g + 0.6, -0.8), Color(0.82, 0.62, 0.26), 8, root)
	scope.rotation.x = 0.8                                                                          # телескоп смотрит в небо
	# катушка Тесла с эфирной сферой
	var coil := _cyl(0.14, 0.2, 1.8, Vector3(1.7, 0.9, 1.3), Color(0.72, 0.4, 0.22), 8, root)
	for y in [0.4, 0.8, 1.2, 1.6]:
		_cyl(0.24, 0.24, 0.05, Vector3(1.7, y, 1.3), Color(0.82, 0.62, 0.26), 10, root)
	var orb := _sphere(0.3, Vector3(1.7, 2.05, 1.3), Color(0.6, 0.9, 1.0), root)
	orb.material_override = _glow(Color(0.5, 0.95, 1.0))
	# теплица
	var gh := _box(Vector3(1.4, 0.9, 1.0), Vector3(-1.9, 0.45, 1.5), Color(0.6, 0.85, 0.9), root)
	gh.material_override = _glow(Color(0.55, 0.85, 0.9, 0.45))
	for k in 3:
		_sphere(0.16, Vector3(-2.3 + k * 0.4, 0.4, 1.5), Color(0.3, 0.6, 0.3), root)
	# антенна-флюгер
	_cyl(0.03, 0.03, 1.2, Vector3(-1.5, 2.0 * g + 1.2, -1.2), Color(0.2, 0.2, 0.22), 4, root)
	_sphere(0.08, Vector3(-1.5, 2.0 * g + 1.85, -1.2), Color(0.82, 0.62, 0.26), root)


# ===============================================================
# РАБОЧИЕ — маленькие человечки. Каждый: тело (комбинезон), голова, шляпа, ноша (ящик/бревно/мешок).
# Ходят между «точками работы» (перед площадками, на дороге, у ворот), там стоят 1–3 сек, идут дальше.
# ===============================================================
func _spawn_workers(count: int) -> void:
	var overalls := [Color(0.25, 0.32, 0.5), Color(0.45, 0.3, 0.2), Color(0.35, 0.4, 0.3), Color(0.5, 0.25, 0.22)]
	for k in count:
		var w := Node3D.new()
		add_child(w)
		var body := _cyl(0.22, 0.26, 0.7, Vector3(0, 0.55, 0), overalls[k % overalls.size()], 8, w)
		var head := _sphere(0.18, Vector3(0, 1.08, 0), Color(0.92, 0.75, 0.6), w)
		_cyl(0.22, 0.22, 0.05, Vector3(0, 1.22, 0), Color(0.3, 0.2, 0.12), 8, w)          # поля шляпы
		_cyl(0.14, 0.15, 0.2, Vector3(0, 1.33, 0), Color(0.3, 0.2, 0.12), 8, w)            # тулья (котелок)
		for side in [-0.1, 0.1]:
			_cyl(0.07, 0.07, 0.3, Vector3(side, 0.15, 0), Color(0.2, 0.18, 0.16), 6, w)  # ноги
		match k % 3:
			0: _box(Vector3(0.4, 0.3, 0.4), Vector3(0, 1.45, 0), Color(0.6, 0.42, 0.22), w)          # ящик на голове
			1:
				var log_node := _cyl(0.09, 0.09, 0.9, Vector3(0.25, 0.95, 0), Color(0.5, 0.33, 0.18), 6, w)   # бревно на плече
				log_node.rotation.x = PI / 2
			2: _sphere(0.22, Vector3(0, 0.75, -0.25), Color(0.75, 0.68, 0.5), w)                     # мешок за спиной
		w.position = _random_waypoint()
		w.scale = Vector3.ONE * 1.4
		_workers.append({"node": w, "target": _random_waypoint(), "wait": randf() * 2.0, "speed": randf_range(1.6, 2.4), "body": body, "head": head})


func _random_waypoint() -> Vector3:
	if _life and randf() < 0.5:
		return _life.random_path_point()          # ИЗМЕНЕНО (22:26): рабочие ходят и по дорожкам
	if randf() < 0.6:
		var plot: Vector3 = PLOTS.values().pick_random()
		return plot + Vector3(randf_range(-2.0, 2.0), 0, PLOT_SIZE / 2 + 0.8)   # перед площадкой
	return Vector3(randf_range(-1.5, 1.5), 0, randf_range(-20, 9))              # по дороге


func _process(delta: float) -> void:
	_time += delta
	_update_day_night()     # ИЗМЕНЕНО 06:40
	_smooth_camera(delta)   # ИЗМЕНЕНО (22:58)
	_wave_flags()   # ИЗМЕНЕНО (23:53)
	_sweep_turrets()   # ИЗМЕНЕНО (23:54)
	_update_clocks()   # ИЗМЕНЕНО 07:25
	_update_fires()    # ИЗМЕНЕНО 08:00
	_update_arcs(delta)   # ИЗМЕНЕНО 08:40: молнии электростанции
	for s in _spinners:
		if is_instance_valid(s[0]):
			s[0].rotate(s[1], s[2] * delta * steam_factor)   # ИЗМЕНЕНО (23:35): мало пара — медленнее
	for s in _smokers:
		s[3] -= delta
		if s[3] <= 0.0 and is_instance_valid(s[0]):
			s[3] = s[2]
			# ИЗМЕНЕНО 23.12, 04:30: у труб-цилиндров дым идёт с верхнего края (высота меша / 2),
			# у пустышек SmokePoint из моделей (генераторы) — прямо из точки
			var top: float = s[0].mesh.height / 2.0 if s[0] is MeshInstance3D else 0.0
			Effects.puff(self, s[0].global_position + Vector3(0, top, 0), Vector3.UP, s[1], 2, 0.35, 2.0)
	for b in _belt_boxes:
		if is_instance_valid(b):
			b.position.x += delta * 0.8
			if b.position.x > 2.2:
				b.position.x = -2.2                       # доехал до конца ленты — снова в начало
	for w in _workers:
		var node: Node3D = w.node
		if w.wait > 0.0:
			w.wait -= delta
			continue
		var to: Vector3 = w.target - node.position
		to.y = 0.0
		if to.length() < 0.2:
			w.wait = randf_range(1.0, 3.0)
			w.target = _random_waypoint()
			continue
		node.position += to.normalized() * w.speed * delta
		node.rotation.y = atan2(to.x, to.z)
		node.position.y = absf(sin(_time * 10.0 + w.speed * 7.0)) * 0.08    # шаги: подпрыгивает


# ===============================================================
# НАЖАТИЕ НА ПЛОЩАДКУ: луч из камеры → точка на земле → какая площадка под ней
# ===============================================================
# ИЗМЕНЕНО (решение Никиты 00:43): КАМЕРА ПАЛЬЦАМИ.
#   Один палец тащит → камера сдвигается (в пределах замка). Два пальца сводим/разводим → отдаление/
#   приближение. Колесо мыши — тоже зум (для ПК). Короткое нажатие без сдвига → выбор здания.
# Как отличить «нажал» от «потащил»: считаем, сколько пикселей проехал палец (_drag_dist);
# если при отпускании меньше TAP_SLOP — это нажатие.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(_goal_zoom * 0.9)     # ИЗМЕНЕНО (22:58): от цели, а не от текущей
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(_goal_zoom * 1.1)
		return
	if event is InputEventMagnifyGesture:           # щипок на тачпаде ноутбука
		_set_zoom(_goal_zoom / event.factor)
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_drag_dist = 0.0
				_fling = Vector3.ZERO                # ИЗМЕНЕНО (22:58): палец коснулся — карта сразу «ловится»
				_last_drag_us = Time.get_ticks_usec()
			elif _touches.size() == 2:
				_pinch_start = _pinch_distance()
				_zoom_start = _goal_zoom
				_drag_dist = 999.0                   # два пальца — это уже не «нажатие»
		else:
			var was_single := _touches.size() == 1
			_touches.erase(event.index)
			if was_single and _drag_dist < TAP_SLOP:
				_tap(event.position)
			elif was_single:
				_fling = _pan_velocity            # ИЗМЕНЕНО (22:58): отпустил — карта едет по инерции
			_pan_velocity = Vector3.ZERO
		return
	if event is InputEventScreenDrag:
		if not _touches.has(event.index):
			return
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_fling = Vector3.ZERO                   # палец на экране — инерцию гасим
			_drag_dist += event.relative.length()
			if _drag_dist >= TAP_SLOP:
				_pan(event.relative)
		elif _touches.size() == 2 and _pinch_start > 0.0:
			# Пальцы разошлись вдвое → расстояние камеры вдвое меньше (приближение)
			_set_zoom(_zoom_start * _pinch_start / maxf(_pinch_distance(), 1.0), true)


func _pinch_distance() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1])


# Сдвиг: палец вправо → мир «едет» за пальцем, т.е. точка взгляда — влево. Чем дальше камера, тем
# больше метров на пиксель (× _cam_zoom).
func _pan(relative: Vector2) -> void:
	var meters_per_px := 0.06 * _goal_zoom
	var move := Vector3(-relative.x, 0, -relative.y) * meters_per_px
	_goal_target = _clamp_target(_goal_target + move)
	# ИЗМЕНЕНО (22:58): скорость пальца (м/с) = сдвиг / время между событиями касания. Время берём
	# по реальным часам (тики), а не по кадрам: экран может присылать 2 события за кадр.
	# Сглаживаем (lerp 0.35) — один резкий рывок не решает; ограничиваем FLING_MAX.
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_drag_us) / 1000000.0, 0.008, 0.1)
	_last_drag_us = now
	_pan_velocity = _pan_velocity.lerp(move / dt, 0.35).limit_length(FLING_MAX)


func _clamp_target(t: Vector3) -> Vector3:
	return Vector3(clampf(t.x, -PAN_LIMIT_X, PAN_LIMIT_X), t.y, clampf(t.z, PAN_MIN_Z, PAN_MAX_Z))


# stretch = true — щипок: разрешаем чуть перетянуть за предел (резинка, вернётся при отпускании)
func _set_zoom(z: float, stretch: bool = false) -> void:
	var lo := ZOOM_MIN * (ZOOM_STRETCH if stretch else 1.0)
	_goal_zoom = clampf(z, lo, ZOOM_MAX)
	_fling = Vector3.ZERO


# ИЗМЕНЕНО (22:58): КАЖДЫЙ КАДР — камера подъезжает к цели.
# Формула 1 − exp(−k·dt) — «доля пути за кадр», одинаковая при 30 и при 120 FPS (обычный lerp
# с постоянной долей на медленном телефоне ехал бы медленнее). Инерция: цель сдвигается на
# скорость × время, скорость тает по экспоненте. Резинка: пальцы убраны — цель возвращается в пределы.
func _smooth_camera(delta: float) -> void:
	if not _cam_live:
		return
	if _fling.length() > 0.05:
		var wanted := _goal_target + _fling * delta
		_goal_target = _clamp_target(wanted)
		if not wanted.is_equal_approx(_goal_target):
			_fling = Vector3.ZERO              # упёрлись в край — инерция гаснет сразу
		_fling *= exp(-FLING_DECAY * delta)
	if _touches.size() < 2:
		_goal_zoom = clampf(_goal_zoom, ZOOM_MIN, ZOOM_MAX)          # резинка: вернуть в пределы
	var k := 1.0 - exp(-CAM_SMOOTH * delta)
	if _cam_target.distance_to(_goal_target) < 0.002 and absf(_cam_zoom - _goal_zoom) < 0.0005:
		return                                                          # уже на месте — ничего не делаем
	_cam_target = _cam_target.lerp(_goal_target, k)
	_cam_zoom = lerpf(_cam_zoom, _goal_zoom, k)
	_apply_camera()


# Камера = точка взгляда + обычное смещение (сверху-сзади), умноженное на зум
func _apply_camera() -> void:
	var offset := (CAMERA_POS - CAMERA_LOOK) * _cam_zoom
	camera.look_at_from_position(_cam_target + offset, _cam_target, Vector3.UP)


# Короткое нажатие: донжон или площадка под пальцем
func _tap(screen_pos: Vector2) -> void:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if dir.y >= 0.0:
		return
	var keep_screen := camera.unproject_position(KEEP_POS + Vector3(0, 5, 2))
	if screen_pos.distance_to(keep_screen) < 130.0 / _cam_zoom:
		plot_selected.emit(KEEP_ID)
		return
	var p := origin + dir * (-origin.y / dir.y)
	if absf(p.x - KEEP_POS.x) < 5.5 and absf(p.z - KEEP_POS.z) < 5.5:   # ИЗМЕНЕНО 26.12.2026, 13:20: площадка Штаба
		plot_selected.emit(KEEP_ID)
		return
	for id in PLOTS:
		var c: Vector3 = PLOTS[id]
		if absf(p.x - c.x) < PLOT_SIZE / 2 + 0.5 and absf(p.z - c.z) < PLOT_SIZE / 2 + 0.5:
			plot_selected.emit(id)
			return
	# ИЗМЕНЕНО 25.12, 23:30: нажал на вертолётную площадку — это тоже Радиовышка (если вышка построена, иначе там пусто)
	if Profile.building_level("radio") > 0 and absf(p.x - PAD_POS.x) < PLOT_SIZE / 2 + 0.5 and absf(p.z - PAD_POS.z) < PLOT_SIZE / 2 + 0.5:
		plot_selected.emit("radio")


# ===============================================================
# ОТКРЫТИЕ ЗАМКА: камера стоит перед воротами, ворота распахиваются, камера въезжает и поднимается
# ===============================================================
func play_reveal() -> void:
	_cam_live = false                  # ИЗМЕНЕНО (22:58): пока заставка — плавная камера молчит
	camera.look_at_from_position(Vector3(0, 4, 32), Vector3(0, 3, 18), Vector3.UP)
	var tween := create_tween()
	tween.tween_interval(0.8)
	tween.tween_callback(func(): set_gate_open(true, 1.6))   # ИЗМЕНЕНО 24.12, 00:40: створки сдвижные
	tween.tween_interval(1.6)
	tween.tween_callback(func(): Effects.play_sound("build"))
	tween.tween_method(_camera_fly, 0.0, 1.0, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func(): _cam_live = true)   # ИЗМЕНЕНО (22:58): заставка кончилась — камера твоя


# t = 0 — у ворот, t = 1 — обычный вид сверху
func _camera_fly(t: float) -> void:
	_cam_target = CAMERA_LOOK
	_cam_zoom = 1.0
	_goal_target = CAMERA_LOOK      # ИЗМЕНЕНО (22:58): цель = обычный вид; в конце заставки — камера свободна
	_goal_zoom = 1.0
	_cam_live = t >= 1.0
	var from_pos := Vector3(0, 4, 32).lerp(CAMERA_POS, t)
	var look := Vector3(0, 3, 18).lerp(CAMERA_LOOK, t)
	camera.look_at_from_position(from_pos, look, Vector3.UP)


# ===============================================================
# ПОМОЩНИКИ-ФИГУРЫ
# ===============================================================
func _mat(color: Color, roughness: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


# ===============================================================
# ИЗМЕНЕНО 22.12, 08:00 (Никита: «здания, которые работают ночью — свет как огонь: то тише, то ярче»).
# Материал «живого огня»: светится через emission. Каждый кадр (_update_fires) яркость =
#   база × (0.55 + 0.45 × шум) × (1 + 1.3 × ночь)
# Шум — сумма трёх синусов разной частоты с случайной фазой: огонь «дышит» неровно,
# иногда вспыхивает, иногда притухает, и у каждой печи по-своему. Ночью — ярче (вокруг темно).
# ===============================================================
var _fires: Array = []          # [материал, базовая яркость, фаза]
func _fire_glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.6)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	_fires.append([m, energy, randf() * 100.0])
	return m


func _update_fires() -> void:
	for f in _fires:
		var p: float = _time + f[2]
		var n := (sin(p * 2.3) * 0.5 + sin(p * 5.7 + 1.3) * 0.3 + sin(p * 11.1 + 4.0) * 0.2)   # −1…1
		f[0].emission_energy_multiplier = f[1] * (0.55 + 0.45 * n) * (1.0 + 1.3 * night)


func _glow(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


# ===============================================================
# ИЗМЕНЕНО 22.12, 06:35: ПУСТЫРЬ — участок, где ещё ничего не построено.
# Неровная утоптанная земля (закрывает каменную плиту и латунную рамку участка), клочки травы и
# бурьяна, пара валунов, штабель досок и куча камней «на будущую стройку».
# Раскладка — от seed (хеш имени участка): у каждого участка своя, и не меняется между запусками.
# Всё неподвижное → потом склеится mesh_merge в пару отрисовок.
# ===============================================================
# ИЗМЕНЕНО 24.12, 01:40 (Никита: «места под здания — как мусор навален, цвет стрёмный»):
#   Было: бурая земля, бугры, бурьян, доски, камни. Стало: аккуратная бетонная площадка под стройку —
#   серая плита, по углам жёлто-чёрная разметка «уголками», у края — пара мешков с песком.
#   seed_value оставлен в заголовке, чтобы не менять вызов.
func _make_wild_plot(root: Node3D, seed_value: int, sign_id: String = "") -> void:
	var half := PLOT_SIZE / 2.0
	var slab := _box(Vector3(PLOT_SIZE, 0.12, PLOT_SIZE), Vector3(0, 0.06, 0), Color(0.5, 0.5, 0.48), root)
	slab.material_override = Maps._tex("tex_op_concrete", 3.0, Color(0.62, 0.62, 0.6))   # бетонная текстура аванпоста
	# ИЗМЕНЕНО 26.12.2026, 13:20 (Никита: «чтобы люди понимали, что где строится»): ЗНАК на плите, как краска по трафарету:
	#   казарма — солдат, склад — ящик и аптечка, лаборатория — колба, штаб — фуражка… Файл — assets/ui/plots/<id>.png.
	if sign_id != "" and ResourceLoader.exists("res://assets/ui/plots/%s.png" % sign_id):
		var mark := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(3.6, 3.6)
		mark.mesh = pm
		var mm := StandardMaterial3D.new()
		mm.albedo_texture = load("res://assets/ui/plots/%s.png" % sign_id)
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.emission_enabled = true                    # чуть светится — знак читается и ночью
		mm.emission = Color(0.9, 0.88, 0.8)
		mm.emission_texture = mm.albedo_texture
		mm.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mm.emission_energy_multiplier = 0.35
		mark.material_override = mm
		mark.position.y = 0.14
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mark)
	var yellow := Color(0.85, 0.68, 0.12)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			# уголок разметки: две полоски буквой «Г»
			_box(Vector3(1.0, 0.03, 0.14), Vector3(sx * (half - 0.6), 0.135, sz * (half - 0.15)), yellow, root)
			_box(Vector3(0.14, 0.03, 1.0), Vector3(sx * (half - 0.15), 0.135, sz * (half - 0.6)), yellow, root)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for k in 2:
		var bag := _box(Vector3(0.7, 0.28, 0.4), Vector3(-half + 0.6 + k * 0.75, 0.26, half - 0.5), Color(0.55, 0.5, 0.38), root)
		bag.rotation.y = rng.randf_range(-0.2, 0.2)


# ИЗМЕНЕНО 24.12, 01:40: куда «смотрит» здание — во двор, ПЕРПЕНДИКУЛЯРНО своей стене
#   (левый ряд → +X, правый → −X, у задней стены → +Z), а не наискосок на центр.
func plot_facing(id: String) -> Vector3:
	var c: Vector3 = PLOTS[id]
	if c.z < -24.8:
		return Vector3(0, 0, 1)
	return Vector3(-signf(c.x), 0, 0)


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.material_override = _mat(color)
	node.position = pos
	(parent if parent else self).add_child(node)
	return node


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, segments: int = 10, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top
	cyl.bottom_radius = bottom
	cyl.height = height
	cyl.radial_segments = segments
	node.mesh = cyl
	node.material_override = _mat(color, 0.6)
	node.position = pos
	(parent if parent else self).add_child(node)
	return node


func _cone(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := _cyl(0.0, radius, height, pos, color, 10)
	if color == ROOF:
		node.material_override = TexLib.mat("copper", Color(0.85, 1.05, 1.0))   # ИЗМЕНЕНО (22:16): медь с патиной (ChatGPT)
	return node


func _sphere(radius: float, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 8
	s.rings = 4
	node.mesh = s
	node.material_override = _mat(color)
	node.position = pos
	(parent if parent else self).add_child(node)
	return node


# Шестерня: диск + зубцы по кругу (повёрнута «лицом» к камере — ось Z)
# ИЗМЕНЕНО (решение Никиты 23:53): ПРОРИСОВАННАЯ стимпанк-шестерня — чтобы было видно, что это
# настоящая деталь механизма, которая крутится на оси:
#   обод с зубцами (трапеции) → внутренний тёмный ПАЗ (углубление между ободом и спицами) →
#   6 спиц → ступица с латунным кольцом → тёмная ДЫРКА под ось с квадратным валом и 6 болтами вокруг.
# Всё лежит в плоскости XY (лицом к +Z) — так её видно на фасаде.
func _gear(radius: float, pos: Vector3, color: Color, parent: Node3D = null) -> Node3D:
	var gear := Node3D.new()
	gear.position = pos
	(parent if parent else self).add_child(gear)
	var dark := color.darkened(0.55)
	var light := color.lightened(0.2)
	var depth := 0.25
	# Обод (кольцо): тёмный «паз» — сплошной диск сзади, светлое кольцо спереди
	var back := _cyl(radius * 0.98, radius * 0.98, depth * 0.6, Vector3(0, 0, -depth * 0.2), dark, 24, gear)
	back.rotation.x = PI / 2
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.72
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 6
	rim.mesh = torus
	rim.material_override = _mat_for(color)
	rim.rotation.x = PI / 2
	rim.scale = Vector3(1, depth * 3.0, 1)   # тор плоский → растягиваем по толщине
	gear.add_child(rim)
	# Тонкая светлая кромка по внутреннему краю обода — «внутренняя обводка»
	var lip := MeshInstance3D.new()
	var lip_torus := TorusMesh.new()
	lip_torus.inner_radius = radius * 0.68
	lip_torus.outer_radius = radius * 0.74
	lip_torus.rings = 32
	lip_torus.ring_segments = 6
	lip.mesh = lip_torus
	lip.material_override = _mat_for(light)
	lip.rotation.x = PI / 2
	lip.position.z = depth * 0.15
	gear.add_child(lip)
	# Зубцы: трапеции (шире у основания), 14 штук
	for k in 14:
		var a := TAU * k / 14.0
		var tooth := MeshInstance3D.new()
		var trap := CylinderMesh.new()
		trap.top_radius = radius * 0.1
		trap.bottom_radius = radius * 0.16
		trap.height = radius * 0.22
		trap.radial_segments = 4
		tooth.mesh = trap
		tooth.material_override = _mat_for(color)
		tooth.position = Vector3(cos(a), sin(a), 0) * radius * 1.07
		tooth.rotation.z = a - PI / 2
		tooth.scale = Vector3(1, 1, depth * 4.0)
		gear.add_child(tooth)
	# Спицы
	for k in 6:
		var spoke := _box(Vector3(radius * 0.14, radius * 1.5, depth * 0.8), Vector3.ZERO, color, gear)
		spoke.rotation.z = TAU * k / 12.0
	# Ступица: латунное кольцо + тёмная дырка оси + квадратный вал + болты
	var hub := _cyl(radius * 0.26, radius * 0.26, depth * 1.2, Vector3(0, 0, depth * 0.1), light, 16, gear)
	hub.rotation.x = PI / 2
	var hole := _cyl(radius * 0.12, radius * 0.12, depth * 1.4, Vector3(0, 0, depth * 0.15), Color(0.05, 0.04, 0.04), 12, gear)
	hole.rotation.x = PI / 2
	var shaft := _box(Vector3(radius * 0.11, radius * 0.11, depth * 1.6), Vector3(0, 0, depth * 0.1), Color(0.3, 0.3, 0.32), gear)
	shaft.rotation.z = PI / 4
	for k in 6:
		var a := TAU * k / 6.0
		var bolt := _cyl(radius * 0.035, radius * 0.035, depth * 1.5, Vector3(cos(a), sin(a), 0) * radius * 0.19 + Vector3(0, 0, depth * 0.15), Color(0.25, 0.24, 0.23), 6, gear)
		bolt.rotation.x = PI / 2
	return gear


func _mat_for(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.5
	m.roughness = 0.5
	return m


# ===============================================================
# ИЗМЕНЕНО (решение Никиты 23:53): ЗНАМЁНА НА СТЕНАХ И ФЛАГИ НА КРЫШАХ БАШЕН
# ===============================================================
# Знамёна: вертикальные полотнища на внутренней стороне стен (свисают с зубцов): цвет + латунная
# шестерня-герб + «ласточкин хвост» внизу. Флаги: на шпиле каждой угловой башни и на донжоне,
# полотнище колышется (качаем в _process).
var _flags: Array = []
var _banners: Array = []     # ИЗМЕНЕНО (22:53): [шарнир полотна, фаза] — знамёна качаются от ветра

const BANNER_COLORS := [Color(0.55, 0.1, 0.1), Color(0.12, 0.22, 0.45), Color(0.15, 0.35, 0.18)]


func _build_banners_and_flags() -> void:
	# Знамёна вдоль боковых стен (смотрят во двор) и на задней стене
	# ИЗМЕНЕНО (20:51): знамёна на внутренней стороне круглой стены — между башнями, лицом к центру
	var spots := []
	for deg in [22.5, 67.5, 112.5, 157.5, 202.5, 337.5]:
		var p := _on_wall(deg_to_rad(deg), -0.85) + Vector3(0, 2.2, 0)
		var to_c := CENTER - p
		spots.append([p, atan2(to_c.x, to_c.z)])
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): гербовых знамён на стенах нет (это замок), флаги на вышках оставлены
	#for k in spots.size():
	#	_banner(spots[k][0], spots[k][1], BANNER_COLORS[k % BANNER_COLORS.size()])
	# Флаги на шпилях: 4 угловые башни + донжон (на донжоне — два)
	for k in _towers_top.size():                        # ИЗМЕНЕНО (20:51): флаги на всех башнях круга
		_flag(_towers_top[k], BANNER_COLORS[k % BANNER_COLORS.size()])
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): у штаба свой флаг в модели — флаги донжона не нужны


func _banner(pos: Vector3, yaw: float, color: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	_box(Vector3(1.5, 0.1, 0.1), Vector3(0, 1.0, 0.05), Color(0.35, 0.24, 0.14), root)    # перекладина
	# ИЗМЕНЕНО (22:53): полотнище висит на ШАРНИРЕ у перекладины — так оно может качаться от ветра
	var cloth := Node3D.new()
	cloth.position = Vector3(0, 1.0, 0)
	root.add_child(cloth)
	_banners.append([cloth, randf() * TAU])
	_box(Vector3(1.2, 2.0, 0.05), Vector3(0, -1.0, 0.1), color, cloth)                         # полотнище
	_box(Vector3(1.2, 0.12, 0.06), Vector3(0, -0.15, 0.11), Color(0.85, 0.65, 0.28), cloth)    # латунная кайма
	for side in [-0.3, 0.3]:   # «ласточкин хвост»: два клина внизу
		var tail := _box(Vector3(0.6, 0.5, 0.05), Vector3(side, -2.1, 0.1), color, cloth)
		tail.rotation.z = -side * 0.9
	var emblem := _gear(0.28, Vector3(0, -0.85, 0.16), Color(0.85, 0.65, 0.28), cloth)    # герб — шестерня
	emblem.scale = Vector3(1, 1, 0.4)


func _flag(top: Vector3, color: Color) -> void:
	_cyl(0.05, 0.05, 1.6, top + Vector3(0, -0.2, 0), Color(0.3, 0.3, 0.32), 6)            # флагшток
	_sphere(0.09, top + Vector3(0, 0.62, 0), Color(0.85, 0.65, 0.28))                       # латунный шарик
	# ИЗМЕНЕНО (решение Никиты 22:53): флаг — не доска, а «ткань» из 5 полосок-сегментов, каждая на
	# своём шарнире и прикреплена к концу предыдущей (цепочка). Каждый шарнир поворачивается чуть
	# позже предыдущего (фаза −0.9 на сегмент) — по флагу бежит ВОЛНА, как на ветру.
	var pivot := Node3D.new()
	pivot.position = top + Vector3(0, 0.3, 0)
	add_child(pivot)
	var parent: Node3D = pivot
	var joints: Array = []
	for k in 5:
		var joint := Node3D.new()                                      # шарнир: у флагштока или на конце прошлой полоски
		joint.position = Vector3.ZERO if k == 0 else Vector3(0.22, 0, 0)
		parent.add_child(joint)
		_box(Vector3(0.22, 0.55 - k * 0.03, 0.04), Vector3(0.11, 0, 0), color.darkened(k * 0.04), joint)
		joints.append(joint)
		parent = joint
	_flags.append([pivot, randf() * TAU, joints])


# Флаги колышутся: поворот вокруг флагштока по синусу (у каждого своя фаза)
func _wave_flags() -> void:
	# ИЗМЕНЕНО (22:53): весь флаг смотрит по ветру (ветер с запада, порывы), по ткани бежит волна
	var gust := 0.6 + 0.4 * sin(_time * 0.37) * sin(_time * 0.23)          # сила ветра медленно «дышит»
	for f in _flags:
		f[0].rotation.y = 0.3 + sin(_time * 0.8 + f[1]) * 0.15
		var joints: Array = f[2]
		for k in joints.size():
			joints[k].rotation.y = sin(_time * 6.0 + f[1] - k * 0.9) * 0.28 * gust * (0.5 + k * 0.2)
	for b in _banners:                                                       # знамёна на стенах
		b[0].rotation.x = 0.06 + sin(_time * 1.3 + b[1]) * 0.07 * gust      # ветер отдувает низ
		b[0].rotation.z = sin(_time * 0.9 + b[1]) * 0.04


# ===============================================================
# ИЗМЕНЕНО (решение Никиты 23:54): ПЕРЕДНЯЯ СТЕНА ДУГОЙ + БАШНИ НА НЕЙ, КОТОРЫЕ МЕДЛЕННО ПОВОРАЧИВАЮТСЯ
# ===============================================================
# X боковой стены для Z (парабола: у углов z=−28 и z=12 — обычные 14 м, в середине z=−8 — 14+2.6)
# ИЗМЕНЕНО (20:51): стена теперь круг — X стены для данного Z: из уравнения круга x² + (z−cz)² = R²
func side_wall_x(z: float) -> float:
	# ИЗМЕНЕНО (22:24): стена неровная — ищем угол правой половины (−90°…90°), где Z стены = z
	var ang := _find_angle(-PI / 2, PI / 2, func(a): return _on_wall(a).z, z)
	return _on_wall(ang).x


# ИЗМЕНЕНО (22:24): РАДИУС СТЕНЫ ДЛЯ УГЛА (см. WALL_P1/P2 вверху)
# ИЗМЕНЕНО 22.12, 07:20 (решение Никиты): СТЕНА — ЛОМАНАЯ, а не гладкий круг.
# Прямые участки стены, между ними повороты 5°…15° (случайно, по зерну игрока — у каждого своя форма,
# не меняется). Замок шире в стороны (WIDEN): ×1.18 по X — получается вытянутый, «широкий» замок.
# Как строится (_make_wall_shape): идём по кругу от правой надвратной башни (99°) до левой (81°+360°)
# шагами 5…15° — это углы вершин; радиус каждой вершины «гуляет» (случайное блуждание ±1.2 м),
# у ворот обе вершины на ровном радиусе — между ними прямой участок с воротами.
# Поворот стены в вершине ≈ шаг по углу (для почти-круга), поэтому изломы и выходят 5…15°.
# wall_r(угол) — где луч из центра под этим углом пересекает ломаную (весь остальной код замка
# — башни, дорожки, стража — работает через wall_r/_on_wall и подстраивается сам).
const WIDEN := 1.18
var _poly: Array = []          # вершины стены (Vector2, от центра замка)

func _make_wall_shape(seed_value: int) -> void:
	# ИЗМЕНЕНО 23.12, 23:00 (Никита: «аванпост круглый — сделай квадратным»): стена — ПРЯМОУГОЛЬНИК.
	# Вершины многоугольника (x вбок, y = смещение по Z от центра; +y — вперёд, к воротам):
	#   правая надвратная точка (угол 99° на передней стене) → передний левый угол → задний левый →
	#   задний правый → передний правый → левая надвратная точка (81°). Между 81° и 99° — проём ворот.
	# Размеры: перед в SQ_FRONT м от центра (ворота там же, где были), бока — SQ_SIDE, зад — SQ_BACK
	#   (сзади штаб, ему нужно место). Здания и площадь внутри не двигаются.
	# wall_r(угол) по-прежнему ищет пересечение луча с многоугольником — поэтому двор, откос холма,
	#   дорожки и детали стены сами подстраиваются под новую форму, код остальных частей не меняется.
	_poly.clear()
	var gate_x := SQ_FRONT / tan(deg_to_rad(81.0))          # где лучи 81°/99° пересекают переднюю стену
	_poly.append(Vector2(-gate_x, SQ_FRONT))                  # 99° (правая от камеры надвратная башня)
	_poly.append(Vector2(-SQ_SIDE, SQ_FRONT))                 # передний левый угол
	_poly.append(Vector2(-SQ_SIDE, -SQ_BACK))                 # задний левый
	_poly.append(Vector2(SQ_SIDE, -SQ_BACK))                  # задний правый
	_poly.append(Vector2(SQ_SIDE, SQ_FRONT))                  # передний правый
	_poly.append(Vector2(gate_x, SQ_FRONT))                   # 81°


const SQ_FRONT := 22.0   # ИЗМЕНЕНО 23.12, 23:00: прямоугольная стена — до передней стены, м
const SQ_SIDE := 22.0    # до боковых
const SQ_BACK := 24.0    # до задней (за штабом)


# ИЗМЕНЕНО 23.12, 23:00: углы прямоугольника в градусах (как их видит _on_wall) — для вышек и стыков стены
func corner_degs() -> Array:
	var out: Array = []
	for k in range(1, 5):
		var v: Vector2 = _poly[k]
		out.append(wrapf(rad_to_deg(atan2(v.y, v.x)), 99.0, 459.0))
	return out


# ИЗМЕНЕНО 23.12, 23:00: старая «неровная круглая» форма — оставлена для истории (не вызывается)
func _make_wall_shape_round(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 77
	var angs: Array = [99.0]
	var a := 99.0
	while true:
		a += rng.randf_range(5.0, 15.0)
		if a >= 441.0 - 5.0:                     # 441° = 81° следующего круга (левая надвратная башня)
			break
		angs.append(a)
	angs.append(441.0)
	var r := RADIUS
	_poly.clear()
	for k in angs.size():
		var deg: float = angs[k]
		if k == 0 or k == angs.size() - 1:
			r = RADIUS                           # у ворот — ровно
		else:
			r = clampf(r + rng.randf_range(-1.2, 1.2), RADIUS - 2.0, RADIUS + 3.0)
			var back := absf(wrapf(deg - 270.0, -180.0, 180.0))
			if back < 45.0:
				r = maxf(r, RADIUS + 1.0)        # сзади место для донжона
		var rad := deg_to_rad(deg)
		_poly.append(Vector2(cos(rad) * r * WIDEN, sin(rad) * r))


func wall_r(ang: float) -> float:
	if _poly.is_empty():
		return RADIUS
	var d := Vector2(cos(ang), sin(ang))
	var best := RADIUS
	var n := _poly.size()
	for i in n:
		var a: Vector2 = _poly[i]
		var b: Vector2 = _poly[(i + 1) % n]
		var e := b - a
		var den := d.cross(e)
		if absf(den) < 1e-6:
			continue
		var t := a.cross(e) / den               # расстояние вдоль луча до прямой отрезка
		var u := a.cross(d) / den               # где на отрезке (0…1)
		if t > 0.0 and u >= -0.0001 and u <= 1.0001:
			return t
	return best


# Точка на стене под углом ang; off — сдвиг наружу (+) или внутрь (−) от середины стены
func _on_wall(ang: float, off: float = 0.0) -> Vector3:
	return CENTER + Vector3(cos(ang), 0, sin(ang)) * (wall_r(ang) + off)


# Двоичный поиск угла на отрезке [a, b], где f(угол) = target (f должна быть монотонной на отрезке).
# Каждый шаг делит отрезок пополам — 30 шагов дают точность ~1e-9 радиана.
func _find_angle(a: float, b: float, f: Callable, target: float) -> float:
	var increasing: bool = f.call(b) > f.call(a)
	for i in 30:
		var m := (a + b) / 2.0
		if (f.call(m) < target) == increasing:
			a = m
		else:
			b = m
	return (a + b) / 2.0


# Точка на круге радиуса r вокруг CENTER под углом ang (радианы)
func _on_circle(ang: float, r: float) -> Vector3:
	return CENTER + Vector3(cos(ang), 0, sin(ang)) * r


# Z задней стены для X (выгнута назад)
func back_wall_z(x: float) -> float:
	var ang := _find_angle(PI, TAU, func(a): return _on_wall(a).x, x)   # задняя половина: 180°…360°
	return _on_wall(ang).z


# Стена по точкам кривой: между соседними точками — блок, повёрнутый по направлению отрезка, с зубцом сверху
# ИЗМЕНЕНО (решение Никиты 00:43): НА СТЕНЕ — ПРОХОД ДЛЯ СТРАЖИ. Вместо зубцов посередине:
#   снаружи — зубцы (бруствер), внутри — низкий парапет и латунный поручень, между ними —
#   деревянный настил, по которому ходят стражники. Стена — с каменной текстурой.
func _wall_curve(points: Array, stone: Color) -> void:
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var length := a.distance_to(b) + 0.1         # +0.1 — блоки чуть заходят друг на друга, без щелей
		var yaw := atan2(-(b.z - a.z), b.x - a.x)     # угол отрезка
		var center := (a + b) / 2.0
		var block := _box(Vector3(length, WALL_H, 1.6), center + Vector3(0, WALL_H / 2.0, 0), stone)
		block.rotation.y = yaw
		_stoneify(block)
		# «Наружу» — от центра двора к стене (горизонтально)
		var out := Vector3(center.x - COURT_CENTER.x, 0, center.z - COURT_CENTER.z).normalized()
		# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): вместо дощатого настила, зубцов и латунного поручня — как на стене в бою:
		# стальной настил, стальная балка снаружи, столбик с колючей проволокой по внешнему краю,
		# стальной поручень внутри.
		var walk := _box(Vector3(length, 0.08, 1.1), center + Vector3(0, WALL_H + 0.04, 0), Color(0.45, 0.32, 0.2))
		walk.material_override = ModelTex._material("Steel")                           # стальной настил
		walk.rotation.y = yaw
		var beam := _box(Vector3(0.3, WALL_H, 0.25), a + out * 0.85 + Vector3(0, WALL_H / 2.0, 0), Color(0.26, 0.29, 0.31))
		beam.rotation.y = yaw                                                          # балка-колонна на стыке
		var post := _box(Vector3(0.08, 0.9, 0.08), a + out * 0.7 + Vector3(0, WALL_H + 0.45, 0), Color(0.26, 0.29, 0.31))
		post.rotation.y = yaw
		for t in [0.25, 0.75]:                                                         # колючка: кольца поперёк стены
			var coil := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.2
			torus.outer_radius = 0.24
			torus.rings = 10
			torus.ring_segments = 3
			coil.mesh = torus
			coil.material_override = _mat(Color(0.42, 0.45, 0.47), 0.5)
			coil.position = a.lerp(b, t) + out * 0.7 + Vector3(0, WALL_H + 0.75, 0)
			coil.rotation = Vector3(PI / 2, yaw, 0)
			add_child(coil)
		var parapet := _box(Vector3(length, 0.35, 0.22), center - out * 0.69 + Vector3(0, WALL_H + 0.17, 0), stone.darkened(0.15))
		parapet.rotation.y = yaw                                                       # низкий парапет внутри
		_stoneify(parapet)
		var rail := _box(Vector3(length, 0.07, 0.07), center - out * 0.69 + Vector3(0, WALL_H + 0.62, 0), Color(0.26, 0.29, 0.31))
		rail.rotation.y = yaw                                                          # стальной поручень


# Каменная кладка на любом узле: текстура stone_wall.png, «треугольная» (triplanar) — накладывается
# по мировым координатам сверху/сбоку/спереди, поэтому на повёрнутых блоках и цилиндрах камни
# одинакового размера и без растяжек. albedo_color — оттенок (камень чуть темнее/светлее).
func _stoneify(node: MeshInstance3D, tex: Texture2D = STONE_TEX) -> MeshInstance3D:
	var base: Color = (node.material_override as StandardMaterial3D).albedo_color
	var key := base.to_html() + str(tex.get_rid())
	if not _stone_mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		# ИЗМЕНЕНО (22:12): текстура ChatGPT уже окрашена (серо-синий камень) — оттенок почти белый,
		# только чуть «теплее» и темнее/светлее по исходному цвету детали
		m.albedo_color = Color(1.0, 0.97, 0.94).lerp(base.lightened(0.6), 0.25)
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)   # тайл = 3 м (из заметок ChatGPT)
		m.roughness = 0.95
		_stone_mat_cache[key] = m
	node.material_override = _stone_mat_cache[key]
	return node


# Z передней стены для X: парабола. В центре стена выдаётся вперёд на FRONT_BULGE,
# у угловых башен (x = ±14) — на обычном месте (z = 12). (x/14)² = 0 в центре и 1 на краях.
func _front_z(x: float) -> float:
	var ang := _find_angle(0.0, PI, func(a): return _on_wall(a).x, x)   # передняя половина: 0°…180°
	return _on_wall(ang).z


# Стену собираем из коротких блоков вдоль дуги: каждый блок повёрнут по касательной (наклону дуги).
# В центре (|x| < 2.5) — проём под ворота.
func _build_front_arc(stone: Color) -> void:
	# ИЗМЕНЕНО (20:51): сама стена теперь строится кругом (_build_ground_and_walls) — здесь только башни
	# Башни на стене — те же модели, что в бою (пушка, Гатлинг, дробовик, зенитка)
	var models := ["twr_cannon", "twr_gatling", "twr_shotgun", "twr_flak"]
	var spots := [-14.0, -7.0, 7.0, 14.0]
	for k in spots.size():
		var scene: PackedScene = load("res://assets/models/towers/%s.glb" % models[k])
		var turret: Node3D = scene.instantiate()
		turret.position = Vector3(spots[k], WALL_H + 0.08, _front_z(spots[k]))
		turret.scale = Vector3.ONE * 1.1
		add_child(turret)
		turret.rotation.y = PI                                            # смотрит наружу (+Z)
		_front_turrets.append([turret, randf() * TAU, turret.find_child("Head", true, false)])


# Башни поворачиваются МЕДЛЕННО, как часовые: плавно влево-вправо (синус), «смотрят» наружу (+Z).
# ===============================================================
# ИЗМЕНЕНО 22.12, 07:05 (Никита: «замок пустоват — нужны свисающие растения, выступы, балконы»).
# Детали, которые делают стену «прожитой», раскладка по зерну игрока (у каждого своя, не меняется):
#   1) ПЛЮЩ: свисает с верха стены по внутренней и внешней стороне — гроздья тёмно-зелёных
#      «листовых комков» (приплюснутые сферы) сверху вниз, чем ниже — тем меньше; кое-где цветы.
#   2) ДЕРЕВЯННЫЕ ГАЛЕРЕИ (хоардинги) — навесные балкончики на стене: настил на балках-консолях,
#      перила, двускатная крыша из досок. Выступают наружу — у стены появляется «рельеф».
#   3) ЦВЕТОЧНЫЕ ЯЩИКИ под окнами донжона, с которых свисают цветы.
# Всё неподвижное — склеится mesh_merge (на FPS почти не влияет).
# ===============================================================
func _build_wall_details(seed_value: int) -> void:
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): плющ, цветы, деревянные галереи со стражниками с копьями — из замка, на базе их нет
	return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 404
	var leaf := [Color(0.2, 0.36, 0.16), Color(0.26, 0.42, 0.2), Color(0.17, 0.3, 0.14)]
	var flower := [Color(0.95, 0.45, 0.6), Color(0.98, 0.9, 0.5), Color(0.85, 0.85, 0.98)]
	# 1) плющ
	for k in 16:
		var ang := rng.randf_range(0.0, TAU)
		if absf(wrapf(ang - PI / 2.0, -PI, PI)) < 0.45:          # у ворот не растёт (там башни и решётка)
			continue
		var p := _on_wall(ang)
		var out := Vector3(cos(ang), 0, sin(ang))                  # наружу от центра замка
		var side := 1.0 if rng.randf() < 0.5 else -1.0             # внешняя или внутренняя сторона
		var face := p + out * side * 0.84
		var drop := rng.randf_range(1.4, WALL_H - 0.2)
		var width := rng.randf_range(0.8, 1.8)
		var tangent := Vector3(-sin(ang), 0, cos(ang))
		var y := WALL_H + 0.1
		while y > WALL_H - drop:
			var t := (WALL_H - y) / drop                             # 0 вверху … 1 внизу
			for j in 3:
				var sz := lerpf(0.42, 0.18, t) * rng.randf_range(0.8, 1.2)
				var pos := face + tangent * rng.randf_range(-width, width) * (1.0 - t * 0.6) + Vector3(0, y, 0)
				var clump := _sphere(sz, pos, leaf[rng.randi_range(0, 2)])
				clump.scale = Vector3(1.0, 0.8, 0.45)
				clump.look_at_from_position(pos, pos + out * side, Vector3.UP)
				if rng.randf() < 0.12:
					_sphere(0.08, pos + out * side * 0.12, flower[rng.randi_range(0, 2)])
			y -= 0.32
	# 2) деревянные галереи на стене
	var wood := Color(0.42, 0.29, 0.18)
	for k in 6:   # ИЗМЕНЕНО 07:45: галерей больше — в них стоят стражники
		var ang := rng.randf_range(0.0, TAU)
		if absf(wrapf(ang - PI / 2.0, -PI, PI)) < 0.6:
			continue
		var p := _on_wall(ang)
		var out := Vector3(cos(ang), 0, sin(ang))
		var root := Node3D.new()
		root.position = p + out * 0.8 + Vector3(0, WALL_H - 0.9, 0)
		root.rotation.y = atan2(out.x, out.z)                    # «вперёд» (+Z) галереи — наружу
		add_child(root)
		var len := rng.randf_range(2.4, 4.0)
		_box(Vector3(len, 0.12, 1.0), Vector3(0, 0, 0.5), wood, root)                 # настил
		for x in [-len / 2.0 + 0.2, 0.0, len / 2.0 - 0.2]:
			var brace := _box(Vector3(0.12, 0.12, 1.0), Vector3(x, -0.35, 0.4), wood.darkened(0.2), root)   # балка-консоль
			brace.rotation.x = 0.6
		_box(Vector3(len, 0.6, 0.06), Vector3(0, 0.36, 0.98), wood.lightened(0.05), root)   # перила
		var roof_l := _box(Vector3(len + 0.3, 0.06, 0.8), Vector3(0, 1.45, 0.75), Color(0.35, 0.22, 0.16), root)
		roof_l.rotation.x = 0.45                                                      # крыша из досок
		for x in [-len / 2.0 + 0.1, len / 2.0 - 0.1]:
			_box(Vector3(0.1, 1.3, 0.1), Vector3(x, 0.75, 0.95), wood.darkened(0.15), root)   # стойки
		# ИЗМЕНЕНО 07:45 (Никита: «балкончики, где стоят стражи»): в галерее — стражник с копьём,
		# смотрит наружу. Стоит неподвижно (часовой) — дёшево для телефона.
		var guard := Node3D.new()
		guard.position = Vector3(rng.randf_range(-len / 4.0, len / 4.0), 0.06, 0.55)
		guard.scale = Vector3.ONE * 1.25
		root.add_child(guard)
		_cyl(0.2, 0.24, 0.7, Vector3(0, 0.35, 0), Color(0.26, 0.29, 0.38), 8, guard)           # мундир
		_sphere(0.17, Vector3(0, 0.88, 0), Color(0.88, 0.7, 0.56), guard)                     # голова
		_cyl(0.2, 0.18, 0.14, Vector3(0, 1.02, 0), Color(0.55, 0.55, 0.58), 8, guard)        # шлем
		_cyl(0.025, 0.025, 1.6, Vector3(0.28, 0.75, 0.05), Color(0.4, 0.28, 0.16), 4, guard)  # копьё
		_cyl(0.0, 0.05, 0.2, Vector3(0.28, 1.62, 0.05), Color(0.7, 0.7, 0.72), 4, guard)
	# 3) цветочные ящики под окнами донжона
	for side in [-1.0, 1.0]:
		for y in [3.5, 6.2]:
			var base := KEEP_POS + Vector3(side * 3.5, y - 0.65, 3.75)
			_box(Vector3(0.9, 0.25, 0.35), base, Color(0.45, 0.3, 0.18))
			for j in 5:
				_sphere(0.12, base + Vector3(-0.35 + j * 0.175, 0.17, 0), flower[(j + int(y)) % 3])
				var hang := _sphere(0.1, base + Vector3(-0.3 + j * 0.15, -0.25 - (j % 2) * 0.15, 0.12), leaf[j % 3])
				hang.scale = Vector3(1, 1.6, 0.6)


# ИЗМЕНЕНО 06:55: пушка на надвратной башне: площадка с зубцами + модель пушки из боя
var _gun_count := 0
func _gate_tower_gun(p: Vector3, stone: Color) -> void:
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): площадка вышки: стальной пол и кольцо мешков с песком (было: каменные зубцы)
	var floor_node := _box(Vector3(3.9, 0.3, 3.9), p + Vector3(0, 5.75, 0), stone.darkened(0.15))
	floor_node.material_override = ModelTex._material("Steel")
	floor_node.rotation.y = 0.0     # ИЗМЕНЕНО 24.12, 03:55: площадка ровно, как и сама башня
	for k in 12:                                                                         # мешки по кругу
		var a := TAU * k / 12.0
		var bag := _box(Vector3(0.95, 0.4, 0.45), p + Vector3(cos(a) * 1.6, 6.1, sin(a) * 1.6), Color(0.6, 0.52, 0.38))
		bag.rotation.y = -a + PI / 2
		bag.material_override = ModelTex._material("Sandbag")
	# модель: у ворот — пушки, на остальных башнях по очереди гатлинг / зенитка / дробовик (разнообразие)
	var models := ["twr_cannon", "twr_gatling", "twr_flak", "twr_shotgun"]
	var idx := 0 if _gun_count < 2 else 1 + (_gun_count % 3)
	_gun_count += 1
	var scene: PackedScene = load("res://assets/models/towers/%s.glb" % models[idx])
	var gun: Node3D = scene.instantiate()
	gun.position = p + Vector3(0, 5.9, 0)
	# смотрит НАРУЖУ от центра замка. «Вперёд» у модели — −Z: Ry(θ)·(0,0,−1) = (−sin θ, 0, −cos θ) = out
	var out := Vector3(0, 0, 1)      # ИЗМЕНЕНО 24.12, 03:55: надвратные пушки смотрят прямо вперёд (+Z), не вкось
	gun.rotation.y = atan2(-out.x, -out.z)
	gun.scale = Vector3.ONE * 1.0
	add_child(gun)
	_front_turrets.append([gun, randf() * TAU, gun.find_child("Head", true, false)])


# ИЗМЕНЕНО 07:25: стрелки часов на площади = локальное время телефона.
# Минутная: 360° за 60 мин → угол = минуты/60 · 2π. Часовая: 360° за 12 ч, плюс доля от минут.
# Минус — потому что вращение вокруг Z «против часовой», если смотреть на циферблат спереди.
var _clock_hands: Array = []
func _update_clocks() -> void:
	var t := Time.get_time_dict_from_system()
	var m: float = t.minute + t.second / 60.0
	var h: float = float(t.hour % 12) + m / 60.0
	for pair in _clock_hands:
		pair[0].rotation.z = -h / 12.0 * TAU
		pair[1].rotation.z = -m / 60.0 * TAU


func _sweep_turrets() -> void:
	# ИЗМЕНЕНО 06:55: поворачивается только ГОЛОВА с пушкой (узел «Head»), а основание стоит на месте.
	# Пушка «осматривает» поле: плавно влево-вправо, иногда замирает (синус в 3-й степени — пауза у краёв).
	for t in _front_turrets:
		var s := sin(_time * 0.3 + t[1])
		var head: Node3D = t[2]
		if head:
			head.rotation.y = s * s * s * 0.9
		else:
			t[0].rotation.y = PI + s * 0.7


# Табличка над донжоном (как у площадок)
func _build_keep_label() -> void:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96
	label.outline_size = 18
	label.modulate = Color(1.0, 0.88, 0.55)
	label.position = KEEP_POS + Vector3(0, 3.0, 5.5)
	label.visible = SHOW_LABELS
	add_child(label)
	_labels[KEEP_ID] = label


# ===============================================================
# ИЗМЕНЕНО (решение Никиты 00:43): ПЛОЩАДЬ-ЯРМАРКА В ЦЕНТРЕ ЗАМКА
# ===============================================================
# Круг брусчатки (текстура cobble.png сверху), латунный бордюр, в центре — стимпанк-часовая колонна:
# каменное основание, латунная колонна с трубами, часы на 4 стороны, крутящиеся шестерни, пар сверху.
func _build_plaza() -> void:
	# ИЗМЕНЕНО 24.12, 02:10 (Никита: «то, что по центру, не нравится»): вместо ярмарочной брусчатки с ящиками —
	#   ПЛАЦ: бетонная площадка, по центру флагшток с флагом на бетонном постаменте, по краю жёлтая
	#   разметка. Вокруг плаца — кольцевая дорога, по ней патрулирует танк (castle_outpost.gd).
	# ИЗМЕНЕНО 26.12.2026, 13:20 (Никита: «убрал бы круг»): круглый плац, флагшток и жёлтое кольцо убраны. Теперь это
	#   квадратная бетонная плита под Штаб, вокруг неё — квартал улиц (см. _build_roads).
	var slab := _box(Vector3(14.6, 0.08, 14.6), PLAZA_CENTER + Vector3(0, 0.04, 0), Color.WHITE)
	slab.material_override = Maps._tex("t3_concrete_slabs", 4.0, Color(0.68, 0.68, 0.66))
	# ИЗМЕНЕНО 22.12, 08:20 (Никита: «башня в центре нехорошо прорисована — убрать»): часовой колонны
	# на площади больше нет (и её колокола-часов). Функция _update_clocks пустая (нет стрелок).


# ИЗМЕНЕНО (00:43): ГУЛ ТОЛПЫ на ярмарке — закольцованный звук. Играет, только пока замок на экране.
func _start_crowd_sound(sound: AudioStreamWAV = CROWD_SOUND, volume: float = -10.0) -> void:
	var stream: AudioStreamWAV = sound.duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD     # по кругу
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_crowd = AudioStreamPlayer.new()
	_crowd.stream = stream
	_crowd.bus = "SFX"
	_crowd.volume_db = volume
	add_child(_crowd)
	_crowd.play()
	visibility_changed.connect(func(): _crowd.stream_paused = not is_visible_in_tree())


# ИЗМЕНЕНО (00:43): ПОЛ ДВОРА по контуру стен. Обходим стены по кругу (правая → задняя → левая →
# передняя), собираем точки контура и строим «веер» треугольников из центра двора (SurfaceTool).
# Так двор не вылезает прямоугольником за стены — снаружи видно луг.
func _build_court_floor() -> void:
	var outline: Array = []
	for k in 120:                                      # ИЗМЕНЕНО (22:24): контур — по неровной стене
		outline.append(_on_wall(TAU * k / 120.0, 0.8))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var center := COURT_CENTER
	for i in outline.size():
		var a: Vector3 = outline[i]
		var b: Vector3 = outline[(i + 1) % outline.size()]
		# порядок вершин против часовой (если смотреть сверху) — лицевая сторона вверх
		st.add_vertex(center)                         # ИЗМЕНЕНО (20:51): круг обходим в другую сторону —
		st.add_vertex(a)                              # меняем порядок, чтобы лицевая сторона смотрела вверх
		st.add_vertex(b)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = Maps._tex("tex_op_gravel", 3.0, Color(0.66, 0.6, 0.52))   # ИЗМЕНЕНО 24.12, 00:05: двор аванпоста — гравий (ChatGPT, набор «аванпост»)
	node.position.y = -0.01
	add_child(node)


# ===============================================================
# ИЗМЕНЕНО (решение Никиты 22:24): ХОЛМ. Двор остаётся на высоте 0, а всё вокруг опущено на HILL
# (outside.position.y = −HILL). Между ними — земляной ОТКОС: кольцо от подножия стены (высота 0)
# наружу на SLOPE метров вниз до луга. Перед воротами — пологий въезд (пандус).
# ===============================================================
func _build_hill() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 120
	for k in n:
		var a1 := TAU * k / n
		var a2 := TAU * (k + 1) / n
		var top1 := _on_wall(a1, 0.8)
		var top2 := _on_wall(a2, 0.8)
		var bot1 := _on_wall(a1, 0.8 + SLOPE) + Vector3(0, -HILL - 0.05, 0)
		var bot2 := _on_wall(a2, 0.8 + SLOPE) + Vector3(0, -HILL - 0.05, 0)
		# два треугольника на кусок кольца; порядок — лицом вверх/наружу
		for v in [top1, bot1, top2, top2, bot1, bot2]:
			st.add_vertex(v)
	st.generate_normals()
	var slope := MeshInstance3D.new()
	slope.mesh = st.commit()
	slope.material_override = Maps._tex("t3_ground_dry_dirt", 5.0, Color(0.72, 0.7, 0.66))   # ИЗМЕНЕНО 25.12, 01:10: земля ChatGPT   # ИЗМЕНЕНО 23.12, 05:20: откос — сухая земля, не трава
	add_child(slope)
	# Въезд к воротам: наклонная полоса грязной дороги от ворот вниз
	var gate_z := _front_z(0.0)
	var ramp := _box(Vector3(5.5, 0.2, SLOPE + 1.5), Vector3(0, -HILL / 2.0, gate_z + 0.8 + SLOPE / 2.0), Color.WHITE)
	ramp.rotation.x = atan2(HILL, SLOPE)           # наклон = высота / длина
	ramp.material_override = TexLib.mat("mud_road")



# ===============================================================
# ИЗМЕНЕНО 24.12, 02:10 (Никита: «дорожки между зданиями, где ездит танк, крутит башню, разведывает»):
# АСФАЛЬТОВЫЕ ДОРОГИ ВНУТРИ БАЗЫ:
#   • кольцо вокруг плаца (радиус RING_R) — по нему патрулирует танк;
#   • от кольца к КАЖДОЙ площадке здания — короткий подъезд (здание стоит к кольцу лицом).
# Дорога — лента (TexLib.ribbon) с асфальтом ChatGPT (23) поверх; все ленты потом склеиваются в одну.
# ===============================================================
const RING_R := 9.2

func _asphalt(points: Array, width: float) -> void:
	var road := TexLib.ribbon(points, width, "path_dirt", 4.0, 0.05)
	road.material_override = Maps._tex("t3_asphalt_old", 5.0, Color(0.7, 0.68, 0.64))   # ИЗМЕНЕНО 24.12, 22:55: асфальт от ChatGPT (задание 3)   # тёплый серый: синеватый асфальт ChatGPT приглушён
	add_child(road)


func _build_roads() -> void:
	# ИЗМЕНЕНО 26.12.2026, 13:20: вместо круглой дороги — прямые улицы вокруг Штаба: получается обычный квартал
	for side in [-1.0, 1.0]:
		_asphalt([Vector3(side * RING_R, 0, PLAZA_CENTER.z - RING_R - 1.5), Vector3(side * RING_R, 0, PLAZA_CENTER.z + RING_R + 1.5)], 3.0)
	# ИЗМЕНЕНО 24.12, 01:40: здания теперь рядами у стен — вместо «лучей» от кольца к каждому зданию
	#   две ПРОДОЛЬНЫЕ улицы вдоль рядов (x = ±12.6) от задних зданий до передних,
	#   и короткий проезд к зданию у задней стены (госпиталь).
	# ИЗМЕНЕНО 24.12, 01:55 (Никита: «боковые дороги внизу у ворот соединяются под 90°»):
	#   поперечная улица вдоль передней стены (z = 12.8) — от левой улицы до правой, через главную.
	#   Боковые улицы доходят до неё и поворачивают ровно под прямым углом (угол — одна точка ломаной).
	#   Три прямых куска; поперечный длиннее на полширины с каждой стороны — угол заполнен целиком, без «скоса».
	for side in [-1.0, 1.0]:
		_asphalt([Vector3(side * 12.6, 0, -26.5), Vector3(side * 12.6, 0, 12.8)], 3.0)
	_asphalt([Vector3(-14.1, 0, 12.8), Vector3(14.1, 0, 12.8)], 3.0)
	# ИЗМЕНЕНО 24.12, 03:05 (Никита: «совместить дорожки — параллельно провести и соединить круг с боковыми»):
	#   две поперечные улицы, КАСАТЕЛЬНЫЕ к кольцу сверху и снизу (z = центр ∓ RING_R), от левой улицы до правой,
	#   и короткие перемычки по оси кольца (z = центр) — кольцо соединено с боковыми улицами в 4 местах.
	for z in [PLAZA_CENTER.z - RING_R, PLAZA_CENTER.z + RING_R]:
		_asphalt([Vector3(-14.1, 0, z), Vector3(14.1, 0, z)], 3.0)
	for side in [-1.0, 1.0]:
		_asphalt([Vector3(side * (RING_R - 0.5), 0, PLAZA_CENTER.z), Vector3(side * 14.1, 0, PLAZA_CENTER.z)], 3.0)
	# ИЗМЕНЕНО 25.12, 23:30: проезд к госпиталю у задней стены убран вместе с госпиталем



# ===============================================================
# ИЗМЕНЕНО 24.12, 04:05 (Никита: «флаг должен развеваться на ветру, иногда складываться»):
# Флаг — плоскость 3 × 1.8 м, нарезанная на 24 × 8 кусочков (чтобы было чему изгибаться).
# Двигает её ШЕЙДЕР вершин (vertex), а не код: видеокарта сама сдвигает каждую точку каждый кадр.
#   x — расстояние от древка (UV.x: 0 у древка, 1 на конце). Древко неподвижно, конец гуляет сильнее.
#   ВЕТЕР (wind) медленно меняется сам по себе (два синуса разной частоты): 0 — штиль, 1 — порыв.
#   1) Волна по полотнищу: sin(x·9 − время·скорость) · размах · x · ветер — бежит от древка к концу.
#   2) Штиль → флаг ОБВИСАЕТ: конец опускается вниз и прижимается к древку (полотнище «складывается»).
# Двусторонний (cull_disabled), цвет — песочно-жёлтый с тёмной каймой у края (через UV).
# ===============================================================
func _build_flag(pole_top: Vector3) -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.0, 1.8)
	pm.subdivide_width = 23
	pm.subdivide_depth = 7
	pm.orientation = PlaneMesh.FACE_Z            # плоскость стоит вертикально (как полотнище)
	pm.center_offset = Vector3(1.5, -0.9, 0)     # левый верхний угол — у древка
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 cloth : source_color = vec4(0.86, 0.68, 0.2, 1.0);
void vertex() {
	float x = UV.x;
	float wind = 0.5 + 0.5 * sin(TIME * 0.21) * sin(TIME * 0.13 + 1.7);   // 0 штиль … 1 порыв
	float wave = sin(x * 9.0 - TIME * (3.0 + 4.0 * wind)) * 0.22 * x * (0.25 + wind);
	VERTEX.z += wave;
	VERTEX.y += sin(x * 5.0 - TIME * 3.0) * 0.05 * x * wind;
	// штиль: конец полотнища падает вниз и прижимается к древку
	float calm = 1.0 - smoothstep(0.15, 0.6, wind);
	VERTEX.y -= calm * x * 1.4;
	VERTEX.x *= mix(1.0, 0.45, calm);
	VERTEX.z += calm * sin(x * 14.0) * 0.12 * x;   // складки
}
void fragment() {
	float edge = step(0.94, UV.x) + step(UV.y, 0.05) + step(0.95, UV.y);
	ALBEDO = mix(cloth.rgb, cloth.rgb * 0.45, clamp(edge, 0.0, 1.0));
	ROUGHNESS = 0.9;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var flag := MeshInstance3D.new()
	flag.mesh = pm
	flag.material_override = mat
	flag.position = pole_top
	add_child(flag)
	_flag_node = flag      # ссылка из переменной — mesh_merge его не склеит (флаг должен двигаться)


var _flag_node: MeshInstance3D
var dark := 0.0                  # ИЗМЕНЕНО 24.12, 05:25: ночь без «сумрачной добавки» (0 — день, 1 — ночь)
var _glow_mats: Array = []       # [материал, его яркость свечения] — окна, лампы, стёкла прожекторов


# ИЗМЕНЕНО 24.12, 05:25 (Никита: «днём фонари, прожекторы и свет в домах гасить»):
#   один раз собираем все светящиеся материалы базы (emission включён: окна штаба, лампочки, стёкла),
#   запоминаем их «полную» яркость и каждый кадр ставим яркость × «насколько ночь» (dark).
func _set_glow(k: float) -> void:
	if _glow_mats.is_empty():
		var seen := {}
		for mi in find_children("*", "MeshInstance3D", true, false):
			var m3 := mi as MeshInstance3D
			if m3.mesh == null:
				continue
			for i in m3.mesh.get_surface_count():
				var mat = m3.get_surface_override_material(i)
				if mat == null:
					mat = m3.mesh.surface_get_material(i)
				if m3.material_override:             # ИЗМЕНЕНО 26.12.2026, 14:00: у склеенных деталей материал лежит здесь — окна Штаба горели днём
					mat = m3.material_override
				if mat is StandardMaterial3D and mat.emission_enabled and not seen.has(mat):
					seen[mat] = true
					_glow_mats.append([mat, mat.emission_energy_multiplier])
		if _glow_mats.is_empty():
			_glow_mats.append([null, 0.0])                # «уже искали» — не искать каждый кадр
	for g in _glow_mats:
		if g[0]:
			g[0].emission_energy_multiplier = g[1] * smoothstep(0.15, 0.6, k)


# ИЗМЕНЕНО 25.12, 18:00: поставить свет базы на ТЕКУЩЕЕ время суток, не дожидаясь _process.
#   Нужно для прогрева за занавесом: там игра на паузе. Ночью горят фонари и прожекторы, а освещённым предметам
#   нужен другой вариант шейдера. Не включим свет сейчас — он готовился бы уже на глазах у игрока.
func sync_now() -> void:
	_process(0.0)
	if _outpost:
		_outpost._process(0.0)


# ИЗМЕНЕНО 25.12, 18:00: база уходит со сцены — вернуть лампам и окнам их настоящую яркость.
#   Материал модели ОДИН на всю игру: его же берёт бой (battle_base.gd) и следующая база. Днём мы гасим его
#   до нуля; без возврата лампы оставались бы тёмными в бою, а новая база запомнила бы ноль как «полную» яркость.
func _exit_tree() -> void:
	for g in _glow_mats:
		if g[0]:
			g[0].emission_energy_multiplier = g[1]



# ===============================================================
# ИЗМЕНЕНО 24.12, 06:10 (оптимизация «ужать»): ЗДАНИЯ ОДНОЙ ГРУДОЙ.
# Каждое здание лежит в своём узле (_building_nodes) — его надо уметь снести и построить заново при
# улучшении, поэтому общая склейка (merge_tree) их НЕ трогает. Итог: 14 зданий × ~10 материалов =
# ~140 отдельных мешей (и ещё столько же в тени).
# Теперь: копии всех неподвижных мешей всех зданий (в мировых координатах) собираем в один узел
# _bmerged и склеиваем его по материалам (~15 мешей на ВСЕ здания). Оригиналы прячем (visible = false),
# но не удаляем — при улучшении здания всё пересобирается заново. Крутящиеся части (Spin_*) и
# точки дыма не трогаем — они живые.
# ===============================================================
var _bmerged: Node3D

func _merge_buildings() -> void:
	if _bmerged:
		_bmerged.queue_free()
		_bmerged = null
	var live := {}
	for sp in _spinners:
		if is_instance_valid(sp[0]):
			live[sp[0]] = true
	var holder := Node3D.new()
	var count := 0
	for id in _building_nodes:
		var root: Node3D = _building_nodes[id]
		if not is_instance_valid(root) or root.is_queued_for_deletion():
			continue
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null or not m.visible or _under_live(m, live) or MeshMerge._is_billboard(m):
				continue
			var copy := MeshInstance3D.new()
			copy.mesh = m.mesh
			copy.material_override = m.material_override
			for i in m.mesh.get_surface_count():
				var o := m.get_surface_override_material(i)
				if o:
					copy.set_surface_override_material(i, o)
			copy.transform = global_transform.affine_inverse() * m.global_transform
			copy.cast_shadow = m.cast_shadow
			holder.add_child(copy)
			m.visible = false
			count += 1
	add_child(holder)
	MeshMerge.merge_static(holder)
	for mi in holder.find_children("Merged*", "MeshInstance3D", true, false):
		_weather(mi)               # ИЗМЕНЕНО 26.12.2026, 13:20: стены «ведёт», крыши проседают
	_bmerged = holder
	print("Здания: склеено ", count, " мешей")
	Look.add_normals(self)     # ИЗМЕНЕНО 24.12, 19:10: рельеф всем текстурам базы (новые материалы после стройки — тоже)


# «ВРЕМЯ И ФИЗИКА» (ИЗМЕНЕНО 26.12.2026, 13:20, новая функция; Никита: «здания ровные, как по формулам, таких не бывает»).
#   Сдвигаем каждую вершину склеенных зданий плавной волной: стены чуть кривые, углы не ровно 90°, крыши провисают.
#   Волна зависит только от МЕСТА вершины в мире: у двух деталей, стоящих вплотную, вершины сдвинутся одинаково,
#   поэтому щелей не будет. У земли сдвига нет (k = 0) — здание не «взлетает» и не тонет.
func _weather(mi: MeshInstance3D) -> void:
	var src := mi.mesh as ArrayMesh
	if src == null:
		return
	var out := ArrayMesh.new()
	for surf in src.get_surface_count():
		var arr := src.surface_get_arrays(surf)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var p := v[i]
			var k := clampf(p.y / 3.0, 0.0, 1.0)
			v[i] = p + Vector3(
				sin(p.z * 1.7 + p.y * 0.9) * 0.11 + sin(p.z * 0.6 + 2.0) * 0.12,
				-absf(sin(p.x * 1.1 + p.z * 0.8)) * 0.16,
				sin(p.x * 1.5 + p.y * 1.2 + 1.0) * 0.11 + sin(p.x * 0.5) * 0.12) * k
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(src.surface_get_primitive_type(surf), arr)
	mi.mesh = out


func _under_live(n: Node, live: Dictionary) -> bool:
	var p := n
	while p and p != self:
		if live.has(p):
			return true
		p = p.get_parent()
	return false
