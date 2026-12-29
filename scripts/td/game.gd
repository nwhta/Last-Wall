# game.gd
# ГЛАВНЫЙ СКРИПТ БОЯ (Last Wall).
# ИЗМЕНЕНО (v2.1): дорожки больше нет. Рой идёт ПО ПРЯМОЙ на замок.
# Героев не ставим: 5 героев с самого начала стоят НА СТЕНЕ над воротами.
#
# Отвечает за:
#   1. Карту: поле + стена замка
#   2. Героев на стене
#   3. Волны врагов
#   4. Интерфейс: волна, HP стены, панель 5 героев с HP
#   5. Поражение: стена/ворота разрушены
extends Node3D

const EnemyScript = preload("res://scripts/td/enemy.gd")
const HeroScript = preload("res://scripts/td/hero.gd")
# ИЗМЕНЕНО 22.12, 04:30 (решение Никиты): масло заменено ПАРОВЫМИ КЛАПАНАМИ у подножия стены.
# Интерфейс тот же (world, slot_x, ground_z, climb_in, leave) — поэтому ниже меняется только этот preload.
# oil_crew.gd оставлен в проекте для истории, но больше не используется.
const OilCrewScript = preload("res://scripts/td/steam_vent.gd")
const WallPeopleScript = preload("res://scripts/td/wall_people.gd")   # ИЗМЕНЕНО (22:26): ремонтники и стражники
const GateScript = preload("res://scripts/td/gate.gd")
const SfxScript = preload("res://scripts/td/sfx.gd")   # ИЗМЕНЕНО: звуки
const Effects = preload("res://scripts/td/effects.gd")
const Cards = preload("res://scripts/td/cards.gd")               # ИЗМЕНЕНО: карты
const CardScreenScript = preload("res://scripts/td/card_screen.gd")
const TooltipScript = preload("res://scripts/td/tower_tooltip.gd")  # ИЗМЕНЕНО: тултип башни
const DevPanelScript = preload("res://scripts/td/dev_panel.gd")  # ИЗМЕНЕНО: тестер-панель
const HudDamage = preload("res://scripts/ui/hud_damage.gd")   # ИЗМЕНЕНО 24.12, 02:50
const BattleBase = preload("res://scripts/td/battle_base.gd")  # ИЗМЕНЕНО 24.12, 03:40
const GameMenu = preload("res://scripts/ui/game_menu.gd")          # ИЗМЕНЕНО (23:49): профиль, ⚙, ×2
const HudIcon = preload("res://scripts/ui/hud_icon.gd")
const UISkin = preload("res://scripts/ui/skin.gd")
const TexLib = preload("res://scripts/castle/tex_lib.gd")
const WallBeltScript = preload("res://scripts/td/wall_belt.gd")   # ИЗМЕНЕНО (22.12, 00:20): конвейер боеприпасов      # ИЗМЕНЕНО (23:58): пятна боя (кровь, воронки, трещины)             # ИЗМЕНЕНО (21.12, 23:10): картинки интерфейса            # ИЗМЕНЕНО (23:48): иконки у полосок
const SquadScript = preload("res://scripts/td/squad.gd")         # ИЗМЕНЕНО 26.12, 00:50: герои на стене
const RoundButton = preload("res://scripts/ui/round_button.gd")
var _squad: Node3D = null
const Maps = preload("res://scripts/td/maps.gd")                  # ИЗМЕНЕНО (20:04): карты

# ИЗМЕНЕНО (20:04): РЕЖИМ = 10 ВОЛН на одной карте. Отбил 10-ю → карта пройдена → следующая.
# ИЗМЕНЕНО 24.12, 05:05 (Никита: «угроза меняет число волн»): было const 10. Теперь переменная —
#   в начале боя берётся из Profile.waves_for_threat() (6 … 14 волн по угрозе на базе).
var MAP_WAVES := 10
var _horde := false            # угроза ≥ 80 %: в конце последней волны выходит босс
var _kills := 0                # сколько зомби убито за бой (снижает угрозу)
# ИЗМЕНЕНО 24.12, 01:10 (Никита: «с угрозой растут и сильные соперники, и посильнее становятся»):
#   _threat_k = угроза 0…1. От неё: ×здоровье до +60 %, ×урон по стене до +30 %,
#   и сильные виды (орк, циклоп, гарпия, катапульта) выходят чаще и с более ранних волн.
var _threat_k := 0.0
var _hud_damage: Control       # ИЗМЕНЕНО 24.12, 03:20: побитая панель — растёт с волнами
var _seen_kinds := {}
var _plate_marks: Array = []   # ИЗМЕНЕНО 24.12, 04:20: следы на табличках — растут вместе с панелью          # ИЗМЕНЕНО 24.12, 02:15: какие виды зомби уже выходили в этом бою
var map_id := "forest"

# ---------------------------------------------------------------
# КАРТА. Координаты в метрах: X — влево/вправо, Z — «вдаль» (минус = дальше от камеры).
# ---------------------------------------------------------------
const GATE_POSITION := Vector3(0, 0, 4.5)   # центр стены (середина дуги)
# ИЗМЕНЕНО: стена выгнута ДУГОЙ к полю. Центр окружности — позади стены (ближе к камере).
# Должно совпадать с ARC_R в blender_scripts/castle_wall.py!
const ARC_R := 65.0   # ИЗМЕНЕНО: дуга ~14° (было 14 м ≈ 70°) — лёгкий изгиб
const CYCLOPS_THROW_DIST := 4.0   # ИЗМЕНЕНО 04:00: на сколько метров от стены циклоп встаёт кидать камни
const WALL_HALF_DEPTH := 1.7                # ИЗМЕНЕНО 03:45: стена шире (толщина 3.4 м, было 2.0) — синхронно с castle_wall.py
const ENEMY_BODY := 0.9                     # враг останавливается чуть ДО стены (длина тела)
const SPAWN_Z := -36.0   # ИЗМЕНЕНО: враги выходят из тёмного леса на дальнем краю поля (было -26 — середина экрана)                      # откуда выходит Рой (дальний край поля)
const SPAWN_HALF_WIDTH := 6.5               # ширина полосы, по которой идут жуки (±6.5 м)

# Места башен на стене: X слева направо. Z считается по дуге (функция _arc_z).
const HERO_X: Array[float] = [-6.0, -3.0, 0.0, 3.0, 6.0]
const ZOMBIE_TEST_SLOW := 0.7   # ИЗМЕНЕНО 28.12.2026 (Никита: «зомби на 30% помедленнее» на время теста кубами)
const ENEMY_SPEED_MULT := 0.66   # ИЗМЕНЕНО 24.12, 20:20 (Никита: «зомби побыстрее — ходячих и бегунов»): 0.52 → 0.66 (+27%).
#   # ИЗМЕНЕНО 24.12, 01:25 (Никита: «всех медленнее»): было 0.65 (−20%).
# ИЗМЕНЕНО (22.12, 02:25): общий множитель скорости врагов (на телефоне было слишком быстро)
const WALL_TOP := 3.0  # высота стены: башни стоят наверху
# ИЗМЕНЕНО (решение 18.12.2026): старт — только ГЛАВНАЯ пушка по центру (место 2).
# Остальные 4 места пустые (-1), их заполняют карты установки. Тесла убрана из игры.
const EMPTY := -1
const MAIN_SLOT := 2
const START_TEAM: Array[int] = [EMPTY, EMPTY, HeroScript.Kind.CANNON, EMPTY, EMPTY]
# ИЗМЕНЕНО: ВОЛНЫ — бесконечные, каждая на 10% больше монстров (для теста баланса)
const WAVE_BASE_COUNT := 8          # монстров в 1-й волне
const WAVE_COUNT_GROWTH := 1.10     # ×1.10 каждую волну = +10%
const ENEMY_BASE_HP := 27.0   # ИЗМЕНЕНО 22.12, 06:10 (Никита): ещё −10% (было 30; до этого 40 → 30, −25%)
# ИЗМЕНЕНО 22.12, 05:25 (решение Никиты): HP монстров от волны НЕ растёт. Сложность растёт только
# числом врагов (+10% за волну, WAVE_COUNT_GROWTH) и составом волн (циклопы, големы…).
# 1.0 = «без роста»: pow(1.0, волна) = 1. Константу оставили, чтобы всё, что на неё опирается
# (паровые клапаны, «Залп»), автоматически стало ровным.
const ENEMY_HP_GROWTH := 1.0
const SLOW_HP_GROWTH := 1.30    # ИЗМЕНЕНО 29.12.2026: медленные (заражённые) — +30 % HP за волну (было 20 %)
const OTHER_HP_GROWTH := 1.10   # ИЗМЕНЕНО 29.12.2026: все остальные — +10 % HP за волну
const ARMORABLE := ["orc", "goblin", "cyclops", "catapult", "trebuchet"]   # ИЗМЕНЕНО 29.12.2026: кто может носить броню
const PLAYER_LEVEL_STEP := 0.05  # ИЗМЕНЕНО 29.12.2026: +5 % силы зомби за уровень игрока
var _slow_bonus := 0
var _fast_bonus := 0            # ИЗМЕНЕНО 29.12.2026: сколько «лишних» бегунов ещё выпустить в этой волне
const OFFER_SIZE := 5             # ИЗМЕНЕНО 29.12.2026 (Никита: «скиллов до 5 — экран позволяет»)
const XP_STRIP_H := 30.0        # ИЗМЕНЕНО 29.12.2026: высота полоски опыта игрока под панелью (бой)
var _xp_strip_h := 0.0          # её высота на экране (0 — в игрушечном стиле её там нет)            # ИЗМЕНЕНО 29.12.2026: сколько «лишних» медленных ещё выпустить в этой волне
# Опыт за убийство раньше рос вместе с HP (×1.3 за волну). Чтобы уровни не стали набираться медленнее,
# рост опыта оставлен отдельной константой.
const KILL_XP_GROWTH := 1.30
const HERO_SCALE := 1.3   # башни крупнее — на маленьком экране телефона их лучше видно
const HERO_NAMES := {
	HeroScript.Kind.CANNON: "Artillery Cannon", HeroScript.Kind.TESLA: "Tesla Tower",   # ИЗМЕНЕНО: было Steam Cannon
	HeroScript.Kind.MORTAR: "Shotgun", HeroScript.Kind.FLAMER: "Flamethrower",   # ИЗМЕНЕНО: мортира → дробовик
	HeroScript.Kind.GATLING: "Gatling Gun",
	HeroScript.Kind.FLAK: "Flak Cannon", HeroScript.Kind.GAUSS: "Gauss Cannon",   # ИЗМЕНЕНО: новые башни; 27.12.2026 — «паровой» не называем (Никита: она не на паре)
}  # ИЗМЕНЕНО: пока башни, не герои
# ИЗМЕНЕНО: места, куда можно ставить/менять башни картами. Главное место (2) — неприкосновенно.
const GUN_SLOTS: Array[int] = [0, 1, 3, 4]

# ---------------------------------------------------------------
# СОСТОЯНИЕ ИГРЫ
# ---------------------------------------------------------------
# roster — отряд из 5 героев. Каждый — словарь: kind, max_hp, hp, alive, node
var roster: Array[Dictionary] = []

var wave := 0
var _ammo_found := 0     # ИЗМЕНЕНО 28.12.2026: патроны, снятые с армейских зомби за бой
var wave_active := false
var to_spawn := 0                  # сколько врагов ещё выпустить в этой волне
var spawn_timer := 0.0
var between_timer := 4.0           # пауза перед волной (сек)
var game_over := false

# ИЗМЕНЕНО: ОПЫТ (XP). Башни (потом герои) качаются опытом за убитых врагов.
# Полоска заполнилась → новый уровень → (следующий шаг) выбор карты улучшения.
var level := 1
# ИЗМЕНЕНО (18.12.2026): полоска опыта ВСЕГДА до 100. Сложность растёт иначе:
# за врага даётся KILL_XP / 1.1^(уровень−1) — т.е. каждый уровень набирать на 10% тяжелее.
#   Lv1→2: 12.5 XP за врага = 8 врагов;  Lv2→3: 11.4 = 9 врагов;  Lv5→6: 8.5 = 12 врагов …
var xp := 0.0
var xp_to_next := 100.0
const KILL_XP := 12.5 / 1.3 / 1.5   # ИЗМЕНЕНО 27.12.2026, 14:30 (Никита): уровень ещё на 50% тяжелее — итого опыта за убийство почти вдвое меньше, чем было (12.5 → 6.4)
const HORN_DELAY := 1.8     # ИЗМЕНЕНО (23:45): сколько сек после горна до первого врага
const LEVEL_XP_GROWTH := 1.1
# ИЗМЕНЕНО: на уровнях 2–3 в тройке всегда есть карта установки башни (если есть пустое место)
const EARLY_BUILD_LEVELS := 3

# ИЗМЕНЕНО: КАРТЫ
# ИЗМЕНЕНО (решение 18.12.2026, второе): пушечные башни качаются ПО ОДНОЙ — игрок нажимает,
# какую улучшить (иначе буст слишком сильный). Тесла-пара — одна единица: её карта улучшает обе.
# Вернуть глобальную прокачку пушек = поставить true.
const UPGRADE_ALL_OF_TYPE := false
# Улучшения, которые получил ТИП башни целиком: {Kind: [id карт]}.
# ИЗМЕНЕНО: используется только для тесла-пары (и для пушек, если UPGRADE_ALL_OF_TYPE = true).
# Пушечные башни качаются по одной → новая башня после замены начинает с Lv. 1.
var type_upgrades := {}
var pending_cards := 0             # сколько выборов карт «в очереди» (если взяли несколько уровней сразу)
var rerolls_left := 1              # перетасовок за весь забег (принцип 6: защита от невезения)
var castle_taken: Array = []       # взятые одноразовые карты крепости
var current_offer: Array = []
var picking_card := ""             # карта, для которой выбираем башню
var card_screen: CanvasLayer
var global_rate_mult := 1.0        # «Перегрузка котлов»
var armor_mult := 1.0              # «Латунная обшивка»
var overload := false
var _overload_tick := 0.0

# ИЗМЕНЕНО: БОНУСЫ (таймеры в секундах; 0 = не действует)
var overdrive_timer := 0.0         # «Overdrive»: башни стреляют ×2
var shield_timer := 0.0            # «Emergency Shield»: стена неуязвима
var xp_mult := 1.0                 # «Scholar»: ×1.5 опыта до конца волны
var wave_total := 0                # ИЗМЕНЕНО: сколько врагов всего в текущей волне
var fog_timer := 0.0               # ИЗМЕНЕНО: «Steam Fog»: враги ×0.5 скорости
var _fog_mesh: MeshInstance3D
var status_label: Label

# ИЗМЕНЕНО: ТЕСТЕР-ПАНЕЛЬ — режим бога (стена не получает урон)
var god_mode := false

# ИЗМЕНЕНО: РУЧНОЕ УПРАВЛЕНИЕ главной пушкой
var _aim_touch := -1               # номер пальца, который целится (-1 = никто)
var _reticle: Node3D               # кольцо-прицел на земле
var _arc_dots: Array[MeshInstance3D] = []  # пунктир траектории
const AIM_MIN_DIST_FROM_WALL := 3.5  # ближе к стене не целимся — там тап по башне (тултип)

@onready var camera: Camera3D = $Camera3D
var gate: GateScript  # тип = наш скрипт ворот (preload выше)

# Интерфейс
var wave_label: Label
var gate_label: Label
var gate_bar: ProgressBar
var xp_label: Label        # ИЗМЕНЕНО: полоска опыта
var xp_bar: ProgressBar
# ИЗМЕНЕНО 25.12, 11:40 — этап 1 «сок»: шарики опыта, серия убийств, замедление в конце волны (juice.gd)
const Juice = preload("res://scripts/ui/juice.gd")
const COMBO_WINDOW := 2.0      # сек: если следующий зомби убит быстрее — серия продолжается
var _combo := 0
var _combo_last := -10.0       # время последнего убийства (сек с запуска)
var _combo_label: Label = null
var _combo_gold := 0           # ИЗМЕНЕНО 27.12.2026 (Никита: «комбо даёт прибавку к ресурсам, а не к уровню»): крышки за серии
var message_label: Label
var restart_button: Button
var menu_button: Button      # ИЗМЕНЕНО: «В главное меню»
var fps_label: Label
var level_tag: Label       # крупный номер уровня — на значке у верхней панели
var level_badge: Label     # ИЗМЕНЕНО: значок уровня у полоски XP
var _bottom_panel: Control  # ИЗМЕНЕНО 03:30: нижняя панель XP/HP — по ней ставим стену
var _cam_v_base := 0.0      # ИЗМЕНЕНО 03:30: базовый сдвиг камеры (стена прямо над панелью)
var hero_labels: Array[Label] = []
var hero_bars: Array[ProgressBar] = []


func _ready() -> void:
	EnemyScript.KILLED_BY.clear()   # ИЗМЕНЕНО 27.12.2026: статистика «кто добил» — с нуля на каждый бой
	HeroScript.AMMO_SPENT = 0                 # ИЗМЕНЕНО 27.12.2026: счёт потраченных патронов — с нуля на каждый бой
	# Камера: позади и над замком, смотрит вдаль на поле, откуда идёт Рой (вид 3/4)
	# ИЗМЕНЕНО: камера чуть ниже — стена ближе к полоскам XP/HP внизу экрана
	camera.look_at_from_position(CAM_HOME_POS, CAM_HOME_TARGET, Vector3.UP)   # ИЗМЕНЕНО 29.12.2026: из констант (камера ближе)
	# ИЗМЕНЕНО (23.12 18:35): на ПК окно широкое — подгоняем камеру, чтобы поле с волной не обрезалось сверху
	_fit_camera()
	get_viewport().size_changed.connect(_fit_camera)   # окно растянули/развернули — пересчитать
	# ИЗМЕНЕНО: звуковой менеджер — создаём и даём ссылку эффектам
	var sfx = SfxScript.new()
	sfx.process_mode = Node.PROCESS_MODE_ALWAYS  # звук играет и во время паузы (экран карт)
	add_child(sfx)
	Effects.sfx = sfx
	Music.mood("battle")                          # ИЗМЕНЕНО 26.12.2026, 15:08: вступление и музыка боя
	# ИЗМЕНЕНО 24.12, 21:30: фон боя — тихий ветер над мёртвым пригородом (тот же, что на базе), петлёй.
	var wind := AudioStreamPlayer.new()
	wind.stream = load("res://assets/sounds/real/t7_wind_loop.ogg")
	wind.volume_db = -22.0
	wind.bus = "SFX"
	add_child(wind)
	wind.finished.connect(wind.play)
	wind.play()
	# ИЗМЕНЕНО 28.12.2026, 19:00 (мигание эффектов): камера висит в 27 м над полем, а «ближняя граница» была 5 см.
	#   Буфер глубины делит расстояние от ближней до дальней границы неравномерно: почти вся точность — у самой камеры,
	#   а на поле (30–57 м) пятна и земля в 1–5 см друг от друга сливаются и мерцают. Даже при самом близком приближении ближе 4 м к камере ничего нет —
	#   ставим near = 4, far = 140: точность на поле вырастает примерно в 80 раз.
	camera.near = 4.0
	camera.far = 140.0
	map_id = Settings.current_map                  # ИЗМЕНЕНО (20:04): на какой карте играем
	Maps.build(self, map_id)                       # ИЗМЕНЕНО: окружение карты (было _build_field)
	_build_gate()
	# ИЗМЕНЕНО (решение Никиты 22.12, 00:12): вдоль стены — конвейер, подвозит боеприпасы к башням
	# ИЗМЕНЕНО 22.12, 08:05 (решение Никиты): КОНВЕЙЕРОВ НЕТ НИГДЕ — и в бою тоже (нелогично).
	# var wall_belt = WallBeltScript.new()
	# add_child(wall_belt)
	# wall_belt.setup(self)
	# ИЗМЕНЕНО (отзыв Никиты 22.12, 02:32 — FPS на телефоне): склеить неподвижное окружение карты
	# (деревья, камни, стена) — как в замке, см. castle/mesh_merge.gd. Через кадр — когда всё построено.
	call_deferred("_merge_static")
	_fit_wall_to_panel.call_deferred()   # ИЗМЕНЕНО 03:30: стену — вплотную над панелью XP/HP
	_build_ui()
	_on_gate_hp_changed(gate.hp, gate.max_hp)   # ИЗМЕНЕНО: показать HP стены с бонусом замка
	_build_reticle()     # ИЗМЕНЕНО: прицел для ручного управления
	# ИЗМЕНЕНО: экран карт и его сигналы
	card_screen = CardScreenScript.new()
	add_child(card_screen)
	card_screen.card_picked.connect(_on_card_picked)
	card_screen.reroll_pressed.connect(_on_reroll)
	card_screen.tower_picked.connect(_on_tower_picked)
	card_screen.pick_cancelled.connect(_show_cards)
	# ИЗМЕНЕНО: тултип при долгом нажатии на башню (список её улучшений)
	var tooltip = TooltipScript.new()
	tooltip.camera = camera
	tooltip.get_towers = _alive_towers
	tooltip.tower_names = HERO_NAMES
	tooltip.remove_tower = _remove_tower   # ИЗМЕНЕНО 29.12.2026: кнопка «Убрать» в окне башни
	add_child(tooltip)
	# ИЗМЕНЕНО (решение Никиты 23:49): кнопки DEV в игре больше нет (вернуть: Settings.DEV_MODE = true)
	if Settings.DEV_MODE:
		var dev = DevPanelScript.new()
		dev.game = self
		add_child(dev)
	Engine.time_scale = 1.0              # новый бой — обычная скорость
	Settings.apply_graphics(self)        # ИЗМЕНЕНО (23:49): разрешение 3D и тени — по настройке графики
	_spawn_heroes()
	_build_stakes()   # ИЗМЕНЕНО 24.12, 03:25: колья перед стеной
	# ИЗМЕНЕНО 24.12, 03:40: за стеной боя — наша база 1 в 1 (видно при отдалении)
	var base_behind = BattleBase.new()
	if Maps.DECOR:     # ИЗМЕНЕНО 28.12.2026: «база за стеной» (видна только при отдалении) выключена вместе с украшениями
		add_child(base_behind)
	get_tree().create_timer(1.0).timeout.connect(_shadow_diet)   # ИЗМЕНЕНО 27.12.2026, 23:55: см. _shadow_diet
	base_behind.z0 = GATE_POSITION.z + WALL_HALF_DEPTH + 2.2
	if Maps.DECOR:
		base_behind.build()
	else:
		base_behind.free()
	call_deferred("_prewarm")    # ИЗМЕНЕНО 28.12.2026: «прогрев» эффектов под занавесом (см. _prewarm)
	# ИЗМЕНЕНО 26.12, 02:40 (решение Никиты): героев на стене больше нет, в обычном бою — только турели. _squad остаётся null.
	#   Файл squad.gd с суперударами шести героев не удалён: он пригодится, когда остальные пойдут в вылазки.
	_build_boosters()
	_apply_base_buildings()   # ИЗМЕНЕНО 23.12, 23:55: бонусы новых зданий аванпоста (радио, склад вооружения)
	_refresh_xp_bar()
	# ИЗМЕНЕНО: название карты + сколько волн надо выстоять
	# ИЗМЕНЕНО 24.12, 05:05: число волн — от угрозы; при «Орде» — надпись и двойной горн
	MAP_WAVES = Profile.waves_for_threat()
	_threat_k = Profile.threat / 100.0
	_horde = Profile.is_horde()
	# ИЗМЕНЕНО 25.12, 01:40 (Никита: «не надо писать белым крупно, какая карта — это всё есть выше»):
	#   надпись «Мёртвый пригород / Продержись N волн» в центре убрана. Осталась только «ОРДА!» — это важное
	#   предупреждение. И сразу обновляем табличку волны: её создают раньше, чем узнаётся число волн
	#   (было «ВОЛНА 1 / 10», а волн на самом деле 8).
	if wave_label:
		wave_label.text = tr("WAVE %d / %d") % [maxi(wave, 1), MAP_WAVES]
	if _horde:
		if Curtain.busy:                 # ИЗМЕНЕНО 25.12, 18:00: горн и надпись — когда игрок уже видит бой
			await Curtain.opened
		_show_message(tr("HORDE!"), 3.0)
		Effects.play_sound("war_horn")
		# ИЗМЕНЕНО 26.12.2026, 12:35: второй гудок убран — настоящая сирена сама длится 4 с
	# ИЗМЕНЕНО 28.12.2026: новичку — напоминание, что патроны пока бесплатные (в панели у патронов «∞»)
	if Profile.ammo_free() and not _horde:
		if Curtain.busy:
			await Curtain.opened
		_show_message(tr("AMMO_FREE_HINT"), 3.5)


# ===============================================================
# 1–2. СТЕНА И ГЕРОИ
# ===============================================================
func _build_gate() -> void:
	gate = GateScript.new()
	gate.position = GATE_POSITION
	add_child(gate)
	gate.hp_changed.connect(_on_gate_hp_changed)
	gate.destroyed.connect(_on_gate_destroyed)
	gate.bumped.connect(_on_gate_bumped)          # ИЗМЕНЕНО 26.12.2026, 13:25: пыль и дрожь камеры вместо тряски стены
	# ИЗМЕНЕНО (20:44): Мастерская стен в замке — стена крепче (+100 HP за уровень)
	gate.regen_speed = 1.0 + Profile.steam_battle_bonus()   # ИЗМЕНЕНО (23:25): пар ускоряет ремонт стены
	gate.regen_hp = float(Profile.building_level("workshop"))   # ИЗМЕНЕНО 29.12.2026: Мастерская — +1 HP за 10 с за уровень
	var bonus: float = Profile.wall_hp_bonus()
	if bonus > 0.0:
		gate.max_hp += bonus
		gate.hp = gate.max_hp


# ИЗМЕНЕНО (новая функция): Z точки на окружности радиуса r для данного X.
# Центр окружности: (0, GATE_POSITION.z + ARC_R). Из уравнения окружности
#   x² + (z - центр)² = r²   →   z = центр - √(r² - x²)
# («минус» — потому что нам нужна часть окружности, обращённая к полю).
func _arc_z(x: float, r: float) -> float:
	var center_z := GATE_POSITION.z + ARC_R
	return center_z - sqrt(maxf(r * r - x * x, 0.0))


# ИЗМЕНЕНО (новая функция): где враг с координатой X упирается в стену.
func _enemy_stop_z(x: float) -> float:
	return _arc_z(x, ARC_R + WALL_HALF_DEPTH) - ENEMY_BODY


# Ставим 5 башен на стену — сразу, без участия игрока.
func _spawn_heroes() -> void:
	for i in HERO_X.size():
		roster.append({"kind": START_TEAM[i], "max_hp": 100.0, "hp": 0.0, "alive": false, "node": null})
		_build_hatch(i)                 # ИЗМЕНЕНО: створки-люк на каждом месте
		_add_crew(i, 0.2 + i * 0.25)    # ИЗМЕНЕНО (решение Никиты 22:26): котёл с маслом на ВСЕХ 5 местах
		if START_TEAM[i] != EMPTY:
			_spawn_tower(i, START_TEAM[i])
			_set_hatch_open(i, true, false)
	_refresh_hero_panel()
	# ИЗМЕНЕНО (22:26): люди на стене — ремонтники повреждённых башен и стражники с ружьями
	# ИЗМЕНЕНО (23.12 18:30): людей на стене (охрана и ремонтники) больше не ставим — Никита решил убрать.
	#   Почему просто не создаём узел: wall_people.gd сам ничего не делает, пока его не добавили в сцену,
	#   поэтому файл остаётся в проекте (на случай, если захотим вернуть), а в бою людей нет.
	#var people = WallPeopleScript.new()
	#people.world = self
	#add_child(people)


# ===============================================================
# ИЗМЕНЕНО (новый раздел): ЛЮКИ В СТЕНЕ. На каждом месте — две латунные створки.
# Пустое место: створки закрыты. Строим башню: створки разъезжаются, башня поднимается из стены.
# ===============================================================
var _hatches := {}   # номер места → [левая створка, правая створка]
var _crews := {}     # ИЗМЕНЕНО (22:16): номер места → человечек с котлом масла (oil_crew.gd)
const HATCH_OPEN_SHIFT := 0.75


func _build_hatch(i: int) -> void:
	var pos := Vector3(HERO_X[i], WALL_TOP + 0.03, _arc_z(HERO_X[i], ARC_R))
	# ИЗМЕНЕНО 22.12, 04:10 (Никита: «дверки и стена разного цвета — очень не нравится»).
	# Было: створки жёлтые латунные — пятна на сером камне. Стало: створки из ТОГО ЖЕ камня,
	# что и стена (цвет Stone из castle_wall.py), чуть темнее, + тёмная железная рамка люка
	# и две железные полосы на каждой створке — видно, что это люк, но он часть стены.
	var brass := StandardMaterial3D.new()          # имя оставлено, теперь это «стальная плита»
	# ИЗМЕНЕНО 23.12, 02:30 (Last Wall): верх стены — тёмный бетон, люки — листы ржавой стали
	# (та же текстура tex_metal_rust, что у балок стены, трипланарно — без UV).
	brass.albedo_texture = load("res://assets/textures/tex_metal_rust.png")
	brass.uv1_triplanar = true
	brass.uv1_world_triplanar = true
	brass.uv1_scale = Vector3.ONE / 1.5
	brass.albedo_color = Color(0.85, 0.85, 0.85)
	brass.roughness = 0.8
	var iron := TexLib.mat("iron")
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.07, 0.06)
	# Тёмная «шахта» под створками — видна, когда люк открыт
	var pit := MeshInstance3D.new()
	var pit_mesh := BoxMesh.new()
	pit_mesh.size = Vector3(1.5, 0.02, 1.5)
	pit.mesh = pit_mesh
	pit.material_override = dark
	pit.position = pos
	add_child(pit)
	# железная рамка вокруг люка (4 бруска) — неподвижная, створки уезжают под неё
	for k in 4:
		var bar := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		var along_x := k < 2
		bar_mesh.size = Vector3(1.66, 0.1, 0.1) if along_x else Vector3(0.1, 0.1, 1.66)
		bar.mesh = bar_mesh
		bar.material_override = iron
		var off := 0.8 * (-1.0 if k % 2 == 0 else 1.0)
		bar.position = pos + (Vector3(0, 0.05, off) if along_x else Vector3(off, 0.05, 0))
		add_child(bar)
	var doors: Array = []
	for side in [-1.0, 1.0]:
		var door := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.72, 0.08, 1.5)   # 0.72 + 0.72 < 1.5 → видна тёмная щель между створками
		door.mesh = box
		door.material_override = brass
		# ИЗМЕНЕНО 27.12.2026, 18:50 (Никита: «дверки раскрываются и уезжают В СТЕНУ, мы их не видим; крышки вверх — не нужно»).
		#   Створки снова РАЗЪЕЗЖАЮТСЯ, но теперь не по верху стены, а ВНУТРЬ неё: сначала чуть проседают под поверхность,
		#   потом уезжают в стороны — и их не видно. Остаётся тёмная шахта, из неё выезжает турель.
		#   «hinge» здесь — просто держатель створки, его и двигаем (имя оставлено, чтобы не трогать остальной код).
		var hinge := Node3D.new()
		hinge.position = pos + Vector3(0.75 * side, 0.04, 0)
		add_child(hinge)
		door.position = Vector3(-0.375 * side, 0, 0)
		# железные полосы поперёк створки — дети створки, поэтому едут вместе с ней
		for bz in [-0.45, 0.45]:
			var band := MeshInstance3D.new()
			var band_mesh := BoxMesh.new()
			band_mesh.size = Vector3(0.74, 0.03, 0.12)
			band.mesh = band_mesh
			band.material_override = iron
			band.position = Vector3(0, 0.05, bz)
			door.add_child(band)
		_toy_hatch_half(door, side)        # ИЗМЕНЕНО 27.12.2026: створка — половина рисунка люка ChatGPT
		hinge.add_child(door)
		doors.append(hinge)
	_hatches[i] = doors


# ИЗМЕНЕНО 27.12.2026, 22:50 (набросок игрушечной стены): створки люка покрываем картинкой люка от ChatGPT
#   (sheet_turret_hatch, вид сверху: круглый клёпаный люк). Левая створка — левая половина рисунка, правая — правая:
#   закрытый люк выглядит целой круглой крышкой, а при открытии половинки разъезжаются в стену.
#   Железные полосы старой створки прячем — на рисунке свои заклёпки. Работает, только если в gate.gd TOY_WALL = true.
static var _hatch_mats := {}

func _toy_hatch_half(door: MeshInstance3D, side: float) -> void:
	const SheetB = preload("res://scripts/castle/sheet_building.gd")
	if not GateScript.TOY_WALL or not SheetB.has_sheet("sheet_turret_hatch"):
		return
	for c in door.get_children():
		(c as Node3D).visible = false
	if not _hatch_mats.has(side):
		SheetB._load_dims()
		var r: Array = SheetB._dims["sheet_turret_hatch"].rects[3]     # вид сверху в атласе
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/models/sheets/sheet_turret_hatch.png")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		var half: float = r[2] / 2.0
		m.uv1_scale = Vector3(half, r[3], 1)
		m.uv1_offset = Vector3(r[0] + (0.0 if side < 0.0 else half), r[1], 0)
		_hatch_mats[side] = m
	var top := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.75, 1.5)
	top.mesh = q
	top.material_override = _hatch_mats[side]
	top.rotation.x = -PI / 2.0                                  # квад по умолчанию стоит — кладём его на створку
	top.position = Vector3(0, 0.045, 0)
	door.add_child(top)


# ===============================================================
# ИЗМЕНЕНО (18.12 вечер): ТЯЖЁЛЫЙ ВЫЕЗД БАШНИ ИЗ СТЕНЫ (~3 секунды, звук build.wav под эти тайминги)
#   0.0 – 1.0  створки вздрагивают и медленно разъезжаются, из шахты валит пар
#   1.0 – 2.9  башня поднимается 4 рывками по 0.6 м: подъём → «клац» храповика (встряска + пар)
#   2.9 – 3.1  чуть перелетает вверх и С ГРОХОТОМ садится: тряска камеры, кольцо пара
# Пока башня едет, она не стреляет (set_physics_process(false)).
# ===============================================================
const RISE_DEPTH := 2.4      # на сколько метров башня спрятана в стене
const BARREL_STOWED := 1.2   # ИЗМЕНЕНО 05:00: ствол при выезде поднят вверх (~70°)
const RISE_STEPS := 4
const RISE_STEP_TIME := 0.35
const RISE_PAUSE := 0.12
const DOORS_TIME := 1.0


func _rise_tower(hero: Node3D, i: int, delay: float) -> void:
	hero.scale = Vector3.ONE * HERO_SCALE
	hero.position.y = WALL_TOP - RISE_DEPTH
	hero.set_physics_process(false)
	# ИЗМЕНЕНО 22.12, 05:00 (идея Никиты): башня выезжает из шахты со стволом, ПОДНЯТЫМ ВВЕРХ
	# (в узкой шахте ствол «сложен» вертикально), а после посадки опускает его в боевое положение.
	# Зенитка — исключение: её стволы и так всегда смотрят в небо.
	# rotation.x головы: + = ствол вверх (так же работает отдача в hero.gd).
	var head: Node3D = hero.get("_head")
	if head and hero.get("kind") != HeroScript.Kind.FLAK:
		head.rotation.x = BARREL_STOWED
	var top := _slot_position(i) + Vector3(0, 0.3, 0)
	Effects.puff(self, top, Vector3.UP, Color(0.9, 0.9, 0.92), 10, 0.3, 1.4)   # пар из шахты
	var tween := hero.create_tween()
	tween.tween_interval(DOORS_TIME + delay)
	var step := RISE_DEPTH / RISE_STEPS
	for n in RISE_STEPS:
		var y := WALL_TOP - RISE_DEPTH + step * (n + 1)
		tween.tween_property(hero, "position:y", y, RISE_STEP_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_callback(_rise_clunk.bind(hero, top))
		tween.tween_interval(RISE_PAUSE)
	# Финал: перелёт вверх на 10 см и тяжёлая посадка
	tween.tween_property(hero, "position:y", WALL_TOP + 0.1, 0.12).set_ease(Tween.EASE_OUT)
	tween.tween_property(hero, "position:y", WALL_TOP, 0.08).set_ease(Tween.EASE_IN)
	tween.tween_callback(_rise_landed.bind(hero, top))


# «Клац» храповика между рывками: башня вздрагивает вбок, вылетает клуб пара
func _rise_clunk(hero: Node3D, top: Vector3) -> void:
	var base_x := hero.position.x
	var shake := hero.create_tween()
	shake.tween_property(hero, "position:x", base_x + 0.05, 0.03)
	shake.tween_property(hero, "position:x", base_x - 0.04, 0.03)
	shake.tween_property(hero, "position:x", base_x, 0.04)
	Effects.puff(self, top, Vector3.UP, Color(0.92, 0.92, 0.95), 4, 0.2, 0.8)


# Посадка: кольцо пара вокруг, тряска камеры, башня начинает работать
func _rise_landed(hero: Node3D, top: Vector3) -> void:
	for a in 8:
		var dir := Vector3(cos(a * TAU / 8), 0.15, sin(a * TAU / 8))
		Effects.puff(self, top, dir, Color(0.93, 0.93, 0.96), 2, 0.22, 0.9)
	_shake_camera(0.18, 0.35)
	if not is_instance_valid(hero):
		return
	var head: Node3D = hero.get("_head")
	if head and absf(head.rotation.x) > 0.01:
		# ИЗМЕНЕНО 05:00: ствол опускается — сначала пауза (механизм «отщёлкнулся»), потом плавно вниз
		# с лёгким перелётом (TRANS_BACK — чуть ниже и назад, как тяжёлый ствол на пружине),
		# клуб пара из механизма; стрелять начинает только когда ствол опустился.
		var tw := hero.create_tween()
		tw.tween_interval(0.2)
		tw.tween_callback(func(): Effects.puff(self, head.global_position, Vector3.UP, Color(0.93, 0.93, 0.96), 3, 0.15, 0.7))
		tw.tween_property(head, "rotation:x", 0.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func(): hero.set_physics_process(true))
	else:
		hero.set_physics_process(true)


# ИЗМЕНЕНО (новая функция): ТРЯСКА КАМЕРЫ. У Camera3D есть h_offset / v_offset — сдвиг картинки
# без поворота камеры. Несколько случайных сдвигов подряд, каждый слабее, в конце — ноль.
func _shake_camera(strength: float, time: float) -> void:
	var tween := create_tween()
	var steps := 6
	for n in steps:
		var power := strength * (1.0 - float(n) / steps)
		tween.tween_property(camera, "h_offset", randf_range(-power, power), time / steps)
		tween.parallel().tween_property(camera, "v_offset", _cam_v_base + randf_range(-power, power), time / steps)
	tween.tween_property(camera, "h_offset", 0.0, 0.05)
	tween.parallel().tween_property(camera, "v_offset", _cam_v_base, 0.05)   # ИЗМЕНЕНО: возвращаемся к базе, не к 0


# Открыть/закрыть створки: каждая уезжает в свою сторону на HATCH_OPEN_SHIFT
# ИЗМЕНЕНО: time — за сколько секунд разъезжаются; heavy = перед открытием створки «вздрагивают»
# (механизм срывает заклинившие засовы) — так открытие выглядит тяжёлым.
func _set_hatch_open(i: int, open: bool, animate: bool = true, time: float = 0.3, heavy: bool = false) -> void:
	var doors: Array = _hatches[i]
	# ИЗМЕНЕНО 27.12.2026, 18:50: створки уходят ВНУТРЬ стены. Открыть = просесть на 0.2 м (под поверхность стены)
	#   и уехать в сторону на 0.8 м. Закрыть — обратно: выехать из стены и подняться на место.
	#   Запоминаем закрытое положение в мета-данных, чтобы всегда возвращаться точно туда же.
	for k in doors.size():
		var hinge: Node3D = doors[k]
		var side := -1.0 if k == 0 else 1.0
		if not hinge.has_meta("closed_pos"):
			hinge.set_meta("closed_pos", hinge.position)
		hinge.rotation = Vector3.ZERO
		var closed: Vector3 = hinge.get_meta("closed_pos")
		var sunk := closed + Vector3(0, -0.2, 0)
		var hidden := sunk + Vector3(0.8 * side, 0, 0)
		if not animate:
			hinge.position = hidden if open else closed
			continue
		var tween := hinge.create_tween()
		if open:
			if heavy:
				for n in 3:                                    # заело: створку дёргает 3 раза, потом она поддаётся
					tween.tween_property(hinge, "position:x", closed.x + 0.04 * side, 0.035)
					tween.tween_property(hinge, "position:x", closed.x, 0.035)
			tween.tween_property(hinge, "position", sunk, time * 0.3).set_trans(Tween.TRANS_SINE)
			tween.tween_property(hinge, "position", hidden, time * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		else:
			tween.tween_property(hinge, "position", sunk, time * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(hinge, "position", closed, time * 0.3).set_trans(Tween.TRANS_SINE)


# ИЗМЕНЕНО (вынесено в отдельную функцию): поставить башню типа kind на место i.
# Нужна и при старте, и при ЗАМЕНЕ башни картой.
# rise = true — башня ВЫЕЗЖАЕТ из стены (при постройке картой), иначе просто появляется.
func _spawn_tower(i: int, kind: int, delay: float = 0.0, rise: bool = false) -> void:
	var hero = HeroScript.new()
	hero.kind = kind
	hero.max_hp = 100.0
	hero.hp = 100.0
	hero.world = self
	hero.is_main = (i == MAIN_SLOT)  # ИЗМЕНЕНО: главной пушкой можно управлять пальцем
	hero.damage_mult += Profile.tower_damage_bonus()   # ИЗМЕНЕНО (20:44): Патронный завод в замке
	hero.range_mult += Profile.searchlight_range()     # ИЗМЕНЕНО 23.12, 23:55: Прожекторная мачта — дальше стреляют
	# ИЗМЕНЕНО (решение Никиты 21.12, 23:25): ДАВЛЕНИЕ ПАРА из замка — автоматика стены работает
	# быстрее: до +10% скорострельности и скорости самопочинки при 100% давления
	hero.rate_mult += Profile.steam_battle_bonus()
	hero.regen_speed = 1.0 + Profile.steam_battle_bonus()
	# ИЗМЕНЕНО: ускорение главной пушки ×1.5 убрано — она стреляет раз в 3 сек (hero.gd)
	# Позиция по дуге (середина толщины стены, радиус ARC_R)
	hero.position = Vector3(HERO_X[i], WALL_TOP, _arc_z(HERO_X[i], ARC_R))
	add_child(hero)
	# bind(i) — передаём номер места в обработчик, чтобы знать, чья полоска HP
	hero.hp_changed.connect(_on_hero_hp_changed.bind(i))
	hero.died.connect(_on_hero_died.bind(i))
	roster[i] = {"kind": kind, "max_hp": 100.0, "hp": 100.0, "alive": true, "node": hero}
	# Новая башня сразу получает все улучшения своего ТИПА (без анимации)
	for card_id in type_upgrades.get(kind, []):
		hero.apply_card(card_id, false)
	hero.global_rate_mult = global_rate_mult * (2.0 if overdrive_timer > 0.0 else 1.0)
	if _squad:
		hero.global_rate_mult *= _squad.tower_bonus(HERO_X[i])   # ИЗМЕНЕНО 26.12, 00:50: построена рядом с Саржем
	hero.armor_mult = armor_mult

	# ИЗМЕНЕНО (22:26): котлы теперь стоят на всех 5 местах с начала боя (см. _spawn_heroes),
	# поэтому здесь человечка больше не добавляем.
	hero.regenerated.connect(_on_hero_regenerated)   # ИЗМЕНЕНО (22:26): «+1» при починке
	if rise:
		_rise_tower(hero, i, delay)
		return
	# «Сочное» появление: башня выпрыгивает на стену с отскоком
	hero.scale = Vector3(0.01, 0.01, 0.01)
	var tween := hero.create_tween()
	tween.tween_interval(delay)
	tween.tween_property(hero, "scale", Vector3.ONE * HERO_SCALE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ИЗМЕНЕНО (22:16, новая функция): поставить человечка с котлом у башни на месте i
func _add_crew(i: int, delay: float) -> void:
	_remove_crew(i)
	var crew = OilCrewScript.new()
	crew.world = self
	crew.slot_x = HERO_X[i]
	crew.slot_index = i                               # ИЗМЕНЕНО 24.12, 01:15: разрядник знает «свою» башню
	crew.ground_z = _enemy_stop_z(HERO_X[i])          # сюда, к подножию стены, падает масло
	crew.position = _slot_position(i)
	add_child(crew)
	crew.climb_in(delay)
	_crews[i] = crew


# ИЗМЕНЕНО (22:26): башня чинится сама: +1 HP → зелёное «+1» над ней и звук молотка
func _on_hero_regenerated(hero) -> void:
	# ИЗМЕНЕНО (23:40): цифра меньше и без звука — игрок и так видит
	Effects.float_text(self, hero.global_position + Vector3(0.7, 2.0, 0), "+1", Color(0.4, 1.0, 0.45), 44)


# Башня разрушена/заменена — человечек уходит
func _remove_crew(i: int) -> void:
	var crew = _crews.get(i)
	if is_instance_valid(crew):
		crew.leave()
	_crews.erase(i)


# ИЗМЕНЕНО (новая функция): ЗАМЕНА башни на месте i (карта «Build: …»).
# Старая башня (если жива) разлетается латунью, на её месте строится новая с полным HP.
func _replace_slot(i: int, kind: int) -> void:
	var old = roster[i].node
	if is_instance_valid(old):
		old.remove_from_group("heroes")
		Effects.burst(self, old.global_position + Vector3(0, 1.2, 0), Color(0.85, 0.65, 0.25), 24)
		old.queue_free()
	# ИЗМЕНЕНО: створки разъезжаются → башня выезжает из стены + звук механизма
	_set_hatch_open(i, true, true, 0.8, true)   # ИЗМЕНЕНО: медленно и тяжело
	_spawn_tower(i, kind, 0.0, true)
	Effects.play_sound("build")
	_show_message(tr("%s built!") % tr(HERO_NAMES[kind]), 1.5)
	_refresh_hero_panel()


# ИЗМЕНЕНО: состояние 4 мест для правил установки/замены (cards.gd → build_spots). Пустое = alive false.
func _gun_slots() -> Array:
	var slots: Array = []
	for i in GUN_SLOTS:
		var data: Dictionary = roster[i]
		var lvl: int = data.node.level if data.alive and is_instance_valid(data.node) else 1
		slots.append({"kind": data.kind, "alive": data.alive, "level": lvl})
	return slots


func _on_hero_hp_changed(hero, index: int) -> void:
	roster[index].hp = hero.hp
	_refresh_hero_panel()


# УБРАТЬ БАШНЮ (ИЗМЕНЕНО 29.12.2026, новая функция): башня уходит, люк закрывается, гнездо — пустое (EMPTY).
#   Ничего не возвращаем (Никита: «не продать, а убрать для перестройки»). Главную башню убрать нельзя.
func _remove_tower(tower) -> void:
	if not is_instance_valid(tower) or tower.is_main:
		return
	for i in roster.size():
		if roster[i].node == tower:
			tower.remove_from_group("heroes")
			Effects.burst(self, tower.global_position + Vector3(0, 1.2, 0), Color(0.6, 0.6, 0.6), 18)
			Effects.play_sound("build")
			tower.queue_free()
			roster[i] = {"kind": EMPTY, "max_hp": 100.0, "hp": 0.0, "alive": false, "node": null}
			get_tree().create_timer(0.3).timeout.connect(_set_hatch_open.bind(i, false))
			_refresh_hero_panel()
			_show_message(tr("Turret removed — the slot is free"), 1.5)
			return


func _on_hero_died(_hero, index: int) -> void:
	var data := roster[index]
	data.alive = false
	data.hp = 0.0
	data.node = null
	# ИЗМЕНЕНО (22:26): котёл остаётся и без башни — человечек не уходит
	# ИЗМЕНЕНО: башня разрушена → люк закрывается (место снова пустое, можно строить)
	get_tree().create_timer(0.5).timeout.connect(_set_hatch_open.bind(index, false))
	_refresh_hero_panel()
	_show_message(tr("%s destroyed!") % tr(HERO_NAMES[data.kind]), 1.5)


# ===============================================================
# 3. ВОЛНЫ
# ===============================================================
func _physics_process(delta: float) -> void:
	if game_over:
		return

	# ИЗМЕНЕНО: таймеры бонусов
	_tick_bonuses(delta)
	# ИЗМЕНЕНО 26.12.2026, 12:35: зомби подают голос — чем их больше, тем чаще (раз в 1.2–5 с)
	_groan_t -= delta
	if _groan_t <= 0.0:
		var crowd := get_tree().get_nodes_in_group("enemies").size()
		_groan_t = randf_range(3.0, 5.0) - minf(crowd * 0.12, 2.2)
		if crowd > 0:
			Effects.play_sound("groan" if randf() < 0.85 else "run_scream")
	_stakes_tick(delta)   # ИЗМЕНЕНО 24.12, 03:25: колья ранят тех, кто прижался к стене

	# ИЗМЕНЕНО: «Перегрузка котлов» — стена теряет 1 HP в секунду (без тряски)
	if overload:
		_overload_tick += delta
		if _overload_tick >= 1.0:
			_overload_tick -= 1.0
			gate.take_damage(5.0, false)   # ИЗМЕНЕНО: 5 HP/с (стена теперь 1000 HP, было 1 из 200)

	if not wave_active:
		between_timer -= delta
		if between_timer <= 0.0:
			_start_wave()
		return

	# Выпускаем врагов по одному с интервалом
	if to_spawn > 0:
		spawn_timer -= delta
		if spawn_timer <= 0.0:
			spawn_timer = 0.7 if wave <= 3 else 0.47   # ИЗМЕНЕНО 27.12.2026: толпа в 1.5 раза больше — выходят чаще, волна не растягивается
			_spawn_enemy()
			to_spawn -= 1
	# Все выпущены и все погибли → волна отбита
	elif get_tree().get_nodes_in_group("enemies").is_empty():
		wave_active = false
		xp_mult = 1.0  # ИЗМЕНЕНО: «Scholar» действует до конца волны
		between_timer = 5.0
		if wave >= MAP_WAVES:
			_on_map_complete()   # ИЗМЕНЕНО: 10 волн отбито — карта пройдена
			return
		_juice_wave_cleared()   # ИЗМЕНЕНО 25.12, 11:40: вместо простого сообщения — замедление + большая надпись
		# ИЗМЕНЕНО 23.12, 23:55: МЕДПУНКТ — после отбитой волны стена чинится на 5% × уровень от полного HP
		var heal_frac: float = Profile.hospital_heal()
		if heal_frac > 0.0 and gate.hp < gate.max_hp:
			var amount: float = minf(gate.max_hp * heal_frac, gate.max_hp - gate.hp)
			gate.heal(amount)
			get_tree().create_timer(1.2).timeout.connect(func(): _show_message(tr("Wall repaired +%d HP") % roundi(amount), 1.8))
		# TODO (следующий шаг): здесь будет экран «3 карты на выбор»


# ИЗМЕНЕНО (новая функция): отсчёт бонусов + строка статуса наверху экрана
func _tick_bonuses(delta: float) -> void:
	if overdrive_timer > 0.0:
		overdrive_timer -= delta
		if overdrive_timer <= 0.0:
			_push_castle_mods()  # закончился — вернуть обычную скорострельность
	if shield_timer > 0.0:
		shield_timer -= delta
		if shield_timer <= 0.0:
			gate.set_shield(god_mode)   # ИЗМЕНЕНО: в режиме бога щит остаётся
	if fog_timer > 0.0:
		fog_timer -= delta
		if fog_timer <= 0.0:
			_set_fog(false)
	var parts: Array[String] = []
	if overdrive_timer > 0.0:
		parts.append(tr("Overdrive %ds") % ceili(overdrive_timer))
	if shield_timer > 0.0:
		parts.append(tr("Shield %ds") % ceili(shield_timer))
	if xp_mult > 1.0:
		parts.append(tr("XP x1.5"))
	if fog_timer > 0.0:
		parts.append(tr("Fog %ds") % ceili(fog_timer))
	if god_mode:
		parts.append(tr("GOD"))
	# ИЗМЕНЕНО (23:25): пока волна не началась — напоминание, что даёт давление пара из замка
	if not wave_active and Profile.steam_battle_bonus() > 0.0:
		parts.append(tr("Power %d%%: towers +%d%%") % [roundi(Profile.steam_pressure()), roundi(Profile.steam_battle_bonus() * 100.0)])
	status_label.text = "   ".join(parts)


func _start_wave() -> void:
	wave += 1
	# ИЗМЕНЕНО: 8, 9, 10, 11, 12, 13, 14, 16, 17, 19… (+10% за волну, округляем)
	# ИЗМЕНЕНО 27.12.2026, 15:20 (Никита: «сложность +50 %; медленных зомби — огромная толпа»): в волне на 50 % больше зомби.
	#   Сложность растёт за счёт ТОЛПЫ, а не «губок»: основная масса теперь медленные заражённые (см. _pick_enemy_kind).
	to_spawn = roundi(WAVE_BASE_COUNT * pow(WAVE_COUNT_GROWTH, wave - 1) * 1.5)
	# ИЗМЕНЕНО 29.12.2026 (Никита: «на 30 % увеличиваешь количество медленных зомби»): медленных (заражённых) обычно ~3/4
	#   волны. Добавляем сверху 30 % от их числа — и эти добавленные выходят ТОЧНО медленными (_slow_bonus в _pick_enemy_kind).
	_slow_bonus = roundi(to_spawn * 0.75 * 0.3)
	# ИЗМЕНЕНО 29.12.2026 (Никита: «бегущих на 20 % больше»): бегунов обычно ~1/4 волны — сверху ещё 20 % от их числа
	_fast_bonus = roundi(to_spawn * 0.25 * 0.2)
	to_spawn += _slow_bonus + _fast_bonus
	wave_total = to_spawn   # ИЗМЕНЕНО: запоминаем размер волны (голем выходит в середине)
	spawn_timer = 0.0
	wave_active = true
	wave_label.text = tr("WAVE %d / %d") % [wave, MAP_WAVES]   # ИЗМЕНЕНО: «ВОЛНА 3 / 10»
	# ИЗМЕНЕНО 29.12.2026: панель больше НЕ «добивается» с каждой волной — иначе в бою она другая, чем на базе
	#   (Никита: «один HUD постоянно»). Следы зависят только от угрозы — как на базе.
	_show_message(tr("Wave %d") % wave, 1.5)
	# ИЗМЕНЕНО (решение Никиты 23:45): трубят боевые горны — «та-да-а-ам», началась атака.
	# Первые враги выходят после горна (spawn_timer > 0 = задержка до первого врага).
	# ИЗМЕНЕНО 27.12.2026 (Никита: «начало боя и начало волны — один и тот же звук, дубликат»): сирена только на
	#   1-й волне и на последней; если в начале боя уже выла сирена «Орда!» — на 1-й волне её не повторяем.
	if (wave == 1 and not _horde) or wave == MAP_WAVES:
		Effects.play_sound("war_horn")
	else:
		Effects.play_sound("ui_pop")                        # короткий негромкий сигнал вместо 4-секундной сирены
	spawn_timer = HORN_DELAY


# ИЗМЕНЕНО (18.12 вечер): СОСТАВ ВОЛНЫ — кого выпустить следующим.
#   Каждая 5-я волна: один каменный ГОЛЕМ (мини-босс) — выходит в середине волны.
#   С 3-й волны: 12% шанс ЦИКЛОПА.
#   С 3-й волны: 18% шанс ГАРПИИ (летает — бьёт только пулемёт! Клюнет стену 5 раз и улетит).
#   Остальные — гоблины.
func _pick_enemy_kind() -> String:
	var spawned := wave_total - to_spawn          # сколько уже вышло в этой волне
	# ИЗМЕНЕНО 24.12, 05:05: ОРДА — последним в последней волне выходит БОСС (усиленный голем, см. _spawn_enemy)
	if _horde and wave == MAP_WAVES and to_spawn == 1:
		return "boss"
	if wave % 5 == 0 and spawned == wave_total / 2:
		return "golem"
	# ИЗМЕНЕНО 24.12, 01:10: при угрозе выше 50 % сильные виды появляются на волну раньше,
	#   а все шансы ниже умножаются на «strong» (до ×1.6 при 100 %). Шанс гоблина соответственно падает.
	var roll := randf()
	var early := 1 if _threat_k >= 0.5 else 0
	var strong := 1.0 + 0.6 * _threat_k
	if wave >= 3 - early and roll < 0.12 * strong:
		return "cyclops"
	if wave >= 3 - early and roll < 0.30 * strong:
		return "harpy"
	# ИЗМЕНЕНО (23:40): орки — со 2-й волны (20%), катапульты — с 4-й (по одной редко, 6%)
	# ИЗМЕНЕНО (23:46): требушет — с 6-й волны, один за волну, в начале волны
	if wave >= 6 and spawned == 2:
		return "trebuchet"
	if wave >= 4 - early and roll < 0.36 * strong:
		return "catapult"
	# ИЗМЕНЕНО 27.12.2026, 15:20 (Никита): основа волны — МЕДЛЕННЫЕ заражённые «руки вперёд» (orc), их огромная толпа;
	#   быстрые бегуны (goblin) — примерно каждый четвёртый, а в 1-й волне — каждый третий (чтобы было кого ловить).
	if _slow_bonus > 0 and randf() < float(_slow_bonus) / maxf(to_spawn, 1.0):   # ИЗМЕНЕНО 29.12.2026: добавленные медленные
		_slow_bonus -= 1
		return "orc"
	if _fast_bonus > 0 and randf() < float(_fast_bonus) / maxf(to_spawn, 1.0):   # ИЗМЕНЕНО 29.12.2026: добавленные бегуны
		_fast_bonus -= 1
		return "goblin"
	if roll > (0.67 if wave == 1 else 0.75):
		return "goblin"
	return "orc"


# ИЗМЕНЕНО 28.12.2026, 23:10: ОТКУДА ВЫХОДИТ ЗОМБИ. Возвращает {pos: Vector3 — где появиться, target_x: float — куда к стене}.
#   • Пригород (есть дома): 40 % — из двери; 25 % — вылезает из окна (появляется на высоте окна и спрыгивает —
#     enemy.gd сам опускает его на землю); 25 % — выходит из-за дома (сбоку от задней стены и обходит дом); 10 % — из проулков.
#   • Карьер: из шахты и боковых пещер (Blockers.DOORS), с небольшим разбросом у проёма, и расходится веером.
#   • Снег: из-за деревьев — точка за стволом (дальше от стены), и выходит в свою сторону.
#   • Болото (туман): в случайном месте по всей ширине дальнего края — туман выпускает их где угодно.
#   Стрелки издалека (плевун, раздутый) идут к дороге: им нужен открытый обзор на стену.
func _spawn_point(kind: String) -> Dictionary:
	var B = Maps.Blockers
	var pos := Vector3(randf_range(-14.0, 14.0), 0, SPAWN_Z + randf_range(0.0, 3.0))
	var roll := randf()
	var spawn: String = Maps.MAPS[map_id].spawn
	if spawn == "cave" and not B.DOORS.is_empty():
		var d: Vector2 = B.DOORS[randi() % B.DOORS.size()]
		pos = Vector3(d.x + randf_range(-1.2, 1.2), 0, d.y + randf_range(0.0, 1.5))
	elif not B.HOUSES.is_empty() and roll < 0.9:
		var h: Dictionary = B.HOUSES[randi() % B.HOUSES.size()]
		var c: Vector2 = h.c
		var hx: float = h.half.x
		var hz: float = h.half.y
		if roll < 0.4 and not B.DOORS.is_empty():
			var door: Vector2 = B.DOORS[randi() % B.DOORS.size()]
			pos = Vector3(door.x + randf_range(-0.4, 0.4), 0, door.y)
		elif roll < 0.65:
			pos = Vector3(c.x + randf_range(-hx * 0.6, hx * 0.6), 1.6, c.y + hz + 0.4)   # из окна на стороне к полю, со спрыгом
		else:
			var side := 1.0 if randf() < 0.5 else -1.0
			pos = Vector3(c.x + side * (hx + 0.9), 0, c.y - hz * randf_range(0.2, 0.9))   # из-за угла дома
	elif spawn != "cave" and not B.TREES.is_empty() and map_id == "snow":
		var t: Vector2 = B.TREES[randi() % B.TREES.size()]
		pos = Vector3(t.x + randf_range(-0.8, 0.8), 0, t.y - randf_range(1.0, 1.8))     # за стволом (дальше от стены)
	# не появляться внутри дома, машины или камня
	for k in 6:
		var push: Vector2 = B.push_out(Vector2(pos.x, pos.z), 0.7)
		if push == Vector2.ZERO:
			break
		pos.x += push.x
		pos.z += push.y
	pos.x = clampf(pos.x, -11.5, 11.5)   # ИЗМЕНЕНО 29.12.2026: было ±16 — зомби выходили за край поля, туда, где их не видно и не достать
	# куда идти: своя точка у стены — от места выхода плюс случайный уход в сторону (толпа идёт широким фронтом)
	var tx := clampf(pos.x * 0.55 + randf_range(-5.5, 5.5), -10.5, 10.5)
	if kind in ["catapult", "trebuchet"]:
		tx = randf_range(-2.8, 2.8)
	return {"pos": pos, "target_x": tx}


func _spawn_enemy(kind: String = "") -> void:
	if kind == "":
		kind = _pick_enemy_kind()
	var is_boss := kind == "boss"                 # ИЗМЕНЕНО 24.12, 05:05: босс орды = голем ×4 HP, крупнее
	if is_boss:
		kind = "golem"
	var stats: Dictionary = EnemyScript.TYPES[kind]
	var enemy = EnemyScript.new()
	enemy.kind = kind
	# ИЗМЕНЕНО 29.12.2026 (Никита: «каждый вейв медленные на 20 % сильнее, остальные — на 10 %»). Было: HP от волны не рос.
	var growth := SLOW_HP_GROWTH if kind == "orc" else OTHER_HP_GROWTH
	enemy.max_hp = ENEMY_BASE_HP * pow(growth, wave - 1) * stats.hp
	enemy.max_hp *= 1.2                     # ИЗМЕНЕНО 26.12.2026, 13:25 (Никита): все зомби на 20 % крепче
	enemy.max_hp *= 1.0 + 0.6 * _threat_k   # ИЗМЕНЕНО 24.12, 01:10: угроза — зомби крепче (до +60 %)
	# ИЗМЕНЕНО 29.12.2026 (Никита: «усиление всех зомби — с уровнем игрока»): +5 % HP и урона за каждый уровень после первого
	#   (уровень 5 → +20 %, уровень 11 → +50 %). Игрок растёт — растут и зомби, бой не становится лёгким.
	var lvl_k := 1.0 + PLAYER_LEVEL_STEP * maxf(Profile.global_level - 1, 0)
	enemy.max_hp *= lvl_k
	if stats.flying:
		enemy.max_hp *= 1.2   # ИЗМЕНЕНО 29.12.2026 (Никита: «воздуху добавь 20 % HP»): летающие крепче — пулемёт их теперь достаёт
	enemy.hp = enemy.max_hp
	# ИЗМЕНЕНО (отзыв Никиты с телефона, 22.12, 02:22): монстры шли слишком быстро — все медленнее на 35%
	enemy.speed = stats.speed * ENEMY_SPEED_MULT * ZOMBIE_TEST_SLOW   # ИЗМЕНЕНО 28.12.2026: × 0.7 на время теста
	enemy.gate_damage = stats.damage * (1.0 + 0.3 * _threat_k)   # ИЗМЕНЕНО 24.12, 01:10: и бьют сильнее (до +30 %)
	enemy.gate_damage *= lvl_k   # ИЗМЕНЕНО 29.12.2026: и бьют сильнее с уровнем игрока
	enemy.gate = gate
	enemy.world = self
	# ИЗМЕНЕНО 28.12.2026, 23:10 (Никита: «зомби выходят из дома, вылезают из окон, выходят из-за дома; из шахты — в разные
	#   стороны, их много; из тумана — в разных местах; на снегу — из-за деревьев; не только по центру, а везде, обходя предметы»).
	#   Откуда выйти, решает _spawn_point (своё правило на каждую карту). Куда идти — target_x: своя точка у стены,
	#   разная у каждого, поэтому толпа идёт широким фронтом, а не одной колонной по дороге. Обходят машины и дома
	#   сами (enemy.gd → Blockers.steer).
	var sp: Dictionary = _spawn_point(kind)
	enemy.position = sp.pos
	var x: float = sp.target_x
	enemy.target_x = x
	var map: Dictionary = Maps.MAPS[map_id]
	enemy.terrain_mult = map.slow    # ИЗМЕНЕНО: снег замедляет (0.8)
	enemy.stop_z = _enemy_stop_z(x)  # ИЗМЕНЕНО: у дуги точка остановки зависит от X
	if kind in ["cyclops", "golem"]:
		enemy.stop_z -= 0.8          # крупные — шире, упираются в стену раньше
	if kind == "cyclops":
		# ИЗМЕНЕНО 22.12, 04:00 (идея Никиты): циклоп не подходит вплотную — встаёт в нескольких
		# метрах и кидает камни. Масло со стены его там не достаёт, зато башни бьют спокойно.
		enemy.stop_z -= CYCLOPS_THROW_DIST
	if kind == "golem":
		_show_message(tr("A stone golem is coming!"), 2.0)
	enemy.slow_mult = 0.5 if fog_timer > 0.0 else 1.0
	if is_boss:
		enemy.max_hp *= 4.0
		enemy.hp = enemy.max_hp
		enemy.gate_damage *= 1.5
		enemy.scale = Vector3.ONE * 1.35
		_show_message(tr("The horde leader is coming!"), 2.5)
	add_child(enemy)
	# ИЗМЕНЕНО 29.12.2026: БРОНЯ — щитки над головой (enemy.gd → set_armor). Бронированные появляются с 3-й волны:
	#   шанс растёт на 6 % за волну (до 40 %), щитков тем больше, чем дальше бой (2 → 5). Не носят броню: летуны, боссы-машины.
	if kind in ARMORABLE and wave >= 3 and randf() < minf(0.06 * (wave - 2), 0.4):
		enemy.set_armor(clampi(2 + (wave - 3) / 3 + randi_range(0, 1), 2, 5))
	enemy.died.connect(_on_enemy_died)
	if not _seen_kinds.has(kind):                  # ИЗМЕНЕНО 24.12, 02:15: первый раз за бой — карточка «Новый враг»
		_seen_kinds[kind] = true
		_announce_enemy(kind)  # ИЗМЕНЕНО: за убийство — опыт
		Profile.mark_seen(kind)   # ИЗМЕНЕНО 25.12, 02:35: бестиарий в лаборатории


# ===============================================================
# ОПЫТ (XP) И УРОВНИ — ИЗМЕНЕНО (новый раздел)
# ===============================================================
func _on_enemy_died(enemy) -> void:
	if _squad:
		_squad.on_kill()                          # ИЗМЕНЕНО 26.12, 00:50: убийства заряжают суперудары
	_kills += 1                                   # ИЗМЕНЕНО 24.12, 05:05: для угрозы
	_add_xp(_kill_xp() * enemy.xp_mult)   # ИЗМЕНЕНО: циклоп ×4, голем ×10
	_juice_kill(enemy)                    # ИЗМЕНЕНО 25.12, 11:40: шарики опыта + серия
	# ИЗМЕНЕНО (решение Никиты 21.12, 23:35): СЛЕДЫ БОЯ на земле — где погиб враг:
	#   орк, гоблин, циклоп → лужа тёмно-зелёной крови; голем → воронка из обломков;
	#   катапульта/требушет → воронка + копоть. Гарпия падает где-то — крови нет (она в воздухе).
	var p: Vector3 = enemy.global_position
	p.y = 0.0
	# ИЗМЕНЕНО 28.12.2026 (Никита: «патроны получаем только с армейских зомби»): бронированный зомби-солдат
	#   (golem) роняет 1–3 патрона — сразу в запас, турели могут стрелять ими в этом же бою. Остальные — нет.
	if enemy.kind == "golem":
		var n := randi_range(1, 3)
		Profile.resources.stone += n
		_ammo_found += n
		Effects.float_text(self, enemy.global_position + Vector3(0, 2.4, 0), "+%d %s" % [n, tr("Ammo")], Color(0.95, 0.8, 0.35), 64)
	match enemy.kind:
		"orc", "goblin", "cyclops":
			_battle_decal("blood_orc", p, 1.6 if enemy.kind == "cyclops" else 1.1)
		"golem":
			_battle_decal("crater", p, 2.6)
		"catapult", "trebuchet":
			_battle_decal("crater", p, 3.0)
			_battle_decal("soot", p, 2.4)
	# ИЗМЕНЕНО: «Chain Reaction» — убитый враг взрывается и ранит соседей.
	# call_deferred — взрыв на следующем кадре, чтобы цепочка не шла внутри сигнала died.
	if castle_taken.has("chain_reaction"):
		call_deferred("_chain_blast", enemy.global_position, enemy.max_hp * 0.3)


# ИЗМЕНЕНО (новая функция): взрыв «Chain Reaction» радиусом 2.5 м
func _chain_blast(pos: Vector3, damage: float) -> void:
	Effects.explosion(self, pos + Vector3(0, 0.4, 0), 1.0)
	for other in get_tree().get_nodes_in_group("enemies"):
		if pos.distance_to(other.global_position) <= 2.5:
			other.take_damage(damage, "chain")


# ИЗМЕНЕНО (новая функция): сколько XP даёт один враг на текущем уровне
func _kill_xp() -> float:
	# ИЗМЕНЕНО (20:44): Исследовательский центр в замке — +10% опыта за уровень
	# ИЗМЕНЕНО (решение Никиты 23:40): монстры сильнее → опыта больше. Множитель тот же, что у HP:
	# ×1.3 за волну (волна 5 → ×2.86). Иначе на поздних волнах уровни почти не росли бы.
	return KILL_XP * xp_mult * _boost_xp * Profile.xp_bonus_mult() * pow(KILL_XP_GROWTH, wave - 1) / pow(LEVEL_XP_GROWTH, level - 1)   # ИЗМЕНЕНО 05:25: свой рост


# ИЗМЕНЕНО: опыт теперь дробный (float), полоска всегда 0…100
func _add_xp(amount: float) -> void:
	xp += amount
	var leveled := false
	# while, а не if: если опыта пришло сразу много, можно взять несколько уровней подряд
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		leveled = true
		_on_level_up()
	_refresh_xp_bar(leveled)


func _on_level_up() -> void:
	_show_message(tr("Level %d!") % level, 1.5)
	Effects.play_sound("new_level")  # ИЗМЕНЕНО 25.12, 19:30: короткие фанфары (Kenney) вместо синтезированного перезвона
	# Вспышка полоски XP: на миг белая, потом обратно
	xp_bar.modulate = Color(2, 2, 2)
	var tween := xp_bar.create_tween()
	tween.tween_property(xp_bar, "modulate", Color.WHITE, 0.4)
	# ИЗМЕНЕНО: открываем экран карт (или ставим в очередь, если он уже открыт)
	pending_cards += 1
	if not card_screen.visible:
		_open_cards()


# ===============================================================
# КАРТЫ — ИЗМЕНЕНО (новый раздел)
# ===============================================================
func _alive_towers() -> Array:
	var towers: Array = []
	for data in roster:
		if data.alive and is_instance_valid(data.node):
			towers.append(data.node)
	return towers


# Новый выбор: ставим игру на паузу и тянем 3 карты
func _open_cards() -> void:
	get_tree().paused = true
	_cam_reset_now()   # ИЗМЕНЕНО 25.12, 00:40 (Никита): при выборе навыков камера сама возвращается в обычный вид
	current_offer = Cards.draw_offer(_alive_towers(), castle_taken, _gun_slots(), OFFER_SIZE, level <= EARLY_BUILD_LEVELS)   # ИЗМЕНЕНО 29.12.2026: 5 карт (было 3)
	if current_offer.is_empty():
		_finish_card()  # карт нет (всё прокачано) — просто продолжаем
		return
	_show_cards()


func _show_cards() -> void:
	var combos: Array = []
	for id in current_offer:
		if Cards.is_combo(id, _alive_towers(), castle_taken):
			combos.append(id)
	card_screen.show_offer(level, current_offer, combos, rerolls_left)


func _on_reroll() -> void:
	if rerolls_left <= 0:
		return
	rerolls_left -= 1
	current_offer = Cards.draw_offer(_alive_towers(), castle_taken, _gun_slots(), OFFER_SIZE, level <= EARLY_BUILD_LEVELS)   # ИЗМЕНЕНО 29.12.2026: 5 карт (было 3)
	_show_cards()


# Игрок нажал на карту
func _on_card_picked(card_id: String) -> void:
	var card: Dictionary = Cards.CARDS[card_id]
	if card.target == "bonus":
		_apply_bonus_card(card_id)   # ИЗМЕНЕНО: бонусные карты
		_finish_card()
		return
	if card.target == "castle":
		_apply_castle_card(card_id)
		_finish_card()
		return
	# ИЗМЕНЕНО: карта ЗАМЕНЫ башни — игрок нажимает на одно из пушечных мест
	if card.target == "build":
		var spots: Array = []
		for k in Cards.build_spots(card.build, _gun_slots()):  # ИЗМЕНЕНО: общие правила замены
			var i: int = GUN_SLOTS[k]
			spots.append([_slot_position(i), i])  # [где на карте, номер места]
		picking_card = card_id
		card_screen.show_tower_pick(card_id, spots, camera)
		return
	# Карта для башни: какие башни могут её взять?
	var eligible: Array = _alive_towers().filter(func(t): return Cards.tower_can_take(card_id, t))
	# Улучшаем сразу все башни ЭТОГО ТИПА: тесла-пара — всегда; пушки — если включена глобальная прокачка
	if UPGRADE_ALL_OF_TYPE or card.target == "tesla":
		var kind: int = eligible[0].kind
		if not type_upgrades.has(kind):
			type_upgrades[kind] = []
		type_upgrades[kind].append(card_id)
		for tower in eligible:
			tower.apply_card(card_id)
		_finish_card()
		return
	if eligible.size() == 1:
		_on_tower_picked_for(card_id, eligible[0])  # выбор из одной — не спрашиваем
		return
	picking_card = card_id
	var spots: Array = eligible.map(func(t): return [t.global_position, t])
	card_screen.show_tower_pick(card_id, spots, camera)


# Игрок нажал «SELECT» над башней/местом. payload — номер места (замена) или сама башня.
func _on_tower_picked(payload) -> void:
	var card: Dictionary = Cards.CARDS[picking_card]
	if card.target == "build":
		_replace_slot(payload, card.build)
		_finish_card()
		return
	_on_tower_picked_for(picking_card, payload)


func _on_tower_picked_for(card_id: String, tower) -> void:
	tower.apply_card(card_id)
	_finish_card()


func _slot_position(i: int) -> Vector3:
	return Vector3(HERO_X[i], WALL_TOP, _arc_z(HERO_X[i], ARC_R))


# Карты крепости — действуют сразу на всю стену / все башни
func _apply_castle_card(card_id: String) -> void:
	if not Cards.CARDS[card_id].stack:
		castle_taken.append(card_id)
	match card_id:
		"plating":
			armor_mult = 0.7
		"spikes":
			gate.spike_damage = 8.0
		"overload":
			overload = true
			global_rate_mult = 1.5
		# "chain_reaction" — достаточно того, что он в castle_taken (см. _on_enemy_died)
	_push_castle_mods()


# ИЗМЕНЕНО (новая функция): бонусные карты — разовые эффекты
func _apply_bonus_card(card_id: String) -> void:
	match card_id:
		"repair":
			gate.heal(float(Cards.repair_amount))   # ИЗМЕНЕНО 29.12.2026: 100–300, сколько было написано на карте (было всегда 300)
		"overdrive":
			overdrive_timer = 20.0
		"shield":
			shield_timer = 10.0
			gate.set_shield(true)
		"scholar":
			xp_mult = 1.5
		"barrage":
			_barrage()
		# ИЗМЕНЕНО: новые бонусы
		"steam_fog":
			fog_timer = 8.0
			_set_fog(true)
		"golden_gear":
			rerolls_left += 1
	_push_castle_mods()
	_tick_bonuses(0.0)  # сразу обновить строку статуса


# «Barrage»: по каждому врагу на поле — взрыв и сильный урон.
# Взрывы идут с небольшой задержкой друг за другом — как настоящий залп.
func _barrage() -> void:
	# 150% HP обычного монстра: обычных убивает, будущих огров/големов — только ранит
	var damage := ENEMY_BASE_HP * pow(ENEMY_HP_GROWTH, wave - 1) * 1.5
	var delay := 0.0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		get_tree().create_timer(delay).timeout.connect(func():
			if is_instance_valid(enemy) and enemy.is_in_group("enemies"):
				Effects.explosion(self, enemy.global_position + Vector3(0, 0.5, 0), 1.4)
				Effects.play_sound("cannon")
				enemy.take_damage(damage, "barrage"))
		delay += 0.06


# Передать общие множители всем живым башням.
# ИЗМЕНЕНО: «Overdrive» на время удваивает скорострельность поверх «Перегрузки».
func _push_castle_mods() -> void:
	var rate := global_rate_mult * (2.0 if overdrive_timer > 0.0 else 1.0)
	for tower in _alive_towers():
		tower.global_rate_mult = rate * (_squad.tower_bonus(tower.position.x) if _squad else 1.0)   # ИЗМЕНЕНО 26.12, 00:50: + Сарж
		tower.armor_mult = armor_mult


# Выбор сделан: закрываем экран; если в очереди ещё уровни — открываем снова
func _finish_card() -> void:
	pending_cards = maxi(pending_cards - 1, 0)
	picking_card = ""
	if pending_cards > 0:
		_open_cards()
	else:
		card_screen.close()
		get_tree().paused = false


# ИЗМЕНЕНО: полоска XP заполняется ПЛАВНО (Tween), а при новом уровне сначала доезжает до конца,
# потом обнуляется и растёт до остатка — видно, что уровень «переполнился».
func _refresh_xp_bar(leveled: bool = false) -> void:
	var target := xp / xp_to_next * 100.0
	if leveled:
		_smooth_bar(xp_bar, 100.0, 0.15, func():
			xp_bar.value = 0.0
			_smooth_bar(xp_bar, target, 0.3))
	else:
		_smooth_bar(xp_bar, target, 0.3)
	# ИЗМЕНЕНО 22.12, 03:30: уровень теперь внутри полоски опыта (значок слева убран → полоска шире)
	# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «уровень внизу писать больше не надо»): внизу только опыт, а уровень — крупно слева над панелью (level_tag)
	if level_tag:
		level_tag.text = str(level)
	xp_label.text = tr("XP  %d / %d") % [floori(xp), xp_to_next]
	level_badge.text = tr("Lv.%d") % level   # ИЗМЕНЕНО: уровень — в круглом значке слева


# ===============================================================
# 4. ПОРАЖЕНИЕ
# ===============================================================
func _on_gate_hp_changed(hp: float, max_hp: float) -> void:
	_smooth_bar(gate_bar, hp / max_hp * 100.0, 0.35)   # ИЗМЕНЕНО: плавно, а не скачком
	gate_label.text = "HP  %d / %d" % [hp, max_hp]
	# ИЗМЕНЕНО (23:48): цвет полоски по HP: зелёная → жёлтая (< 50%) → красная (< 25%)
	var ratio := hp / max_hp
	_update_danger(ratio)               # ИЗМЕНЕНО 25.12, 19:30: красные края экрана, когда стене плохо
	_update_wall_cracks(ratio)          # ИЗМЕНЕНО (23:58): трещины и копоть на стене по мере урона
	# ИЗМЕНЕНО (23:10): заливка — картинка: зелёная; при половине HP — та же, перекрашенная в жёлтый;
	# при четверти — красная картинка bar_fill_hp_low
	if ratio > 0.5:
		gate_bar.add_theme_stylebox_override("fill", UISkin.bar_fill("bar_fill_hp"))
	elif ratio > 0.25:
		gate_bar.add_theme_stylebox_override("fill", UISkin.bar_fill("bar_fill_hp", Color(1.9, 1.5, 0.4)))
	else:
		gate_bar.add_theme_stylebox_override("fill", UISkin.bar_fill("bar_fill_hp_low"))


# ИЗМЕНЕНО 25.12, 19:30 (задание 5, часть C): ОПАСНОСТЬ. Осталось меньше 30 % стены — края экрана краснеют и
#   «дышат» (прозрачность туда-сюда, 0.45 с в одну сторону). Починили стену — краснота уходит.
#   Картинка в центре полностью прозрачная, поле боя не закрывает; нажатия проходят сквозь неё.
var _danger: TextureRect
var _danger_tween: Tween

func _update_danger(ratio: float) -> void:
	var on := ratio < 0.3 and ratio > 0.0
	if on == (_danger != null):
		return                               # ничего не поменялось — анимацию не трогаем
	if on:
		_danger = TextureRect.new()
		_danger.texture = UISkin.tex("arcade/arc_danger_edge")
		_danger.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud_layer().add_child(_danger)
		_hud_layer().move_child(_danger, 0)  # под панелями и кнопками
		_danger.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_danger.modulate.a = 0.25
		_danger_tween = _danger.create_tween().set_loops()
		_danger_tween.tween_property(_danger, "modulate:a", 0.9, 0.45).set_trans(Tween.TRANS_SINE)
		_danger_tween.tween_property(_danger, "modulate:a", 0.25, 0.45).set_trans(Tween.TRANS_SINE)
	else:
		_danger.queue_free()                 # вместе с узлом исчезает и его tween
		_danger = null


# ИЗМЕНЕНО (новая функция): ПОБЕДА НА КАРТЕ. Останавливаем всё, показываем «Карта пройдена!»
# и две кнопки: «Следующая карта» (случайная другая) и «Главное меню».
func _on_map_complete() -> void:
	game_over = true
	wave_active = false
	for node in get_tree().get_nodes_in_group("heroes"):
		node.set_physics_process(false)
	Effects.play_sound("new_level")
	Settings.current_map = Maps.random_other(map_id)   # следующий забег — на другой карте
	_end_run(MAP_WAVES, true)


func _on_next_map() -> void:
	Settings.current_map = Maps.random_other(map_id)
	_on_restart()


func _on_gate_destroyed() -> void:
	if _second_chance:                     # ИЗМЕНЕНО 26.12, 00:50: усилитель «Второй шанс» — стена встаёт один раз
		_second_chance = false
		_revive_wall()
		return
	game_over = true
	Effects.play_sound("gate_break")                 # ИЗМЕНЕНО 26.12.2026, 12:45
	# Останавливаем всех: врагов и героев
	for node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("heroes"):
		node.set_physics_process(false)
	_end_run(maxi(wave - 1, 0), false)


# ===============================================================
# ИЗМЕНЕНО (20:44): КОНЕЦ ЗАБЕГА → ЭКРАН НАГРАД → «Продолжить» → главный экран (хаб / замок)
# Profile.finish_run() считает опыт и ресурсы и сохраняет их. Здесь только показываем итог.
# ===============================================================
# ИЗМЕНЕНО 25.12, 19:30 (задание 5, часть D): экран итогов — как в аркадах, всё появляется по очереди:
#   тёмный фон → лента «ПОБЕДА/ПОРАЖЕНИЕ» → звёзды загораются по одной → сундук трясётся и открывается →
#   из него «выпрыгивают» награды. Кнопка «Продолжить» видна сразу: кто спешит, ждать не обязан.
func _end_run(waves_cleared: int, won: bool) -> void:
	game_over = true   # ИЗМЕНЕНО 28.12.2026, 21:20: на всякий случай здесь тоже — после итогов новых табличек «Новый враг» нет
	Music.mood("")                                   # ИЗМЕНЕНО 26.12.2026, 12:45: музыка боя стихает, звучит короткая мелодия итога
	Effects.play_sound("victory" if won else "defeat")
	if won:                                                 # ИЗМЕНЕНО 26.12.2026, 19:20: тихие аплодисменты под мелодию победы (задание 5)
		Effects.play_sound("applause")
	# ИЗМЕНЕНО 24.12, 05:05: в итог боя — сколько убито и цела ли стена (для угрозы)
	var star_n := _star_count(won)
	var r: Dictionary = Profile.finish_run(waves_cleared, won, _kills, gate.hp >= gate.max_hp - 0.5, STAR_REWARD[star_n], _combo_gold)
	message_label.text = ""
	# ИЗМЕНЕНО 28.12.2026, 21:20: табличка «Новый враг» могла висеть поверх ленты «Победа» — убираем её
	for n in get_tree().get_nodes_in_group("enemy_announce"):
		n.queue_free()
	_update_danger(1.0)
	# 1) фон на весь экран; mouse_filter STOP — поле боя под ним больше не нажимается
	var back := TextureRect.new()
	back.texture = UISkin.tex("arcade/arc_reward_bg")
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_layer().add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.modulate.a = 0.0
	back.create_tween().tween_property(back, "modulate:a", 0.93, 0.4)
	# 2) колонка по центру экрана
	var center := CenterContainer.new()
	_hud_layer().add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(620, 0)
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	col.add_child(_result_ribbon(won))
	var stars := _result_stars()
	col.add_child(stars)
	col.add_child(_result_line(tr("Waves held: %d / %d") % [waves_cleared, MAP_WAVES], 30, Color.WHITE))
	var kills := HBoxContainer.new()                       # череп + сколько убито
	kills.alignment = BoxContainer.ALIGNMENT_CENTER
	kills.add_child(UISkin.icon("../arcade/arc_skull_kill", 44))
	var kl := _result_line("×%d" % _kills, 30, Color(1.0, 0.8, 0.7))
	kl.autowrap_mode = TextServer.AUTOWRAP_OFF
	kills.add_child(kl)
	col.add_child(kills)
	var chest := TextureRect.new()
	chest.texture = UISkin.tex("arcade/arc_chest_0")
	chest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chest.custom_minimum_size = Vector2(0, 230)
	col.add_child(chest)
	# 3) награды: место под них занято сразу (прозрачность 0), чтобы колонка потом не прыгала
	var loot := VBoxContainer.new()
	loot.add_theme_constant_override("separation", 10)
	loot.modulate.a = 0.0
	col.add_child(loot)
	var g: Dictionary = r.gained
	# ИЗМЕНЕНО 28.12.2026, 20:50 (Никита: «показывать бар опыта, как он заполняется; "глобальный" не писать — просто уровень»):
	#   вместо строки «+218 глобального опыта» — блок: «Уровень N», полоска и «+218 опыта». Полоска заполняется в _play_results.
	var xp_block := _xp_block(g.xp, r.level_up)
	loot.add_child(xp_block.root)
	loot.add_child(_reward_icons(g))
	# ИЗМЕНЕНО 27.12.2026 (проверка «умирают сами по себе»): пока идёт тест (hub.gd TEST_OPEN), в итогах —
	#   кто сколько добил: турели (gun:...), огонь (fire), шипы (spikes), ток (tesla), герои (hero), цепь (chain)…
	if load("res://scripts/ui/hub.gd").TEST_OPEN and not EnemyScript.KILLED_BY.is_empty():
		var parts: Array = []
		for k in EnemyScript.KILLED_BY:
			parts.append("%s %d" % [k, EnemyScript.KILLED_BY[k]])
		var dbg := _result_line("ТЕСТ, кто добил: " + ", ".join(parts), 16, Color(0.7, 0.8, 0.9))
		dbg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		loot.add_child(dbg)
	if HeroScript.AMMO_SPENT > 0:                          # ИЗМЕНЕНО 27.12.2026: сколько патронов турели сожгли за бой
		loot.add_child(_result_line(tr("Ammo spent: %d") % HeroScript.AMMO_SPENT, 22, Color(0.85, 0.85, 0.8)))
	if _ammo_found > 0:                                    # ИЗМЕНЕНО 28.12.2026: патроны, снятые с армейских зомби
		loot.add_child(_result_line(tr("Ammo taken from soldiers: +%d") % _ammo_found, 22, Color(0.95, 0.8, 0.35)))
	if _combo_gold > 0:                                    # ИЗМЕНЕНО 27.12.2026: награда за серии убийств — отдельной строкой
		loot.add_child(_result_line(tr("Combo bonus: +%d ammo") % _combo_gold, 24, Color(1.0, 0.75, 0.3)))
	var p: Dictionary = r.produced
	if g.get("farm_lost", 0) > 0:                          # ИЗМЕНЕНО 27.12.2026: стену прорвали — зомби потоптали ферму
		_farm_plate = _farm_trampled_plate(int(g.farm_lost))
		loot.add_child(_farm_plate)
	if p.wood + p.stone + p.metal > 0:                     # ИЗМЕНЕНО 27.12.2026: база — еда, патроны, топливо
		loot.add_child(_result_line(tr("Castle produced: +%d coins, +%d wood, +%d metal, +%d steam") % [p.wood, p.get("stone", 0), p.metal], 22, Color(0.6, 0.95, 0.6)))
	# (ИЗМЕНЕНО 28.12.2026, 20:50: «Новый уровень!» теперь вспыхивает прямо на полоске опыта — см. _xp_block)
	if r.just_unlocked:
		loot.add_child(_result_line(tr("The Castle is unlocked!"), 32, Color(1.0, 0.6, 0.25)))
	var cont := Button.new()
	cont.text = tr("Continue")
	cont.custom_minimum_size = Vector2(380, 92)
	cont.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cont.add_theme_font_size_override("font_size", 36)
	cont.pressed.connect(_on_main_menu)
	UISkin.button(cont, "green")          # ИЗМЕНЕНО (23:10)
	col.add_child(cont)
	_play_results(stars, star_n, chest, loot, won, xp_block)


# ИЗМЕНЕНО 28.12.2026, 20:50: БЛОК ОПЫТА В ИТОГАХ. Profile.finish_run уже прибавил опыт, поэтому «как было ДО боя»
#   считаем назад: было = сейчас − получено. Если был новый уровень (level_up), то до боя мы были на уровне ниже,
#   и полоска сначала доходит до конца, вспыхивает «Новый уровень!», а потом заполняется заново до нынешнего опыта.
#   Возвращает словарь: root — что положить в колонку, остальное нужно анимации.
func _xp_block(gained: int, level_up: bool) -> Dictionary:
	var lv: int = Profile.global_level
	var now_frac := float(Profile.global_xp) / Profile.xp_to_next()
	var start_lv := lv - 1 if level_up else lv
	var start_xp: int = (100 * start_lv) - (gained - Profile.global_xp) if level_up else Profile.global_xp - gained
	var start_frac := clampf(float(start_xp) / (100.0 * start_lv), 0.0, 1.0)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	var head := _result_line(tr("Level %d") % start_lv, 26, Color(1.0, 0.85, 0.45))
	root.add_child(head)
	var bar: Dictionary = UISkin.mini_bar(440, 34)
	bar.holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar.bar.value = start_frac * 100.0
	root.add_child(bar.holder)
	var gain := _result_line(tr("+%d XP") % gained, 24, Color(0.5, 0.85, 1.0))
	gain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gain.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.holder.add_child(gain)
	return {"root": root, "bar": bar.bar, "head": head, "lv": lv, "level_up": level_up, "to": now_frac * 100.0}


# Анимация полоски опыта: заполнение за ~1 с; при новом уровне — до конца, вспышка, надпись, с нуля до нынешнего.
func _play_xp(xb: Dictionary, tw: Tween) -> void:
	var bar: ProgressBar = xb.bar
	if xb.level_up:
		tw.tween_property(bar, "value", 100.0, 0.8).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func():
			Effects.play_sound("new_level")
			xb.head.text = tr("New level: %d!") % xb.lv
			xb.head.add_theme_color_override("font_color", Color(0.6, 1.0, 0.5))
			Juice.punch(xb.head, 1.4)
			bar.value = 0.0)
		tw.tween_property(bar, "value", xb.to, 0.7).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(bar, "value", xb.to, 1.0).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_callback(func(): Effects.play_sound("xp_collect"))


# СКОЛЬКО ЗВЁЗД (ИЗМЕНЕНО 27.12.2026, 14:40 — пороги Никиты): по тому, сколько осталось от стены.
#   Проиграл — 0. Победил — 1 звезда; стена цела на 50 % и больше — 2; на 80 % и больше — 3.
#   От звёзд зависит награда (STAR_REWARD): опыт и ресурсы за бой умножаются.
const STAR_REWARD := [1.0, 1.0, 1.3, 1.6]
func _star_count(won: bool) -> int:
	if not won:
		return 0
	var left: float = gate.hp / gate.max_hp
	return 3 if left >= 0.8 else (2 if left >= 0.5 else 1)


# ЛЕНТА с заголовком: зелёная — победа, красная порванная — поражение. На картинке слов нет, пишем их сами
#   (поэтому они переводятся на оба языка).
func _result_ribbon(won: bool) -> Control:
	var ribbon := TextureRect.new()
	ribbon.texture = UISkin.tex("arcade/arc_victory_ribbon" if won else "arcade/arc_defeat_ribbon")
	ribbon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ribbon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ribbon.custom_minimum_size = Vector2(620, 146)
	var l := _result_line(tr("VICTORY") if won else tr("DEFEAT"), 46, Color(1.0, 0.95, 0.7) if won else Color(1.0, 0.85, 0.8))
	l.add_theme_constant_override("outline_size", 12)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ribbon.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_bottom = -34                                  # середина самой ленты выше середины картинки (снизу висят концы)
	return ribbon


# РЯД ИЗ 3 ПУСТЫХ ЗВЁЗД; средняя больше. Внутри каждой — невидимая золотая, её зажигает _play_results.
func _result_stars() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	# ИЗМЕНЕНО 27.12.2026, 14:40 (Никита: «звёзды сжаты»): крупнее и с промежутками; пустая звезда-ячейка видна всегда,
	#   заслуженная золотая «влетает» в неё с анимацией (см. _play_results), незаслуженная ячейка остаётся пустой.
	row.add_theme_constant_override("separation", 26)
	for size_px in [132, 172, 132]:
		var empty := UISkin.icon("../arcade/arc_star_empty", size_px)
		var full := UISkin.icon("../arcade/arc_star_full", size_px)
		full.visible = false
		empty.add_child(full)
		# золотая звезда на картинке «худее» пустой — делаем её на 14 % больше ячейки, чтобы она заполняла обводку
		full.size = Vector2(size_px, size_px) * 1.02   # ИЗМЕНЕНО 28.12.2026: картинки звёзд выровнены — запас 14 % больше не нужен
		full.position = -Vector2(size_px, size_px) * 0.01
		full.pivot_offset = full.size * 0.5
		row.add_child(empty)
	return row


# ПОКАЗ ИТОГОВ ПО ШАГАМ. Один Tween выполняет строки по очереди: tween_interval — пауза, tween_callback — действие.
# ИЗМЕНЕНО 28.12.2026, 20:50 (Никита: «звёзды падают со звуком — тыщ, тыщ, тыщ, с ударами; сундук открывается с анимацией;
#   полоска опыта заполняется»). ПОКАЗ ИТОГОВ ПО ШАГАМ — один Tween выполняет строки по очереди:
#   1. ЗВЁЗДЫ ПАДАЮТ сверху (EASE_IN — разгоняются, как тяжёлые), удар: сплющивается и распрямляется (TRANS_BACK),
#      «тыщ» (звук удара + звон звезды), панель вздрагивает, из-под звезды — облачко пыли.
#   2. СУНДУК: трясётся всё сильнее, крышка приоткрывается, из щели — лучи; распахивается с подпрыгиванием, конфетти.
#   3. НАГРАДЫ проявляются, ПОЛОСКА ОПЫТА заполняется.
func _play_results(stars: HBoxContainer, count: int, chest: TextureRect, loot: Control, won: bool, xb: Dictionary = {}) -> void:
	var tw := chest.create_tween()
	tw.tween_interval(0.5)
	for i in count:
		tw.tween_callback(func():
			var star: Control = stars.get_child(i).get_child(0)
			star.visible = true
			var rest := star.position
			star.position = rest + Vector2(0, -420)               # высоко над ячейкой
			star.scale = Vector2(1.25, 1.25)
			star.modulate.a = 1.0
			star.rotation = randf_range(-0.5, 0.5)
			var st := star.create_tween()
			st.set_parallel()
			st.tween_property(star, "position", rest, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)   # падает, разгоняясь
			st.tween_property(star, "rotation", 0.0, 0.26)
			st.chain().tween_callback(func():
				Effects.play_sound("big_hit")                          # «тыщ»
				Effects.play_sound("star")
				_star_dust(star)
				_ui_shake(stars, 7.0 + 3.0 * i))                        # каждая следующая бьёт сильнее
			st.chain().tween_property(star, "scale", Vector2(1.45, 0.75), 0.06)   # сплющилась об ячейку
			st.chain().tween_property(star, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
		tw.tween_interval(0.55)
	# сундук: тряска нарастает
	tw.tween_callback(func():
		chest.pivot_offset = chest.size * Vector2(0.5, 1.0)  # качается вокруг нижнего края, как стоящий ящик
		Effects.play_sound("chest_shake"))
	for a in [0.03, -0.03, 0.05, -0.05, 0.08, -0.08, 0.1, -0.1, 0.0]:
		tw.tween_property(chest, "rotation", a, 0.06)
	tw.tween_callback(func():
		chest.texture = UISkin.tex("arcade/arc_chest_1")       # крышка приоткрылась
		_chest_rays(chest))
	tw.tween_property(chest, "scale", Vector2(1.08, 0.92), 0.12)   # присел перед прыжком
	tw.tween_callback(func():
		chest.texture = UISkin.tex("arcade/arc_chest_2")       # распахнулся
		Effects.play_sound("chest_open")
		if won:
			_confetti())
	tw.tween_property(chest, "scale", Vector2(0.92, 1.15), 0.1)    # подпрыгнул
	tw.tween_property(chest, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(loot, "modulate:a", 1.0, 0.3)
	tw.parallel().tween_callback(func(): Effects.play_sound("ui_coin"))
	if not xb.is_empty():
		_play_xp(xb, tw)
	if _farm_plate != null:                                # ИЗМЕНЕНО 27.12.2026: после наград — табличка про ферму
		_show_farm_plate(tw)


# ВЗДРАГИВАНИЕ элемента интерфейса (удар звезды): 6 коротких сдвигов, затихающих, и возврат на место.
func _ui_shake(node: Control, power: float) -> void:
	var base := node.position
	var tw := node.create_tween()
	for k in 6:
		var f := power * (1.0 - k / 6.0)
		tw.tween_property(node, "position", base + Vector2(randf_range(-f, f), randf_range(-f, f)), 0.03)
	tw.tween_property(node, "position", base, 0.04)


# ПЫЛЬ ОТ УДАРА: 8 серых кружков разлетаются в стороны из-под звезды и тают (рисуем Label-точками не надо — ColorRect со скруглением)
func _star_dust(star: Control) -> void:
	var c := star.global_position + star.size * Vector2(0.5, 0.85)
	for k in 8:
		var dot := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.85, 0.78, 0.6, 0.8)
		sb.set_corner_radius_all(10)
		dot.add_theme_stylebox_override("panel", sb)
		dot.size = Vector2.ONE * randf_range(8, 16)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud_layer().add_child(dot)
		dot.global_position = c
		var dir := Vector2.from_angle(randf_range(PI * 0.9, PI * 2.1))   # в стороны и чуть вверх
		var tw := dot.create_tween().set_parallel()
		tw.tween_property(dot, "global_position", c + dir * randf_range(50, 110), 0.45).set_ease(Tween.EASE_OUT)
		tw.tween_property(dot, "modulate:a", 0.0, 0.45)
		tw.chain().tween_callback(dot.queue_free)


# ЛУЧИ ИЗ СУНДУКА: картинка лучей за сундуком медленно вращается и разгорается
func _chest_rays(chest: TextureRect) -> void:
	if not ResourceLoader.exists(UISkin.DIR + "arcade/arc_levelup_rays.png"):
		return
	var rays := TextureRect.new()
	rays.texture = UISkin.tex("arcade/arc_levelup_rays")
	rays.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rays.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rays.size = Vector2(380, 380)
	rays.position = chest.size * 0.5 - rays.size * 0.5
	rays.pivot_offset = rays.size * 0.5
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rays.show_behind_parent = true
	rays.modulate = Color(1.0, 0.9, 0.5, 0.0)
	chest.add_child(rays)
	var tw := rays.create_tween().set_parallel()
	tw.tween_property(rays, "modulate:a", 0.85, 0.4)
	tw.tween_property(rays, "rotation", TAU, 8.0)


# КОНФЕТТИ (только победа): 40 бумажек падают сверху, крутясь. Лист 4×4 — каждая бумажка берёт свою клетку 128 px.
func _confetti() -> void:
	var vp := get_viewport().get_visible_rect().size
	for i in 40:
		var bit := Sprite2D.new()
		bit.texture = UISkin.tex("arcade/arc_confetti")
		bit.hframes = 4
		bit.vframes = 4
		bit.frame = randi() % 16
		bit.scale = Vector2.ONE * randf_range(0.35, 0.6)
		bit.position = Vector2(randf() * vp.x, randf_range(-220.0, -30.0))
		_hud_layer().add_child(bit)
		var time := randf_range(1.8, 3.2)
		var tw := bit.create_tween().set_parallel(true)
		tw.tween_property(bit, "position", bit.position + Vector2(randf_range(-90, 90), vp.y + 300.0), time)
		tw.tween_property(bit, "rotation", randf_range(-9.0, 9.0), time)
		tw.chain().tween_callback(bit.queue_free)


# ИЗМЕНЕНО 24.12, 01:25: ряд наград иконками. HBoxContainer ставит детей в строку слева направо;
#   alignment CENTER — вся строка по центру панели. Ресурс, которого не дали (0), не показываем.
func _reward_icons(g: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	for res in ["wood", "stone", "metal"]:   # ИЗМЕНЕНО 27.12.2026: еда, патроны, топливо
		var amount: int = g.get(res, 0)
		if amount <= 0:
			continue
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.add_child(UISkin.icon(UISkin.RES_ICONS[res], 44))
		var l := _result_line("+%d" % amount, 28, Color(0.95, 0.9, 0.8))
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.add_child(l)
		row.add_child(cell)
	if g.get("tokens", 0) > 0:                 # ИЗМЕНЕНО 26.12, 00:50: жетоны героя за бой
		var tc := HBoxContainer.new()
		tc.add_theme_constant_override("separation", 4)
		tc.add_child(UISkin.icon("../heroes/token_" + g.token_id, 56))
		var tl := _result_line("+%d" % g.tokens, 28, Color(1.0, 0.85, 0.4))
		tl.autowrap_mode = TextServer.AUTOWRAP_OFF
		tc.add_child(tl)
		row.add_child(tc)
	return row


func _result_line(text: String, size: int, color: Color) -> Label:
	var l := _make_label(text, size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


# ИЗМЕНЕНО 27.12.2026, 16:40 (Никита: «надпись появляется с анимацией и проигрывается музыка проигрыша»).
#   ТАБЛИЧКА «ЗОМБИ ПОТОПТАЛИ ФЕРМУ»: красная плашка с иконкой еды и текстом «ферма не растит N мин».
#   Создаётся невидимой (прозрачность 0, размер 0) — показывает её _play_results, когда раскроется сундук.
var _farm_plate: Control = null


func _farm_trampled_plate(minutes: int) -> Control:
	var plate := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.45, 0.08, 0.06, 0.92)
	st.set_border_width_all(4)
	st.border_color = Color(1.0, 0.45, 0.3)
	st.set_corner_radius_all(18)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	plate.add_theme_stylebox_override("panel", st)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UISkin.icon(UISkin.RES_ICONS.wood, 56))
	var t := _result_line(tr("Zombies trampled the farm!") + "\n" + tr("The farm won't grow food for %d min") % minutes, 22, Color(1.0, 0.85, 0.75))
	t.custom_minimum_size = Vector2(430, 0)          # без ширины перенос строк ставит по букве в строку
	row.add_child(t)
	plate.add_child(row)
	plate.modulate.a = 0.0
	plate.scale = Vector2.ZERO
	return plate


# Анимация таблички: выпрыгивает с перелётом (1.2 → 1.0), под грустное «ва-ва-ва-ваа» трясётся, как от удара.
func _show_farm_plate(tw: Tween) -> void:
	tw.tween_interval(0.45)
	tw.tween_callback(func():
		_farm_plate.pivot_offset = _farm_plate.size * 0.5    # растёт из середины, а не из левого угла
		Effects.play_sound("farm_lost"))
	tw.tween_property(_farm_plate, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(_farm_plate, "scale", Vector2.ONE * 1.2, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_farm_plate, "scale", Vector2.ONE, 0.12)
	for a in [0.07, -0.07, 0.05, -0.05, 0.03, 0.0]:            # тряска совпадает с четырьмя грустными нотами
		tw.tween_property(_farm_plate, "rotation", a, 0.09)


# ИЗМЕНЕНО (новая функция): выйти в главное меню
func _on_main_menu() -> void:
	if not game_over:
		Profile.threat_fled()    # ИЗМЕНЕНО 24.12, 05:05: ушёл из боя — угроза +15 %
	Engine.time_scale = 1.0   # в замке скорость обычная
	# ИЗМЕНЕНО 25.12, 18:00: через занавес (curtain.gd): он сам снимет паузу, когда хаб и база будут готовы
	Curtain.go("res://scenes/hub.tscn")   # ИЗМЕНЕНО (20:44): хаб вместо старого меню


func _on_restart() -> void:
	Engine.time_scale = 1.0   # ИЗМЕНЕНО: сброс ускорения из тестер-панели
	Curtain.go("res://scenes/main.tscn")   # ИЗМЕНЕНО 25.12, 18:00: через занавес (он же снимает паузу)


# ===============================================================
# 5. ИНТЕРФЕЙС (создаётся кодом)
# ===============================================================
func _build_ui() -> void:
	var ui := CanvasLayer.new()
	_ui_layer = ui   # ИЗМЕНЕНО 23.12, 23:55: запомнить слой — туда же кнопка «Авиаудар»
	add_child(ui)

	# --- ИЗМЕНЕНО (решение Никиты 21.12, 23:06): ВЕРХ — та же нарисованная панель, что в хабе ---
	# slot1 — имя и уровень (+ полоска глобального опыта), slot2 — номер волны, slot3 — карта.
	# Шестерёнка на панели открывает опции; под ней — кнопка скорости ▶ / ▶▶.
	# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «красную кнопку меню при повышении уровня перекрывает другое окно»): карты навыков лежат на слое 10,
	#   а кнопка была на слое 1 — под ними. Теперь верхняя панель и настройки на своём слое 20, выше карт, и работают на паузе.
	var menu_layer := CanvasLayer.new()
	menu_layer.layer = 20
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu_layer)
	var options := GameMenu.build_options(menu_layer, true, _on_main_menu)
	# открыл настройки — бой на паузе; закрыл — продолжается, если не открыт выбор карты
	options.visibility_changed.connect(func():
		if is_inside_tree() and not Curtain.busy:
			get_tree().paused = options.visible or card_screen.visible)
	# ИЗМЕНЕНО 23.12 18:45: окно опций всегда рисуется поверх остального интерфейса.
	#   Почему: надпись «Мёртвый пригород / Продержись 10 волн!» добавляется в интерфейс позже и
	#   вылезала поверх окна опций. z_index = 100 поднимает окно выше всех соседей, в каком бы порядке их ни добавили.
	options.z_index = 100
	var topbar := GameMenu.top_bar(func(): options.visible = true)
	menu_layer.add_child(topbar.root)
	menu_layer.move_child(topbar.root, 0)
	# ИЗМЕНЕНО 29.12.2026: полоска уровня игрока теперь сама висит под портретом (GameMenu._xp_under_face) — одна на базе и в бою.
	#   Под ней — только значок уровня боя слева, его опускаем на высоту полоски.
	# (ИЗМЕНЕНО 29.12.2026: полоска теперь внутри панели — под панелью ничего сдвигать не нужно)
	# ИЗМЕНЕНО 27.12.2026, 03:30 (Никита: «панель одна на всех экранах»): в бою те же ресурсы, что на базе.
	#   Числа обновляем раз в секунду (Timer) — ресурсы меняются редко, каждый кадр не нужно.
	GameMenu.refresh_res(topbar)
	var res_timer := Timer.new()
	res_timer.wait_time = 1.0
	res_timer.autostart = true
	res_timer.timeout.connect(func(): GameMenu.refresh_res(topbar))
	add_child(res_timer)
	# ИЗМЕНЕНО 24.12, 22:10 (Никита: «Приготовься можно убрать»): сразу номер волны — «ВОЛНА 1 / 8»
	wave_label = _make_label(tr("WAVE %d / %d") % [maxi(wave, 1), MAP_WAVES], 13)   # ИЗМЕНЕНО 27.12.2026: 15 → 13, рядом теперь ресурсы   # ИЗМЕНЕНО 04:35: 17 → 15 (шестерёнка в углу забрала место)   # ИЗМЕНЕНО (02:25)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.55))
	wave_label.add_theme_constant_override("outline_size", 5)
	wave_label.clip_text = true
	wave_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# ИЗМЕНЕНО 27.12.2026, 16:10 (Никита: «окошко волны — выше портрета»): табличка wave_plate (ChatGPT, 400×100 →
	#   на экране 160×40, ровно ×0.4 — без растяжения) встаёт в колонку портрета первой строкой; портрет чуть меньше.
	var plate := TextureRect.new()
	plate.texture = UISkin.tex("toy/wave_plate") if Style.TOY else null
	if not Style.TOY:          # ИЗМЕНЕНО 28.12.2026: реалистичный стиль — табличка из металлической плашки panel_small
		var pbg := Panel.new()
		pbg.add_theme_stylebox_override("panel", UISkin.box("panel_small", Vector4.ZERO))
		pbg.set_anchors_preset(Control.PRESET_FULL_RECT)
		pbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(pbg)
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plate.custom_minimum_size = Vector2(152, 38) if Style.TOY else Vector2(132, 40)   # ИЗМЕНЕНО 29.12.2026, 16:10: 160 → 132 — рядом с портретом встал манометр, места меньше
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wave_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wave_label.add_theme_font_size_override("font_size", 15 if Style.TOY else 16)   # ИЗМЕНЕНО 29.12.2026, 16:10: 18 → 16 под узкую табличку
	plate.add_child(wave_label)
	if Style.TOY:
		topbar.col.add_child(plate)
		topbar.col.move_child(plate, 0)
	else:
		# ИЗМЕНЕНО 29.12.2026 (Никита: «волны поставить рядом с ресурсами, там не влазят; и на 3 пикселя левее»):
		#   табличка — в нижний ряд, перед ресурсами (ряд прижат вправо: [волна] · 3 px · [ящики][патроны][топливо]).
		#   Пустая полоска 3 px между ними и отодвигает табличку на 3 px левее.
		topbar.slot3.add_child(plate)
		topbar.slot3.move_child(plate, 0)
		var gap3 := Control.new()
		gap3.custom_minimum_size = Vector2(3, 0)
		gap3.mouse_filter = Control.MOUSE_FILTER_IGNORE
		topbar.slot3.add_child(gap3)
		topbar.slot3.move_child(gap3, 1)
		# ИЗМЕНЕНО 29.12.2026, 16:10 (Никита: «волну чуть правее — и влезет манометр»): манометр угрозы — как на базе,
		#   между портретом и табличкой волны (slot1). В бою только показывает уровень; нажатие ничего не делает.
		var gauge = preload("res://scripts/ui/threat_gauge.gd").new()
		topbar.slot1.add_child(gauge)
		gauge.value = Profile.threat
	# ИЗМЕНЕНО 28.12.2026, 18:40 (Никита: «волны — в самом верху HUD слева, побольше; портрет на всю высоту»):
	#   в реалистичной панели col — это верхний левый угол правой части, табличка встаёт туда; портрет не уменьшаем.
	if Style.TOY:
		topbar.col.add_theme_constant_override("separation", 0)
		topbar.face.custom_minimum_size = Vector2(52, 52)
		topbar.face.scale = Vector2.ONE * (52.0 / 76.0)   # ИЗМЕНЕНО 25.12, 02:45 (Никита): и над волной жёлтых клипс нет   # ИЗМЕНЕНО 24.12, 02:50: на своей табличке с клипсами
	var map_label := _make_label(tr(Maps.MAPS[map_id].name), 13)   # ИЗМЕНЕНО 02:55: 19 → 15, чтобы название влезало в табличку
	map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_label.add_theme_color_override("font_color", Color(0.85, 0.95, 0.9))
	map_label.add_theme_constant_override("outline_size", 5)
	map_label.clip_text = true
	map_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# ИЗМЕНЕНО 25.12, 02:45 (Никита: «убери "Мёртвый пригород" и то, на чём он написан»): табличку карты не ставим.
	#   Подпись больше нигде не нужна — сразу удаляем, чтобы не висела в памяти.
	map_label.free()
	#topbar.slot3.add_child(_clip_plate(map_label, false))   # ИЗМЕНЕНО 24.12, 22:10 (Никита): над «Мёртвым пригородом» жёлтых клипс нет
	# ИЗМЕНЕНО 24.12, 02:50: при высокой угрозе верхняя панель «побита»: царапины, кровь, дырки от пуль
	# ИЗМЕНЕНО 29.12.2026, 16:40: побитость панели — общая функция (та же на базе и в вылазке)
	var dmg = GameMenu.hud_wear(topbar)
	_hud_damage = dmg
	var speed := GameMenu.speed_button()
	ui.add_child(speed)
	speed.position = Vector2(626, GameMenu.TOP_BAR_H + 8)   # ИЗМЕНЕНО 28.12.2026, 18:50: под панелью (её высота зависит от выреза камеры)
	# ИЗМЕНЕНО 26.12.2026, 15:00 (Никита: «надо писать твой уровень, но не внизу»): УРОВЕНЬ — синий круг слева под портретом, крупная цифра
	var tag := TextureRect.new()
	tag.texture = UISkin.tex("arcade/arc_round_blue" if Style.TOY else "icons/icon_level_badge")   # ИЗМЕНЕНО 28.12.2026, 22:20: стальной жетон (задание 17)   # ИЗМЕНЕНО 28.12.2026, 18:40: стальной кругляш с заклёпками
	tag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tag.position = Vector2(18, GameMenu.TOP_BAR_H + _xp_strip_h + 14)
	tag.size = Vector2(84, 84)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(tag)
	level_tag = _make_label("1", 36)
	level_tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_tag.offset_bottom = -6
	level_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.add_child(level_tag)
	status_label = _make_label("", 26)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.5))
	ui.add_child(status_label)
	status_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	status_label.offset_top = GameMenu.TOP_BAR_H + 12   # ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты:) под новую панель
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# FPS — только в режиме разработчика
	fps_label = _make_label("", 18)
	ui.add_child(fps_label)
	fps_label.position = Vector2(16, 170)
	fps_label.modulate.a = 0.6
	fps_label.visible = Settings.DEV_MODE
	# (ИЗМЕНЕНО 26.12.2026: окно настроек теперь на своём слое menu_layer — двигать его наверх не нужно)

	# --- ИЗМЕНЕНО: НИЗ — одна латунная панель: [значок уровня | полоска XP], ниже HP стены ---
	# Текст — ВНУТРИ полосок (по центру), так компактнее и красивее.
	# ИЗМЕНЕНО 25.12, 02:10 (Никита: «металлическую рамку с заклёпками тоже тоньше, а полоски — в выемку между заклёпками»).
	#   Рамку-картинку (panel_big) нельзя просто сделать «тоньше» — её края рисуются в пикселях картинки.
	#   Поэтому вся панель лежит в «держателе» (holder) и УМЕНЬШЕНА целиком (scale = PANEL_K): рамка, заклёпки,
	#   полоски — всё тоньше в одной пропорции. Ширину панели ставим holder.width / PANEL_K — после уменьшения
	#   она снова во всю ширину экрана. Высоту держателя подгоняем под уменьшенную панель (fit).
	const PANEL_K := 0.72
	var holder := Control.new()
	ui.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.offset_left = 6
	holder.offset_right = -6
	holder.offset_bottom = -2
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	holder.add_child(panel)
	panel.scale = Vector2(PANEL_K, PANEL_K)
	_bottom_panel = holder
	# ИЗМЕНЕНО 25.12, 02:25 (Никита: «верни заклёпки — по 2 по бокам сверху и снизу и железную рамку; рамку тоньше,
	#   а полоски с иконками втисни внутрь, между заклёпками»). Почему пропадали нижние заклёпки: у картинки рамки
	#   углы с заклёпками высотой по 86 px (сверху и снизу) — если панель ниже 172 px, Godot сжимает углы и нижние
	#   заклёпки «съедаются». Теперь панель ровно 172 px высотой (поля сверху/снизу по 45 — полоски точно посередине,
	#   между верхними и нижними заклёпками), по бокам 58 — между боковыми. А тоньше всё становится от уменьшения
	#   всей панели (PANEL_K): рамка, заклёпки и полоски вместе.
	# ИЗМЕНЕНО 25.12, 19:30: окна игры стали аркадными, а эта панель остаётся стальной с 4 заклёпками — берём рамку напрямую
	panel.add_theme_stylebox_override("panel", UISkin.box("panel_big", Vector4(58, 45, 58, 45)))
	panel.custom_minimum_size = Vector2(0, 172)
	var fit := func():
		var ph := panel.get_combined_minimum_size().y
		panel.position = Vector2.ZERO
		panel.size = Vector2(holder.size.x / PANEL_K, ph)
		holder.offset_top = holder.offset_bottom - ph * PANEL_K
	holder.resized.connect(fit)
	fit.call_deferred()   # ИЗМЕНЕНО 25.12, 02:00 (Никита: «опыт ещё на 10–20 px ниже»): верхнее поле 22 → 10   # ИЗМЕНЕНО 24.12, 01:35: …и нижнее поле 30 → 20 (ещё −10 px). Итого полоски ниже на 20 px   # ИЗМЕНЕНО 03:30: поля по бокам 30 (было 48) → полоски шире
	var rows := VBoxContainer.new()
	# ИЗМЕНЕНО 25.12, 01:35 (Никита: «опыт чуть ниже, прижать к HP, и картинку тоже, но чтобы не налезали»):
	#   промежуток между полосками 10 → 2 px — опыт со шприцем «прижался» к HP.
	# ИЗМЕНЕНО 28.12.2026, 18:45 (Никита: «интерфейс единый — царапины, вмятины, кровь на всех панелях»): нижняя панель
	#   тоже побита. Слой следов — первым ребёнком панели: поверх металла, но ПОД полосками (они добавляются позже).
	if not Style.TOY:
		var low_dmg = HudDamage.new()
		low_dmg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		low_dmg.clip_contents = true
		panel.add_child(low_dmg)
		low_dmg.level = Profile.threat / 100.0
	rows.add_theme_constant_override("separation", 2)   # ИЗМЕНЕНО 25.12, 02:00: −14 — опыт прижат к HP вплотную (картинки не налезают: между ними ~6 px)
	panel.add_child(rows)

	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 10)
	rows.add_child(xp_row)
	# Значок уровня: StyleBoxFlat с большим радиусом углов = «таблетка»
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(80, 40)
	badge.add_theme_stylebox_override("panel", UISkin.box("button_main", Vector4(14, 6, 14, 8)))   # ИЗМЕНЕНО (23:10)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.visible = false   # ИЗМЕНЕНО 03:30: значок скрыт — обе полоски во всю ширину, одна над другой
	xp_row.add_child(badge)
	level_badge = _make_label("Lv.1", 22)
	level_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(level_badge)
	# ИЗМЕНЕНО (23:10): полоска в нарисованной рамке, кристалл опыта — в круглом гнезде рамки
	var xp_parts := UISkin.framed_bar("bar_fill_xp", "icons/icon_xp_vaccine", 0.62, 0.9)   # ИЗМЕНЕНО 25.12, 02:10: тоньше, иконка меньше   # ИЗМЕНЕНО 23.12 00:50: опыт = шприц с вакциной
	xp_bar = xp_parts.bar
	xp_parts.holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_bar.value = 0.0
	xp_row.add_child(xp_parts.holder)
	xp_label = _bar_text(xp_bar, "XP", 30)   # ИЗМЕНЕНО 25.12, 02:10: полоска уменьшена в ~0.45 раза — шрифт 30 → на экране ≈ 13 px   # ИЗМЕНЕНО 03:30: было 22 — «слишком большие буквы»   # ИЗМЕНЕНО (02:25): крупнее для телефона

	# ИЗМЕНЕНО (решение Никиты 23:48): у стены — иконка башенки и надпись «HP», а не «СТЕНА»;
	# полоска зелёная (это жизнь), краснеет при малом HP (см. _on_gate_hp_changed)
	var gate_row := HBoxContainer.new()
	gate_row.add_theme_constant_override("separation", 10)
	rows.add_child(gate_row)
	var gate_parts := UISkin.framed_bar("bar_fill_hp", "icons/icon_wall_hp", 0.62, 0.9)   # ИЗМЕНЕНО 25.12, 02:10   # ИЗМЕНЕНО (23:10): башенка с сердцем
	gate_bar = gate_parts.bar
	gate_parts.holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gate_row.add_child(gate_parts.holder)
	gate_label = _bar_text(gate_bar, "HP  %d / %d" % [1000, 1000], 30)   # ИЗМЕНЕНО 03:30: 22 → 18

	# --- Центр: сообщения ---
	message_label = _make_label("", 46)
	ui.add_child(message_label)
	message_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	restart_button = Button.new()
	restart_button.text = tr("Restart")
	restart_button.add_theme_font_size_override("font_size", 40)
	ui.add_child(restart_button)
	restart_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	restart_button.offset_top = 120
	restart_button.offset_bottom = 200
	restart_button.offset_left = -150
	restart_button.offset_right = 150
	restart_button.visible = false
	restart_button.pressed.connect(_on_restart)
	UISkin.button(restart_button)         # ИЗМЕНЕНО (23:10)
	# ИЗМЕНЕНО: кнопка «В главное меню» под «Заново»
	menu_button = Button.new()
	menu_button.text = tr("Main menu")
	menu_button.add_theme_font_size_override("font_size", 36)
	ui.add_child(menu_button)
	menu_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu_button.offset_top = 220
	menu_button.offset_bottom = 290
	menu_button.offset_left = -150
	menu_button.offset_right = 150
	menu_button.visible = false
	menu_button.pressed.connect(_on_main_menu)
	UISkin.button(menu_button, "red")     # ИЗМЕНЕНО (23:10)

	# ИЗМЕНЕНО: нижняя панель с названиями ОТКЛЮЧЕНА — пока на стене башни, а не герои,
	# и HP рисуется прямо под каждой башней (hero.gd → _build_hp_bar).
	# Вернём панель, когда появятся герои: просто раскомментировать блок ниже (Ctrl+K в Godot).
	## --- Низ: панель 5 героев (в том же порядке, что на стене), под каждым HP ---
	## ИЗМЕНЕНО: это больше не кнопки, а просто карточки — героев не надо ставить.
	#var bottom := HBoxContainer.new()
	#ui.add_child(bottom)
	#bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	#bottom.offset_top = -150
	#bottom.offset_bottom = -24
	#bottom.offset_left = 12
	#bottom.offset_right = -12
	#bottom.add_theme_constant_override("separation", 8)
	#for i in HERO_X.size():
	#	var cell := VBoxContainer.new()
	#	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	#	bottom.add_child(cell)
	#	# Карточка: тёмный фон + латунная рамка + имя героя
	#	var card := PanelContainer.new()
	#	card.custom_minimum_size = Vector2(0, 90)
	#	var card_style := StyleBoxFlat.new()
	#	card_style.bg_color = Color(0.15, 0.12, 0.1, 0.85)
	#	card_style.border_color = Color(0.85, 0.65, 0.25)
	#	card_style.set_border_width_all(2)
	#	card_style.set_corner_radius_all(8)
	#	card.add_theme_stylebox_override("panel", card_style)
	#	cell.add_child(card)
	#	var label := _make_label("", 22)
	#	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	#	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	#	card.add_child(label)
	#	var bar := _make_bar(Color(0.3, 0.85, 0.35))
	#	bar.custom_minimum_size = Vector2(0, 18)
	#	cell.add_child(bar)
	#	hero_labels.append(label)
	#	hero_bars.append(bar)


func _make_label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", 8)               # чёрная обводка —
	label.add_theme_color_override("font_outline_color", Color.BLACK)  # текст читается на любом фоне
	return label


# Полоска: свой цвет заполнения через StyleBoxFlat.
# ИЗМЕНЕНО: скруглённые углы, тёмная «утопленная» подложка с рамкой — как прибор на котле.
func _make_bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.value = 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(8)
	fill.border_color = color.lightened(0.35)   # светлая кромка сверху — «блик»
	fill.border_width_top = 4
	fill.shadow_color = Color(0, 0, 0, 0.0)
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.06, 0.05, 0.04, 0.95)
	background.border_color = Color(0.82, 0.62, 0.26)   # ИЗМЕНЕНО (23:48): латунная рамка полоски
	background.set_border_width_all(3)
	background.shadow_color = Color(0, 0, 0, 0.5)       # мягкая тень под полоской — «объём»
	background.shadow_size = 4
	background.shadow_offset = Vector2(0, 2)
	background.set_corner_radius_all(8)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", background)
	return bar


# ИЗМЕНЕНО (новая функция): текст поверх полоски, по центру. Возвращает Label, чтобы менять текст.
func _bar_text(bar: ProgressBar, text: String, size: int) -> Label:
	var label := _make_label(text, size)
	# ИЗМЕНЕНО 25.12, 02:15: надпись кладём НЕ внутрь полоски, а рядом, ПОСЛЕ рамки — иначе рамка (она рисуется
	#   поверх полоски) закрывала тонкую надпись. Растягиваем её на ту же область, что и полоска.
	var host := bar.get_parent()
	host.add_child(label)
	label.anchor_left = bar.anchor_left
	label.anchor_right = bar.anchor_right
	label.anchor_top = bar.anchor_top
	label.anchor_bottom = bar.anchor_bottom
	label.offset_left = bar.offset_left
	label.offset_right = bar.offset_right
	label.offset_top = bar.offset_top - 8
	label.offset_bottom = bar.offset_bottom + 8
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


# ИЗМЕНЕНО (новая функция): стиль «латунной панели» — тёмный металл + латунная рамка + тень
# ИЗМЕНЕНО (23:10): панель — нарисованная доска с латунной рамкой (Skin)
func _brass_panel(padding: int, border: int) -> StyleBox:
	return UISkin.panel(true, Vector4(padding * 1.6 + 26, padding + 24, padding * 1.6 + 26, padding + 24))


# Обновить 5 карточек героев внизу
func _refresh_hero_panel() -> void:
	if hero_labels.is_empty():
		return  # ИЗМЕНЕНО: панель сейчас отключена (см. _build_ui)
	for i in roster.size():
		var data := roster[i]
		var hero_name: String = HERO_NAMES[data.kind]
		hero_bars[i].value = data.hp / data.max_hp * 100.0
		if data.alive:
			hero_labels[i].text = hero_name
			hero_labels[i].modulate = Color.WHITE
		else:
			hero_labels[i].text = "%s\n✖" % hero_name
			hero_labels[i].modulate = Color(0.7, 0.4, 0.4)


func _show_message(text: String, seconds: float) -> void:
	message_label.text = text
	message_label.modulate.a = 1.0
	if seconds > 0.0:
		var tween := message_label.create_tween()
		tween.tween_interval(seconds)
		tween.tween_property(message_label, "modulate:a", 0.0, 0.5)


func _process(_delta: float) -> void:
	fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
	_update_battle_camera(_delta)   # ИЗМЕНЕНО 24.12, 03:40: приближение/отдаление и сдвиг камеры в бою


# ===============================================================
# ИЗМЕНЕНО (20:04): ПОЛЕ теперь строит maps.gd — у каждой карты своё окружение.
# FOREST_EDGE_Z оставлен: дальний край поля (дальше него целиться пальцем нельзя).
# ===============================================================
const FOREST_EDGE_Z := -33.0


# ИЗМЕНЕНО (новая функция): «Steam Fog» — полупрозрачная белая пелена над полем + замедление
func _set_fog(on: bool) -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.slow_mult = 0.5 if on else 1.0
	if _fog_mesh == null:
		_fog_mesh = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(30, 36)
		_fog_mesh.mesh = plane
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.9, 0.92, 0.95, 0.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fog_mesh.material_override = mat
		_fog_mesh.position = Vector3(0, 1.2, -15)
		add_child(_fog_mesh)
	var mat: StandardMaterial3D = _fog_mesh.material_override
	create_tween().tween_property(mat, "albedo_color:a", 0.35 if on else 0.0, 0.6)  # твин живёт на узле, материал — просто цель


# ===============================================================
# ИЗМЕНЕНО (новый раздел): РУЧНОЕ УПРАВЛЕНИЕ ГЛАВНОЙ ПУШКОЙ
# Палец на поле → пушка поворачивается туда и стреляет в эту точку, пока палец прижат.
# Отпустил → пушка снова стреляет сама. Кольцо-прицел + пунктир полёта ядра.
# ===============================================================
const ARC_DOTS := 10


func _build_reticle() -> void:
	_reticle = Node3D.new()
	add_child(_reticle)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.0   # ИЗМЕНЕНО: кольцо радиусом 1 м, растягиваем до сплэша главной пушки
	torus.rings = 24
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.4, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.position.y = 0.08
	_reticle.add_child(ring)
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.12
	dot_mesh.height = 0.24
	dot_mesh.radial_segments = 6
	dot_mesh.rings = 3
	for k in ARC_DOTS:
		var dot := MeshInstance3D.new()
		dot.mesh = dot_mesh
		dot.material_override = mat
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dot)
		_arc_dots.append(dot)
	_show_reticle(false)


func _show_reticle(on: bool) -> void:
	_reticle.visible = on
	for dot in _arc_dots:
		dot.visible = on


# _unhandled_input: сюда приходят только нажатия, которые НЕ забрал интерфейс
# (кнопки, карты, тестер-панель). Поэтому тап по кнопке не стреляет.
func _unhandled_input(event: InputEvent) -> void:
	if game_over or get_tree().paused:
		return
	if _camera_input(event):        # ИЗМЕНЕНО 24.12, 03:40: колесо / щипок / два пальца — камера, не прицел
		return
	if event is InputEventScreenTouch:
		if event.pressed and _aim_touch == -1:
			var point = _ground_point(event.position)
			if point != null:
				_aim_touch = event.index
				_set_manual_point(point)
		elif not event.pressed and event.index == _aim_touch:
			_aim_touch = -1
			_set_manual_point(null)
	elif event is InputEventScreenDrag and event.index == _aim_touch:
		var point = _ground_point(event.position)
		if point != null:
			_set_manual_point(point)


# Луч из камеры через точку экрана → пересечение с землёй (y = 0).
# null — если попали в стену/рядом со стеной (там тап = тултип башни) или за лес.
func _ground_point(screen_pos: Vector2):
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if dir.y >= 0.0:
		return null   # луч смотрит вверх — земли нет
	var t := -origin.y / dir.y          # сколько пройти по лучу до y = 0
	var p := origin + dir * t
	if p.z > _arc_z(p.x, ARC_R) - AIM_MIN_DIST_FROM_WALL or p.z < FOREST_EDGE_Z:
		return null
	return p


func _set_manual_point(point) -> void:
	var main = roster[MAIN_SLOT].node if roster.size() > MAIN_SLOT else null
	if is_instance_valid(main):
		main.manual_point = point
	_show_reticle(point != null)
	if point != null:
		_reticle.position = point
		var splash: float = main.get_splash_radius() if is_instance_valid(main) else 1.4
		_reticle.scale = Vector3(splash, 1.0, splash)   # ИЗМЕНЕНО: кольцо = реальный радиус сплэша
		_update_arc_dots(point)


# Пунктир: та же парабола, что у ядра в shot.gd (высота = 4·h·s·(1−s))
func _update_arc_dots(point: Vector3) -> void:
	var start := _slot_position(MAIN_SLOT) + Vector3(0, 1.6, 0)
	var height := maxf(start.distance_to(point) * 0.22, 0.8)   # 0.22 = arc_factor ядра
	for k in ARC_DOTS:
		var s := float(k + 1) / (ARC_DOTS + 1)
		var p := start.lerp(point, s)
		p.y += 4.0 * height * s * (1.0 - s)
		_arc_dots[k].position = p


# ===============================================================
# ИЗМЕНЕНО (новый раздел): API ДЛЯ ТЕСТЕР-ПАНЕЛИ (dev_panel.gd вызывает эти функции)
# ===============================================================
func dev_level_up() -> void:
	_add_xp(xp_to_next - xp + 0.001)


func dev_add_xp(amount: int) -> void:
	_add_xp(float(amount))


# Выдать конкретную карту — как будто её выбрали на экране карт
func dev_give_card(card_id: String) -> void:
	var card: Dictionary = Cards.CARDS[card_id]
	if card.target == "build" and Cards.build_spots(card.build, _gun_slots()).is_empty():
		_show_message(tr("No free slot"), 1.0)
		return
	if not Cards.is_available(card_id, _alive_towers(), castle_taken, _gun_slots()):
		_show_message(tr("Card not available now"), 1.0)
		return
	pending_cards += 1
	get_tree().paused = true
	current_offer = [card_id]   # «Back to cards» покажет эту же карту
	_on_card_picked(card_id)


func dev_start_wave() -> void:
	if not wave_active:
		between_timer = 0.0


func dev_spawn(count: int, kind: String = "") -> void:
	for k in count:
		_spawn_enemy(kind)


func dev_heal_wall() -> void:
	gate.heal(10000.0)


func dev_kill_all() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.take_damage(1000000.0, "dev")


func dev_toggle_god() -> bool:
	god_mode = not god_mode
	gate.set_shield(god_mode or shield_timer > 0.0)
	_tick_bonuses(0.0)
	return god_mode


func dev_set_time_scale(value: float) -> void:
	Engine.time_scale = value


# ИЗМЕНЕНО (новая функция): плавно довести полоску до value за time секунд.
# Старый твин этой полоски останавливаем — иначе два твина «дерутся» за одно значение.
var _bar_tweens := {}


func _smooth_bar(bar: ProgressBar, value: float, time: float, then: Callable = Callable()) -> void:
	if _bar_tweens.has(bar) and _bar_tweens[bar].is_valid():
		_bar_tweens[bar].kill()
	var tween := bar.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)   # двигается и во время паузы (экран карт)
	tween.tween_property(bar, "value", value, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if then.is_valid():
		tween.tween_callback(then)
	_bar_tweens[bar] = tween



# ===============================================================
# ИЗМЕНЕНО (решение Никиты 21.12, 23:35): ПЯТНА БОЯ (картинки ChatGPT) — кровь, воронки, копоть, трещины.
# Плоский квадрат с прозрачной картинкой (TexLib.decal), повёрнут случайно. Через DECAL_LIFE секунд
# пятно плавно «уходит» (сжимается) — поле не превращается в сплошную кашу. Больше MAX_DECALS —
# самое старое убираем сразу (на телефоне каждое пятно — лишняя отрисовка).
# ===============================================================
const DECAL_LIFE := 25.0
const MAX_DECALS := 30
var _decals: Array = []
var _cracks_shown := 0          # сколько «порогов» HP стены уже отмечено трещинами


# ИЗМЕНЕНО 28.12.2026, 19:00 (Никита: «эффекты то видны, то нет»): ПЯТНА БОЯ (воронки, копоть, кровь) мигали по двум причинам:
#   1) на дороге они ложились ПОД асфальт (асфальт 9 см, пятно 5 см) — теперь высота берётся от пола в этой точке (floor_y);
#   2) прозрачные пятна на одной высоте «спорили», какое рисовать сверху (порядок мог меняться от кадра к кадру — мигание).
#      Теперь каждое новое пятно чуть выше прошлого (+1 мм, по кругу 40 слоёв) и с бо́льшим sorting_offset — новое всегда сверху.
var _decal_seq := 0

func _battle_decal(name: String, pos: Vector3, size: float, life: float = DECAL_LIFE) -> void:
	_decal_seq += 1
	var layer := float(_decal_seq % 40) * 0.001
	var on_floor := pos.y < 0.5                        # на стене (трещины) высоту не трогаем
	var at := Vector3(pos.x, Maps.floor_y(pos) + 0.02 + layer, pos.z) if on_floor else pos
	var d := TexLib.decal(name, at, size, randf() * TAU)
	d.sorting_offset = float(_decal_seq % 40) * 0.01
	add_child(d)
	d.scale = Vector3(0.2, 1, 0.2)
	var tw := d.create_tween()
	tw.tween_property(d, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if life > 0.0:
		tw.tween_interval(life)
		tw.tween_property(d, "scale", Vector3(0.01, 1, 0.01), 3.0)
		tw.tween_callback(d.queue_free)
	_decals.append(d)
	_decals = _decals.filter(func(x): return is_instance_valid(x))
	while _decals.size() > MAX_DECALS:
		var old: Node3D = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


# ТРЕЩИНЫ НА СТЕНЕ: каждый раз, когда HP стены падает ниже 80%, 60%, 40%, 20% — на верхе стены
# (на настиле, его видно камерой) появляются трещина и копоть в случайном месте. До конца забега
# не исчезают — стена «помнит» удары (а вмятины от ядер затягиваются отдельно, см. effects.gd).
func _update_wall_cracks(ratio: float) -> void:
	return   # ИЗМЕНЕНО 22.12, 04:50 (Никита: «вмятины на стене выглядят плохо — убрать»): трещин и копоти на стене больше нет
	var thresholds := [0.8, 0.6, 0.4, 0.2]
	while _cracks_shown < thresholds.size() and ratio < thresholds[_cracks_shown]:
		_cracks_shown += 1
		for k in _cracks_shown:                                   # чем ниже HP — тем больше трещин сразу
			var x := randf_range(-7.0, 7.0)
			var z := _arc_z(x, ARC_R) + randf_range(-0.4, 0.4)
			_battle_decal("crack", Vector3(x, WALL_TOP + 0.08, z), randf_range(1.4, 2.2), 0.0)
		if _cracks_shown >= 2:
			var sx := randf_range(-7.0, 7.0)
			_battle_decal("soot", Vector3(sx, WALL_TOP + 0.09, _arc_z(sx, ARC_R)), 2.0, 0.0)



func _merge_static() -> void:
	var total: int = preload("res://scripts/castle/mesh_merge.gd").merge_top(self)
	print("Бой: склеено неподвижных деталей: ", total)
	# ИЗМЕНЕНО 24.12, 19:10: рельеф (карты нормалей) всем материалам с текстурами — см. look.gd
	print("Бой: рельеф у материалов: ", Look.add_normals(self))


# ===============================================================
# ИЗМЕНЕНО 22.12, 03:30 (отзыв Никиты: «стену в бою — ниже, до окна с HP и опытом»).
# Телефоны разной высоты (16:9, 20:9…): экран вытягивается вверх-вниз, а стена оставалась
# на месте → между стеной и панелью была пустота. Теперь камера САМА сдвигает картинку
# (v_offset — сдвиг вверх/вниз без поворота), чтобы низ стены стоял прямо над панелью.
# Как: берём точки низа стены, смотрим где они на экране (unproject_position),
# и подбираем v_offset методом «пробного шага» (сдвинули на 0.1 → увидели, на сколько пикселей
# съехало → значит, на сколько надо сдвинуть всего). 3 повтора — и попали точно.
# ===============================================================
func _fit_wall_to_panel() -> void:
	await get_tree().process_frame      # ждём 2 кадра: панель должна получить свой размер
	await get_tree().process_frame
	if _bottom_panel == null:
		return
	var goal_y: float = _bottom_panel.global_position.y - 4.0   # низ стены — на 4 px выше панели
	for i in 3:
		var y0 := _wall_bottom_y()
		camera.v_offset = _cam_v_base + 0.1
		var y1 := _wall_bottom_y()
		var px_per_unit := (y1 - y0) / 0.1
		if absf(px_per_unit) < 0.001:
			break
		_cam_v_base += (goal_y - y0) / px_per_unit
		camera.v_offset = _cam_v_base
	camera.v_offset = _cam_v_base


# Самая нижняя точка стены на экране (по нескольким точкам вдоль дуги, внутренняя сторона)
func _wall_bottom_y() -> float:
	var lowest := 0.0
	for k in 7:
		var x := -9.0 + k * 3.0
		var p := Vector3(x, 0.0, _arc_z(x, ARC_R - WALL_HALF_DEPTH))
		lowest = maxf(lowest, camera.unproject_position(p).y)
	return lowest


# ИЗМЕНЕНО (23.12 18:35): НОВАЯ функция — камера под любую форму экрана.
# Проблема: камера держит ШИРИНУ (keep_aspect = KEEP_WIDTH, угол 38° по горизонтали). На телефоне
#   (экран высокий) это правильно. На ПК окно широкое — 38° растягиваются на всю ширину, а по высоте
#   остаётся совсем узкая полоска: видно стену, а поле, откуда идёт волна, срезано сверху.
# Решение: если экран шире телефонного (720:1280), держим ВЫСОТУ — и ставим такой вертикальный угол,
#   какой был бы на телефоне. Тогда по вертикали видно ровно то же, что на телефоне, а по бокам — больше.
# Формула: вертикальный угол = 2·atan(tan(горизонтальный/2) / (ширина/высота)), для 38° и 0.5625 ≈ 63°.
const CAM_FOV_PORTRAIT := 38.0
const BASE_ASPECT := 720.0 / 1280.0

func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.y <= 0.0:
		return
	if size.x / size.y > BASE_ASPECT:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(CAM_FOV_PORTRAIT * 0.5)) / BASE_ASPECT))
	else:
		camera.keep_aspect = Camera3D.KEEP_WIDTH
		camera.fov = CAM_FOV_PORTRAIT


# ===============================================================
# ИЗМЕНЕНО 23.12, 23:55: БОНУСЫ НОВЫХ ЗДАНИЙ АВАНПОСТА (уровни — в Profile, см. profile.gd)
# ===============================================================
var _airstrike_button: Button
var _ui_layer: CanvasLayer            # слой интерфейса боя (создаётся в _build_ui)
var _airstrike_used := false

func _apply_base_buildings() -> void:
	# РАДИОВЫШКА: +1 переброс карт за уровень
	rerolls_left += Profile.radio_rerolls()
	# СКЛАД ВООРУЖЕНИЯ: на пустых местах стены сразу стоит 1 (или 2) случайных турели.
	# Берём все карты «построить башню» (у них есть поле build — вид башни), выбираем случайную.
	var count: int = Profile.armory_towers()
	if count > 0:
		var kinds: Array = []
		for id in Cards.CARDS:
			if Cards.CARDS[id].has("build"):
				kinds.append(Cards.CARDS[id].build)
		var empty: Array = GUN_SLOTS.filter(func(i): return not roster[i].alive)
		empty.shuffle()
		for k in mini(count, empty.size()):
			_replace_slot(empty[k], kinds.pick_random())
	# ВЕРТОЛЁТНАЯ ПЛОЩАДКА: кнопка «Авиаудар» (один раз за бой)
	if Profile.helipad_strike() > 0.0:
		_airstrike_button = Button.new()
		_airstrike_button.text = tr("Air strike")
		_airstrike_button.custom_minimum_size = Vector2(170, 64)
		_airstrike_button.add_theme_font_size_override("font_size", 22)
		UISkin.button(_airstrike_button, "red")
		_airstrike_button.position = Vector2(536, GameMenu.TOP_BAR_H + 82)   # ИЗМЕНЕНО 28.12.2026, 18:50: под кнопкой скорости, от низа панели
		_airstrike_button.pressed.connect(_on_airstrike)
		_ui_layer.add_child(_airstrike_button)


# ===============================================================
# ИЗМЕНЕНО 26.12, 00:50: УСИЛИТЕЛИ НА ОДИН БОЙ (куплены в магазине). Кнопки слева; нажал — усилитель тратится и действует до конца боя.
#   Почему кнопкой, а не сразу в начале: игрок сам решает, нужен ли он в этом бою, и ничего не тратится зря.
#     xp     — весь опыт ×2;   reroll — +3 перекрутки карт;   second — если стену сломают, она один раз восстановится.
# ===============================================================
var _boost_xp := 1.0
var _second_chance := false

func _build_boosters() -> void:
	var row := 0
	for id in Profile.BOOSTERS:
		if Profile.boosters.get(id, 0) <= 0:
			continue                       # нет в запасе — нет и кнопки
		var b := RoundButton.new(84.0)
		b.icon_tex = load("res://assets/ui/shop/boost_%s.png" % id)
		b.badge = str(Profile.boosters[id])
		b.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		b.position = Vector2(12, 34 + row * 94)
		b.pressed.connect(_on_booster.bind(id, b))
		_ui_layer.add_child(b)
		row += 1


func _on_booster(id: String, b: Control) -> void:
	if game_over or not Profile.use_booster(id):
		return
	b.queue_free()                         # один такой усилитель за бой: кнопка исчезает, даже если в запасе есть ещё
	Effects.play_sound("new_level")
	match id:
		"xp":
			_boost_xp = 2.0
			_show_message(tr("BOOST_XP_ON"), 1.6)
		"reroll":
			rerolls_left += 3
			_show_message(tr("BOOST_REROLL_ON"), 1.6)
		"second":
			_second_chance = true
			_show_message(tr("BOOST_SECOND_ON"), 1.6)


# Стена сломана, но «Второй шанс» включён: половина HP обратно, а зомби у стены отбрасывает
func _revive_wall() -> void:
	gate._is_destroyed = false
	gate.heal(gate.max_hp * 0.5)
	Effects.play_sound("build")
	_shake_camera(0.4, 0.7)
	_show_message(tr("Second chance"), 2.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.position.z > -4.0:
			e.stun(1.5)
			e.knock_back(6.0)


# Авиаудар: каждый зомби на поле теряет долю своего ПОЛНОГО здоровья (40/55/70% по уровню площадки).
# Взрывы рисуем не над всеми (на телефоне это дорого), а над первыми 12 — этого хватает для картинки.
func _on_airstrike() -> void:
	if _airstrike_used:
		return
	var enemies := get_tree().get_nodes_in_group("enemies")
	if enemies.is_empty():
		return                                    # пустое поле — удар не тратим
	_airstrike_used = true
	_airstrike_button.disabled = true
	var frac: float = Profile.helipad_strike()
	var shown := 0
	for e in enemies:
		if not is_instance_valid(e):
			continue
		if shown < 12:
			Effects.explosion(self, e.global_position, 2.5)
			shown += 1
		e.take_damage(e.max_hp * frac, "airstrike")
	_shake_camera(0.35, 0.6)
	_show_message(tr("Air strike!"), 1.6)



# ===============================================================
# ИЗМЕНЕНО 24.12, 03:40 (Никита: «приближать и отдалять в бою, как на базе, но не очень близко»):
# КАМЕРА БОЯ. Один палец по-прежнему ЦЕЛИТ главную пушку, поэтому камерой управляем так:
#   • телефон: ДВА пальца — развёл/свёл = приближение/отдаление, повёл двумя пальцами = сдвиг вида;
#   • компьютер: колесо мыши = приближение, правая кнопка + движение = сдвиг; щипок на тачпаде тоже работает.
# Как устроено: камера всегда смотрит на точку _cam_target с одного и того же направления (как в начале
#   боя), а расстояние до неё = исходное × _cam_zoom. Меньше 1 — ближе. Цель (_goal_*) меняется сразу,
#   а сама камера плавно догоняет её (lerp) — без рывков.
# Пределы: ближе 0.6 не подпускаем (Никита: «не очень-очень близко»), дальше 1.3 не отпускаем;
#   сдвиг — в пределах поля боя, чтобы не уехать в пустоту.
# ===============================================================
# ИЗМЕНЕНО 29.12.2026 (Никита: «ограничить карту, приблизить камеру на 30 %, чтобы не поднималась»):
#   Было: камера на (0, 27.5, 16), отдалять до ×1.3, двигать на 10 м вбок и назад за стену.
#   Стало: камера на 13 % ближе (на том же луче к центру поля) — стена ровно во всю ширину экрана, все гнёзда для
#   пушек видны. Пальцами — приблизить до ×0.805 (это и есть 30 % от старого), отдалить дальше обычного — нельзя.
#   Двигать — только по полю: ±3 м вбок, вперёд до дальнего края, назад — не дальше стены (за ней туман).
const CAM_HOME_TARGET := Vector3(0, 0, -9)
# 0.87 подобрано по стене: стена (x −15…+15) ровно во всю ширину экрана. Стена ближе к камере, чем центр поля,
#   поэтому при приближении растёт сильнее всего — с 0.8 крайние гнёзда уже обрезались краем экрана.
const CAM_HOME_POS := CAM_HOME_TARGET + Vector3(0, 27.5, 25) * 0.87   # было (0, 27.5, 16)
const CAM_ZOOM_MIN := 0.805     # 0.87 × 0.805 = 0.7 → на 30 % ближе старого вида
const CAM_ZOOM_MAX := 1.0       # дальше обычного вида не отпускаем
const CAM_PAN_X := 3.0
const CAM_PAN_Z_MIN := -22.0
const CAM_PAN_Z_MAX := -9.0
var _cam_zoom := 1.0
var _cam_goal_zoom := 1.0
var _cam_target := CAM_HOME_TARGET
var _cam_goal_target := CAM_HOME_TARGET
var _cam_touches := {}             # номер пальца → где он сейчас
var _cam_pinch_start := 0.0
var _cam_zoom_start := 1.0
var _cam_mid_prev := Vector2.ZERO


func _camera_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_set_zoom(_cam_goal_zoom * 0.9)
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_set_zoom(_cam_goal_zoom * 1.1)
			return true
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		_cam_pan(event.relative)
		return true
	if event is InputEventMagnifyGesture:
		_cam_set_zoom(_cam_goal_zoom / event.factor)
		return true
	if event is InputEventScreenTouch:
		if event.pressed:
			_cam_touches[event.index] = event.position
			if _cam_touches.size() == 2:
				# второй палец — это жест камеры: прицел первого пальца отменяем
				_aim_touch = -1
				_set_manual_point(null)
				_cam_pinch_start = _cam_pinch_dist()
				_cam_zoom_start = _cam_goal_zoom
				_cam_mid_prev = _cam_mid()
				return true
		else:
			var was_two := _cam_touches.size() >= 2
			_cam_touches.erase(event.index)
			if was_two:
				return true                      # отпустили один из двух пальцев — не стреляем
		return false
	if event is InputEventScreenDrag and _cam_touches.has(event.index):
		_cam_touches[event.index] = event.position
		if _cam_touches.size() >= 2:
			# пальцы разошлись вдвое → камера вдвое ближе
			_cam_set_zoom(_cam_zoom_start * _cam_pinch_start / maxf(_cam_pinch_dist(), 1.0))
			var mid := _cam_mid()
			_cam_pan(mid - _cam_mid_prev)
			_cam_mid_prev = mid
			return true
	return false


func _cam_pinch_dist() -> float:
	var pts: Array = _cam_touches.values()
	return (pts[0] as Vector2).distance_to(pts[1]) if pts.size() >= 2 else 0.0


func _cam_mid() -> Vector2:
	var pts: Array = _cam_touches.values()
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) / 2.0 if pts.size() >= 2 else Vector2.ZERO


func _cam_set_zoom(z: float) -> void:
	_cam_goal_zoom = clampf(z, CAM_ZOOM_MIN, CAM_ZOOM_MAX)


# Сдвиг: тянешь картинку пальцами — земля едет за пальцами, значит цель камеры — в обратную сторону.
# Сколько метров на пиксель: чем ближе камера, тем меньше (умножаем на зум).
func _cam_pan(relative: Vector2) -> void:
	var px_to_m := 0.045 * _cam_zoom
	_cam_goal_target.x = clampf(_cam_goal_target.x - relative.x * px_to_m, -CAM_PAN_X, CAM_PAN_X)
	_cam_goal_target.z = clampf(_cam_goal_target.z - relative.y * px_to_m * 1.4, CAM_PAN_Z_MIN, CAM_PAN_Z_MAX)


# ИЗМЕНЕНО 25.12, 00:40 (Никита: «приблизил, поднялся уровень — выбираю из 3 навыков, а увеличение остаётся;
#   должно само вернуться в обычный экран, чтобы видеть, куда ставить пушку»).
#   Игра на паузе (экран карт), поэтому плавный подлёт камеры (_update_battle_camera) не работает —
#   ставим камеру в «домашнее» положение СРАЗУ: зум 1, цель — центр поля.
func _cam_reset_now() -> void:
	_cam_zoom = 1.0
	_cam_goal_zoom = 1.0
	_cam_target = CAM_HOME_TARGET
	_cam_goal_target = CAM_HOME_TARGET
	camera.look_at_from_position(CAM_HOME_TARGET + (CAM_HOME_POS - CAM_HOME_TARGET), CAM_HOME_TARGET, Vector3.UP)


func _update_battle_camera(delta: float) -> void:
	var k := minf(1.0, delta * 10.0)
	if absf(_cam_zoom - _cam_goal_zoom) < 0.0005 and _cam_target.distance_to(_cam_goal_target) < 0.002:
		return                                   # камера на месте — не трогаем (и тряска экрана не мешается)
	_cam_zoom = lerpf(_cam_zoom, _cam_goal_zoom, k)
	_cam_target = _cam_target.lerp(_cam_goal_target, k)
	var offset := (CAM_HOME_POS - CAM_HOME_TARGET) * _cam_zoom
	camera.look_at_from_position(_cam_target + offset, _cam_target, Vector3.UP)



# ===============================================================
# ИЗМЕНЕНО 24.12, 02:15 (Никита: «проверь, все ли иконки ChatGPT поставил»): портреты зомби
#   (assets/ui/icons/enemy_*.png) лежали без дела. Теперь, когда вид зомби впервые выходит в бою,
#   под верхней панелью появляется табличка: портрет + «Новый враг: Громила» и через 2.5 с тает.
# ===============================================================
const ENEMY_ICONS := {"goblin": "enemy_runner", "orc": "enemy_infected", "cyclops": "enemy_brute",
	"golem": "enemy_armored", "harpy": "enemy_flyer", "catapult": "enemy_spitter", "trebuchet": "enemy_bloater"}
const ENEMY_NAMES := {"goblin": "Runner", "orc": "Infected", "cyclops": "Brute", "golem": "Armored",
	"harpy": "Flyer", "catapult": "Spitter", "trebuchet": "Bloater"}

func _announce_enemy(kind: String) -> void:
	if not ENEMY_ICONS.has(kind):
		return
	if game_over:
		return   # ИЗМЕНЕНО 28.12.2026, 21:20: бой окончен — табличка не нужна (наезжала на ленту «Победа»)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _brass_panel(14, 3))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_to_group("enemy_announce")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(UISkin.icon(ENEMY_ICONS[kind], 84))
	var l := _make_label(tr("New enemy:") + "\n" + tr(ENEMY_NAMES[kind]), 26)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	message_label.get_parent().add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.position.y = GameMenu.TOP_BAR_H + 70
	panel.position.x = (get_viewport().get_visible_rect().size.x - panel.get_combined_minimum_size().x) / 2.0
	var t := panel.create_tween()
	t.tween_interval(2.5)
	t.tween_property(panel, "modulate:a", 0.0, 0.5)
	t.tween_callback(panel.queue_free)



# ===============================================================
# ИЗМЕНЕНО 24.12, 02:50 (Никита: «"Мёртвый пригород" и "Волна 1/10" — на отдельных табличках,
#   прикованных к панели клипсами»):
#   табличка = PanelContainer с тёмной металлической плашкой (скруглённая, с рамкой и тенью);
#   сверху — две латунные КЛИПСЫ: прямоугольная скоба, заходящая на табличку, и болт-заклёпка в ней.
#   Клипсы — дети таблички, но рисуются чуть выше её края (position.y < 0) — будто прижимают к панели.
# ===============================================================
# ИЗМЕНЕНО 24.12, 22:10: clips = false — табличка без двух жёлтых клипс сверху
func _clip_plate(content: Control, clips: bool = true) -> Control:
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.13, 0.14, 0.13, 0.92)
	st.set_corner_radius_all(6)
	st.border_color = Color(0.36, 0.34, 0.3)
	st.set_border_width_all(2)
	st.shadow_color = Color(0, 0, 0, 0.55)
	st.shadow_size = 4
	st.shadow_offset = Vector2(0, 3)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 7
	st.content_margin_bottom = 6
	plate.add_theme_stylebox_override("panel", st)
	plate.add_child(content)
	# PanelContainer растягивает ВСЕХ своих детей на всю табличку — поэтому клипсы кладём в отдельный
	#   «прозрачный слой» (обычный Control): его растянет, а клипсы внутри останутся на своих местах.
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(overlay)
	# ИЗМЕНЕНО 24.12, 04:20 (Никита: «и на табличке, где карта, — царапины, дырки, кровь»): следы по краям таблички
	var marks = HudDamage.new()
	marks.avoid_center = true
	overlay.add_child(marks)
	marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marks.level = maxf(Profile.threat / 100.0, 0.3)
	_plate_marks.append(marks)
	for side in ([0.0, 1.0] if clips else []):
		var clip := Panel.new()
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(0.7, 0.56, 0.28)
		cs.set_corner_radius_all(3)
		cs.border_color = Color(0.35, 0.26, 0.1)
		cs.set_border_width_all(2)
		clip.add_theme_stylebox_override("panel", cs)
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.size = Vector2(16, 20)
		clip.anchor_left = side
		clip.anchor_right = side
		clip.position = Vector2((4.0 if side == 0.0 else -20.0), -16.0)   # над верхним краем таблички
		overlay.add_child(clip)
		var bolt := Panel.new()
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.25, 0.22, 0.18)
		bs.set_corner_radius_all(4)
		bolt.add_theme_stylebox_override("panel", bs)
		bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bolt.size = Vector2(7, 7)
		bolt.position = Vector2(4.5, 4)
		clip.add_child(bolt)
	return plate



# ===============================================================
# ИЗМЕНЕНО 24.12, 03:25 (Никита: «зомби залезли под самые ворота, и их никто не может убить — так плохо.
#   На воротах поставь колья, чтобы прямо видно было»).
# ПОЧЕМУ так было: у стены — «мёртвая зона»: башни не наклоняют стволы вниз, а разрядник у подножия
#   теперь работает только под живой башней. Под пустым местом зомби бил стену вечно.
# КОЛЬЯ: ряд заострённых брёвен перед всей стеной, наклонены наружу (к полю), парами крест-накрест.
#   Каждую секунду все наземные зомби, упёршиеся в стену, получают урон = 6 % своего полного здоровья
#   (так колья одинаково опасны и на 1-й, и на 14-й волне: любой зомби у стены умирает примерно за 16 с,
#   а башни и разрядники ускоряют это). Цифра урона — серая (как у карты «Шипы»).
# Рисуются ОДНИМ MultiMesh: 1 команда отрисовки на все колья.
# ===============================================================
const STAKE_SHARE := 0.06      # доля полного здоровья в секунду
var _stake_t := 0.0

func _build_stakes() -> void:
	var stake := CylinderMesh.new()
	stake.top_radius = 0.0          # острие
	stake.bottom_radius = 0.09
	stake.height = 1.7
	stake.radial_segments = 6
	stake.rings = 1
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.26, 0.17)
	wood.roughness = 1.0
	stake.material = wood
	var xs: Array = []
	var x := -SPAWN_HALF_WIDTH - 3.0
	while x <= SPAWN_HALF_WIDTH + 3.0:
		xs.append(x)
		x += 0.55
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stake
	mm.instance_count = xs.size() * 2
	var i := 0
	for k in xs.size():
		var sx: float = xs[k]
		var z := _enemy_stop_z(sx) + 0.35          # чуть ближе к стене, чем встают зомби — они «в кольях»
		var tang := Vector3(1, 0, 0)
		for lean in [-0.45, 0.45]:                  # пара крест-накрест
			var b := Basis()
			b = b.rotated(Vector3(1, 0, 0), -0.75)   # наклон наружу (к полю, −Z)
			b = b.rotated(Vector3(0, 1, 0), lean + randf_range(-0.12, 0.12))
			var pos := Vector3(sx + randf_range(-0.08, 0.08), 0.55, z)
			mm.set_instance_transform(i, Transform3D(b, pos))
			i += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	add_child(node)


# АКТИВНЫЕ ШИПЫ У СТЕНЫ (ИЗМЕНЕНО 26.12.2026, 13:25; Никита: «возле ворот нужна активная защита, чтобы через время они подыхали»).
#   Раньше колья просто тихо снимали 6 % в секунду — этого не было видно. Теперь раз в SPIKE_EVERY секунд из земли вдоль всей
#   стены выскакивают стальные шипы и бьют всех, кто стоит вплотную: 22 % здоровья (бронированных — 9 %).
#   В среднем это те же 5–6 % в секунду, баланс не меняется, но удар видно и слышно.
#   Мастерская ускоряет механизм: −0.3 с за каждый её уровень.
const SPIKE_EVERY := 4.2
var _spikes: MultiMeshInstance3D

var _groan_t := 2.0

func _stakes_tick(delta: float) -> void:
	_stake_t += delta
	if _stake_t < maxf(SPIKE_EVERY - 0.3 * Profile.building_level("workshop"), 2.4):
		return
	var targets: Array = get_tree().get_nodes_in_group("enemies").filter(func(e): return not e.get("flying") and e.get("_at_gate"))
	if targets.is_empty():
		return                                    # никого у стены — механизм заряжен и ждёт
	_stake_t = 0.0
	_spikes_up()
	for e in targets:
		e.take_damage(e.max_hp * (0.09 if e.get("kind") == "golem" else 0.22), "spikes")
		Effects.burst(self, e.global_position + Vector3(0, 0.5, 0), Color(0.45, 0.02, 0.03), 5, 0.09)


# Шипы выскакивают за 0.07 с, стоят 0.35 с и уходят в землю. Все сразу — один MultiMesh (одна команда видеокарте).
func _spikes_up() -> void:
	if _spikes == null:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.13
		cone.height = 1.5
		cone.radial_segments = 5
		cone.rings = 1
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.62, 0.64, 0.68)
		steel.metallic = 0.4
		steel.roughness = 0.45
		cone.material = steel
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cone
		var n := int((SPAWN_HALF_WIDTH + 3.0) * 2.0 / 0.45)
		mm.instance_count = n * 2
		for i in n * 2:
			var sx := -SPAWN_HALF_WIDTH - 3.0 + (i / 2) * 0.45 + (0.22 if i % 2 else 0.0)
			var b := Basis(Vector3.RIGHT, randf_range(-0.45, -0.1)).rotated(Vector3.UP, randf_range(-0.3, 0.3))
			mm.set_instance_transform(i, Transform3D(b, Vector3(sx, 0.6, _enemy_stop_z(sx) - (0.55 if i % 2 else 0.05))))
		_spikes = MultiMeshInstance3D.new()
		_spikes.multimesh = mm
		_spikes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_spikes)
	_spikes.position.y = -1.6
	_spikes.visible = true
	Effects.play_sound("spikes")
	var tw := _spikes.create_tween()
	tw.tween_property(_spikes, "position:y", 0.0, 0.07)
	tw.tween_interval(0.35)
	tw.tween_property(_spikes, "position:y", -1.6, 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _spikes.visible = false)


# По стене ударили: пыль у ворот и совсем лёгкая дрожь камеры (стена при этом неподвижна, см. gate.gd)
func _on_gate_bumped() -> void:
	Effects.puff(self, Vector3(randf_range(-2.5, 2.5), 0.8, _enemy_stop_z(0.0) + 0.4), Vector3.UP, Color(0.6, 0.57, 0.52), 4, 0.25, 0.7)


# ИЗМЕНЕНО 25.12, 11:40 — НОВЫЕ ФУНКЦИИ этапа «сок».

# CanvasLayer, в котором лежит интерфейс (полоска опыта). Шарики и надписи кладём туда же,
# чтобы они рисовались поверх 3D-мира, но вместе с остальным HUD.
func _hud_layer() -> Node:
	var n: Node = xp_bar
	while n and not (n is CanvasLayer):
		n = n.get_parent()
	return n if n else self


# Убит зомби: 1) шарики опыта летят из тела в полоску (крупный монстр — больше шариков);
# 2) серия: если убил быстрее чем за COMBO_WINDOW после прошлого — счётчик растёт, с 3-х показываем «×N».
func _juice_kill(enemy) -> void:
	var p: Vector3 = enemy.global_position + Vector3(0, 1.0, 0)
	if camera and not camera.is_position_behind(p):
		# ИЗМЕНЕНО 28.12.2026 (Никита: «не мячики — надпись XP, которая летит к тебе»): вместо шариков —
		#   надпись «+N XP» вылетает из убитого и летит в полоску опыта; долетела — полоска «глотает».
		_fly_xp_text(camera.unproject_position(p), _kill_xp() * enemy.xp_mult)
	var now := Time.get_ticks_msec() / 1000.0
	_combo = _combo + 1 if now - _combo_last <= COMBO_WINDOW else 1
	_combo_last = now
	if _combo >= 3:
		# серия даёт КРЫШКИ (не опыт): с 3-го убийства +1 за каждое, с 10-го +2, с 20-го +3
		var bonus := 1 + int(_combo >= 10) + int(_combo >= 20)
		_combo_gold += bonus
		if camera and not camera.is_position_behind(p):
			Effects.float_text(self, p + Vector3(0, 1.2, 0), "+%d" % bonus, Color(1.0, 0.8, 0.3), 40)
		if is_instance_valid(_combo_label):
			_combo_label.queue_free()
		# цвет «накаляется» с ростом серии: жёлтый → оранжевый → красный
		var heat := clampf((_combo - 3) / 15.0, 0.0, 1.0)
		# ИЗМЕНЕНО 25.12, 19:30: счётчик на огненной плашке (arc_combo_badge); плашка растёт вместе с серией.
		#   Цифра светлая: на красной плашке красная цифра была бы не видна.
		var grow := 1.0 + mini(_combo, 20) * 0.02
		_combo_label = Juice.pop_label(_hud_layer(), "×%d" % _combo, roundi(46 * grow),
			Color(1.0, 0.95, 0.6).lerp(Color.WHITE, heat), 0.24, 1.0, "arc_combo_badge", Vector2(250, 100) * grow)
		Effects.play_sound("combo")


# Шарик долетел: полоска опыта коротко «глотает» — подпрыгивает по высоте.
func _xp_gulp() -> void:
	if not is_instance_valid(xp_bar):
		return
	Effects.play_sound("xp_collect")      # ИЗМЕНЕНО 25.12, 19:30
	xp_bar.pivot_offset = xp_bar.size * 0.5
	xp_bar.scale = Vector2(1.0, 1.35)
	xp_bar.create_tween().tween_property(xp_bar, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)


# Волна отбита: на 0.6 с время замедляется до 30 % (Engine.time_scale), потом возвращается
# к прежней скорости (x1 или x2). Таймер создаём с ignore_time_scale=true — иначе он сам
# шёл бы замедленно. Затем большая золотая надпись «выпрыгивает» в центре.
func _juice_wave_cleared() -> void:
	var before := Engine.time_scale
	Engine.time_scale = 0.3 * before
	get_tree().create_timer(0.6, true, false, true).timeout.connect(func():
		if not game_over:
			Engine.time_scale = before)
	Juice.pop_label(_hud_layer(), tr("Wave %d cleared!") % wave, 40, Color(1.0, 0.85, 0.3), 0.4, 1.6, "arc_wave_banner", Vector2(640, 180))   # ИЗМЕНЕНО 25.12, 19:30: на баннере
	Effects.play_sound("new_level")


# ИЗМЕНЕНО 27.12.2026, 23:55 (Никита: «в бою всё тормозит»): «ДИЕТА ТЕНЕЙ».
#   Каждый предмет с тенью рисуется ДВАЖДЫ: в картинку и в карту теней. Замер: ~110 предметов с тенью.
#   Плоские и низкие вещи (бордюры, полосы дороги, плиты, лужи, ящики ниже 0.8 м) тень на землю почти не дают —
#   у них тень выключаем. Высокое (дома, стена, турели, деревья, столбы) — с тенью, как было.
#   Запускается через 1 с после старта боя, когда карта уже собрана.
func _shadow_diet() -> void:
	var off := 0
	for gi in find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var box: AABB = g.get_aabb()
		var h := box.size.y * g.global_transform.basis.get_scale().y
		if h < 0.8:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			off += 1
	print("shadow diet: off ", off)



# ИЗМЕНЕНО 28.12.2026 (Никита: «давай прогрев, нужно»): ПРОГРЕВ ЭФФЕКТОВ.
#   Почему бывают рывки: когда что-то новое (взрыв, огонь, слизь, новый вид зомби) впервые попадает на экран,
#   видеокарта телефона ДОГОТАВЛИВАЕТ для него программу рисования (шейдер) — на это уходит 50–300 мс, кадр «замирает».
#   Лечение: в самом начале боя, пока экран закрыт занавесом, один раз показываем всё это в поле зрения камеры —
#   программы готовятся заранее, и в бою рывка уже нет. Через 0.4 с всё убираем (урона эффекты не наносят).
func _prewarm() -> void:
	var p := Vector3(0, 0.3, -14.0)                   # середина поля — точно в кадре
	var bin: Array[Node] = []
	Effects.explosion(self, p, 1.5)
	Effects.splash(self, p + Vector3(2, 0, 0), 1.5)
	Effects.burst(self, p, Color(0.3, 0.05, 0.05), 8, 0.12)
	Effects.burst(self, p, Color(0.33, 0.48, 0.18), 8, 0.1)
	Effects.puff(self, p, Vector3.UP, Color(0.5, 0.5, 0.5), 4, 0.3, 0.4)
	Effects.muzzle_flash(self, p + Vector3(-2, 1, 0))
	Effects.lightning(self, p + Vector3(-3, 2, 0), p + Vector3(3, 0, 0))
	Effects.beam(self, p + Vector3(-3, 1, 1), p + Vector3(3, 1, 1), Color(1.0, 0.6, 0.2))
	Effects.acid_splash(self, p + Vector3(-1, 0, 1))
	Effects.eject_shell(self, p + Vector3(0, 1.5, 0), Vector3.RIGHT)
	Effects.damage_number(self, p + Vector3(0, 1, 0), 10.0)
	bin.append(Effects.fire_patch(self, p + Vector3(1, 0, -1), 0.0, 1.0, 0.4))
	for decal in ["blood_orc", "crater", "soot"]:
		_battle_decal(decal, p + Vector3(randf_range(-2, 2), 0, randf_range(-1, 1)), 1.0, 0.4)
	# по одному телу каждой модели зомби (скелет + кожа — свой вариант шейдера)
	for scene in EnemyScript.ZOMBIE_SCENES.values():
		var body: Node3D = scene.instantiate()
		body.position = p + Vector3(randf_range(-3, 3), -0.3, randf_range(-2, 2))
		add_child(body)
		bin.append(body)
	await get_tree().create_timer(0.4, true, false, true).timeout
	for n in bin:
		if is_instance_valid(n):
			n.queue_free()



# ИЗМЕНЕНО 28.12.2026: ЛЕТЯЩАЯ НАДПИСЬ ОПЫТА. Шаги:
#   1) надпись «+N XP» появляется над убитым (экранные координаты from) и чуть подпрыгивает вверх (0.15 с);
#   2) летит к полоске опыта, ускоряясь (EASE_IN), и уменьшается — будто «влетает» в полоску (0.5 с);
#   3) долетела → исчезает, полоска коротко подпрыгивает (_xp_gulp) и звучит «сбор».
#   Цвет — зелёный, как полоска опыта; у крупных врагов (больше опыта) надпись крупнее.
func _fly_xp_text(from: Vector2, amount: float) -> void:
	if not is_instance_valid(xp_bar):
		return
	var lab := Label.new()
	lab.text = "+%d XP" % maxi(1, roundi(amount))
	var big := clampf(amount / 6.0, 0.0, 1.0)
	lab.add_theme_font_size_override("font_size", roundi(26 + 14 * big))
	lab.add_theme_color_override("font_color", Color(0.6, 1.0, 0.45))
	lab.add_theme_color_override("font_outline_color", Color(0.05, 0.15, 0.03))
	lab.add_theme_constant_override("outline_size", 7)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer().add_child(lab)
	lab.position = from - Vector2(40, 20)
	lab.pivot_offset = Vector2(40, 20)
	var target: Vector2 = xp_bar.global_position + xp_bar.size * Vector2(0.5, 0.5) - Vector2(40, 20)
	var t := lab.create_tween()
	t.tween_property(lab, "position", lab.position + Vector2(0, -36), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(lab, "position", target, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(lab, "scale", Vector2(0.55, 0.55), 0.5)
	t.tween_callback(_xp_gulp)
	t.tween_callback(lab.queue_free)
