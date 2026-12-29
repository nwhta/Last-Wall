# raid_room.gd — ИЗМЕНЕНО 26.12.2026, 01:40 (новый файл): ОДНА КОМНАТА ЗАВОДА.
#
# Комната записана ТЕКСТОМ (см. BOSS): одна буква = квадрат 1 × 1 м. Верхняя строка — дальняя стена с дверью.
#   .  пусто      #  ящик      M  станок (высокий)      b  бочка с топливом: выстрелил — взорвалась
#   a  бочка с кислотой: лопается лужей слизи      S  стальной ящик
#   ИЗМЕНЕНО 26.12.2026, 15:00 (Никита: «вещи берём с полок, из ящиков»): мебель, которую герой обыскивает (см. LOOT):
#   H  стеллаж   B  книжный шкаф   L  шкафчики   T  тележка с инструментами   D  стол   +  аптечка   C  армейский ящик   $  сейф
# Почему текстом: новую комнату можно нарисовать прямо здесь, буквами, ничего не программируя.
#
# Ещё комната отвечает на вопросы «здесь стена?» (blocked), «видно ли отсюда туда?» (sees)
#   и «куда идти зомби, чтобы обойти ящики?» (step_to_hero).
extends Node3D

const Maps = preload("res://scripts/td/maps.gd")
const MeshMerge = preload("res://scripts/castle/mesh_merge.gd")
const Effects = preload("res://scripts/td/effects.gd")

# ИЗМЕНЕНО 26.12.2026, 15:00 (Никита: «поле больше, герой и монстры меньше»): было 11 × 15 клеток, стало 17 × 24. Камера отъехала в 1.4 раза
#   (raid.gd → CAM_OFF), поэтому на экране все фигуры стали меньше на 30 %, а их размеры в метрах и скорости не сломались.
const COLS := 17
const ROWS := 24
const HALF_X := COLS / 2.0
const DOOR_HALF := 1.3              # половина ширины двери

# Комната босса: просторно, станки — за ними можно прятаться. Её же без станков берёт комната-лечилка.
const BOSS := [".................", ".................", ".................", "...MM.......MM...", ".................", "..b...........b..",
	".................", ".................", "......M...M......", ".................", ".................", "...MM.......MM...",
	".................", "..b...........b..", ".................", ".................", "......M...M......", ".................",
	".................", "................."]

# ГДЕ ЛЕЖАТ ВЕЩИ: буква → [шанс детали, шанс крышек, шанс аптечки, шанс жетона, высота]. Сумма меньше 1 — остальное «пусто».
#   Числа такие, чтобы за вылазку выходило примерно столько же деталей, сколько раньше давали комнаты сами.
const LOOT := {"H": [0.18, 0.4, 0.04, 0.0], "B": [0.12, 0.4, 0.04, 0.03], "L": [0.14, 0.45, 0.08, 0.02], "T": [0.3, 0.3, 0.0, 0.0],
	"D": [0.12, 0.5, 0.06, 0.03], "+": [0.0, 0.0, 1.0, 0.0], "C": [0.25, 0.35, 0.06, 0.03], "$": [0.45, 0.25, 0.0, 0.3]}

# ОФОРМЛЕНИЕ ЭТАПОВ (ИЗМЕНЕНО 26.12.2026, 17:00): кирпичный цех → химический → литейный. [пол, оттенок, стены, оттенок, цвет полос, свет]
# ИЗМЕНЕНО 26.12.2026, 19:10 (задание 8, часть A): пол и стены каждого этапа — рисунки ChatGPT (assets/textures/raid/).
#   [пол, его оттенок, стена, её оттенок, цвет светящихся полос]. Дальняя стена берёт вариант «_2» — с трубами и щитками.
const SheetProp = preload("res://scripts/raid/sheet_prop.gd")
# мебель для обыска → модель по листу ChatGPT (задание 8, часть C)
const SHEET_LOOT := {"H": "shelf_metal", "B": "bookshelf", "L": "locker", "T": "toolbox", "D": "desk", "+": "medcabinet", "C": "crate_loot", "$": "safe"}
# ИЗМЕНЕНО 28.12.2026: реалистичные пол и стены (как было) — при Style.TOY = false
const REAL_THEMES := [
	["raid/floor_factory", Color(0.72, 0.7, 0.68), "raid/wall_factory", Color(0.85, 0.82, 0.8), Color(1.0, 0.75, 0.15)],
	["raid/floor_chemical", Color(0.55, 0.62, 0.56), "raid/wall_chemical", Color(0.8, 0.86, 0.82), Color(0.4, 1.0, 0.3)],
	["raid/floor_foundry", Color(0.85, 0.8, 0.78), "raid/wall_foundry", Color(0.85, 0.78, 0.74), Color(1.0, 0.35, 0.1)],
]
static var THEMES: Array = TOY_THEMES if Style.TOY else REAL_THEMES

# ИЗМЕНЕНО 28.12.2026 (задание 14D): пол и стены вылазки — игрушечные текстуры ChatGPT (toy_*), по этапам:
#   цех — бетонный пол и кирпич, химический — плитка и металл, литейный — доски и кирпич. Цвет — почти как нарисовано.
const TOY_THEMES := [
	["raid/toy_floor_concrete", Color(0.62, 0.6, 0.58), "raid/toy_wall_brick", Color(0.95, 0.95, 0.95), Color(1.0, 0.75, 0.15)],
	["raid/toy_floor_tiles", Color(0.66, 0.72, 0.68), "raid/toy_wall_metal", Color(0.9, 0.95, 0.92), Color(0.4, 1.0, 0.3)],
	["raid/toy_floor_wood", Color(0.72, 0.66, 0.6), "raid/toy_wall_brick", Color(0.92, 0.84, 0.8), Color(1.0, 0.35, 0.1)],
]


# СЛУЧАЙНАЯ КОМНАТА (ИЗМЕНЕНО 26.12.2026, 17:00, новая функция): 30–45 комнат за вылазку руками не нарисовать.
#   Берём пустой зал и кладём 5–8 «кусочков» обстановки (SHAPES), каждый — вместе со своим отражением слева-справа:
#   симметрия делает случайное похожим на задуманное. Потом проверяем, что из любой свободной клетки можно дойти до двери
#   (_all_connected). Нельзя — пробуем заново. Не вышло за 30 попыток — берём пустой зал BOSS.
const SHAPES := [["##", "#."], ["#", "#", "#"], ["MM"], ["M", "M"], ["b"], ["a"], ["SS"], ["S"], ["#b"], ["M.", "MM"], ["b", "#"], ["a", "S"]]

static func generate(stage: int) -> Array:
	for attempt in 40:
		var g: Array = []
		for r in ROWS:
			g.append(".".repeat(COLS).split(""))
		for k in randi_range(10, 15):
			var shape: Array = SHAPES.pick_random()
			var x := randi_range(0, COLS / 2 - 1)
			var y := randi_range(2, ROWS - 4)
			for r in shape.size():
				for c in shape[r].length():
					var ch: String = shape[r][c]
					if ch == "." or x + c > COLS / 2 or y + r > ROWS - 3:
						continue
					if ch == "b" and stage == 1:
						ch = "a"                         # в химическом цехе вместо топлива — кислота
					g[y + r][x + c] = ch
					g[y + r][COLS - 1 - x - c] = ch
		if not _all_connected(g):
			continue
		_put_loot(g, randi_range(2, 4))
		_put_loot_middle(g, randi_range(1, 2))
		return g.map(func(line): return "".join(line))
	return BOSS


# РАССТАВИТЬ МЕБЕЛЬ С ДОБЫЧЕЙ (ИЗМЕНЕНО 26.12.2026, 15:00, новая функция). Ставим у боковых стен и у дальней — как в жизни. Клетка рядом
#   (со стороны комнаты) должна быть свободна, иначе к шкафу не подойти. Поставили и перегородили проход — убираем обратно.
static func _put_loot(g: Array, n: int) -> void:
	var spots: Array = []
	for r in range(2, ROWS - 2):
		for c in [0, COLS - 1]:
			if g[r][c] == "." and g[r][1 if c == 0 else COLS - 2] == ".":
				spots.append(Vector2i(c, r))
	for c in range(1, COLS - 1):
		if absi(c - COLS / 2) > 2 and g[0][c] == "." and g[1][c] == ".":
			spots.append(Vector2i(c, 0))
	spots.shuffle()
	var bag := ["H", "H", "B", "L", "L", "T", "D", "C", "C"]
	for p in spots:
		if n <= 0:
			return
		var roll := randf()
		g[p.y][p.x] = "$" if roll < 0.05 else ("+" if roll < 0.13 else bag.pick_random())
		if _all_connected(g):
			n -= 1
		else:
			g[p.y][p.x] = "."


# ДОБЫЧА В СЕРЕДИНЕ КОМНАТЫ (ИЗМЕНЕНО 27.12.2026, 01:30 — План 4, п.11). Раньше шкафы стояли только у стен.
#   Теперь 1–2 ящика из середины («#» или «S») становятся ящиками с добычей «C» — роешься прямо на завалах.
#   Иногда вместо этого в свободной клетке посреди комнаты ставим стол «D». Ящик к которому не подойти, не берём:
#   нужна свободная клетка рядом (сверху/снизу/слева/справа).
static func _put_loot_middle(g: Array, n: int) -> void:
	var crates: Array = []
	var free: Array = []
	for r in range(3, ROWS - 3):
		for c in range(2, COLS - 2):
			var near_free := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if g[r + d.y][c + d.x] == ".":
					near_free = true
			if g[r][c] in ["#", "S"] and near_free:
				crates.append(Vector2i(c, r))
			elif g[r][c] == "." and absi(c - COLS / 2) > 1:
				free.append(Vector2i(c, r))
	crates.shuffle()
	free.shuffle()
	for p in crates:
		if n <= 0:
			return
		g[p.y][p.x] = "C"                                 # ящик и так был препятствием — проходы не меняются
		n -= 1
	for p in free:                                        # ящиков не хватило — ставим стол
		if n <= 0:
			return
		g[p.y][p.x] = "D"
		if _all_connected(g):
			n -= 1
		else:
			g[p.y][p.x] = "."


# Все ли свободные клетки соединены? «Заливаем» комнату от входа (внизу посередине) и сравниваем, сколько залилось.
static func _all_connected(g: Array) -> bool:
	var free := 0
	for line in g:
		free += line.count(".")
	var start := Vector2i(COLS / 2, g.size() - 1)
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if n.x >= 0 and n.y >= 0 and n.x < COLS and n.y < g.size() and g[n.y][n.x] == "." and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return seen.size() == free


var stage := 0
# ИЗМЕНЕНО 26.12.2026, 22:40 (План 3, склад): ширина больше не постоянная. Обычная комната — 17 клеток, склад — 44.
#   Её узнаём из самой карты (длина строки) в build(). Константа COLS осталась для генератора маленьких комнат.
var theme_override: Array = []     # склад задаёт свой пол и стены (тот же формат, что в THEMES)
var cols := COLS
var half_x := HALF_X
var rows := 15
var _solid := {}                    # Vector2i(столбец, ряд) → буква препятствия; ряд 0 — у входа, внизу
var _barrels := {}                  # клетка бочки → её узел
var _dist := {}                     # клетка → сколько шагов до героя (см. update_paths)
var _doors: Array = []
var _lamp: StandardMaterial3D
var opened := false
var loot := {}                      # клетка → {kind, lamp, lid, done}: что можно обыскать (26.12.2026, 15:00)
var is_boss := false
var station: Node3D                 # медпост, если это комната-лечилка


# ===============================================================
# ПОСТРОЙКА
# ===============================================================
func build(layout: Array) -> void:
	rows = layout.size()
	cols = layout[0].length()
	half_x = cols / 2.0
	var th: Array = theme_override if not theme_override.is_empty() else THEMES[stage % THEMES.size()]
	var floor_m := Maps._tex(th[0], 3.0, th[1])
	var wall_m := Maps._tex(th[2], 2.5, th[3])
	var far_m := Maps._tex(th[2] + "_2", 2.5, th[3]) if ResourceLoader.exists("res://assets/textures/%s_2.png" % th[2]) else wall_m
	var crate_m := Maps._tex("gpt_wood_planks", 1.2, Color(2.6, 2.1, 1.5))
	var plank_m := Maps._tex("gpt_wood_planks", 0.8, Color(1.5, 1.15, 0.8))
	var case_m := Maps._tex("tex_op_olive", 1.0, Color(1.3, 1.4, 1.1))
	var steel_m := Maps._tex("tex_op_corrugated", 1.2, Color(0.95, 1.0, 1.05))
	var dark_m := Maps._tex("tex_metal_rust", 1.2, Color(0.75, 0.75, 0.78))
	var stripe_m := _glow(th[4], 1.2)
	var solid := Node3D.new()                              # всё неподвижное — в один узел, потом склеим
	add_child(solid)
	var z_far := -float(rows)
	Maps._box(solid, Vector3(cols + 1.0, 0.2, rows + 1.5), Vector3(0, -0.1, z_far / 2.0), floor_m)
	# стены: боковые, дальняя (с проёмом под дверь) и низкая ближняя — высокая закрыла бы героя от камеры
	for s in [-1.0, 1.0]:
		Maps._box(solid, Vector3(1.0, 2.6, rows + 2.0), Vector3(s * (half_x + 0.5), 1.3, z_far / 2.0), wall_m)
		Maps._box(solid, Vector3(half_x - DOOR_HALF + 1.0, 2.6, 1.0), Vector3(s * (half_x + DOOR_HALF + 1.0) / 2.0, 1.3, z_far - 0.5), far_m)
		Maps._box(solid, Vector3(0.12, 0.12, rows - 1.0), Vector3(s * (half_x - 0.02), 2.0, z_far / 2.0), stripe_m)   # светящаяся полоса
	Maps._box(solid, Vector3(cols + 2.0, 0.7, 0.6), Vector3(0, 0.35, 0.3), wall_m)
	for r in rows:
		for c in cols:
			var ch: String = layout[rows - 1 - r][c]       # строки текста идут сверху вниз, а ряды — снизу вверх
			if ch == ".":
				continue
			var cell := Vector2i(c, r)
			_solid[cell] = ch
			var p := cell_pos(cell)
			match ch:
				"#" when SheetProp.has("crate_wood"):   # ИЗМЕНЕНО 26.12.2026, 20:20: ящик по листу ChatGPT; высота — та же, что для перелезания
					var hh := 0.95 + 0.25 * ((c * 7 + r * 3) % 3)
					var crate := SheetProp.box("crate_wood", Vector3(0.92, hh, 0.92))
					crate.position = p
					crate.rotation.y = 0.09 * ((c * 5 + r) % 3 - 1)
					add_child(crate)
				"S" when SheetProp.has("crate_metal"):
					var box1 := SheetProp.box("crate_metal", Vector3(0.96, 0.6, 0.7))
					box1.position = p
					box1.rotation.y = 0.04
					add_child(box1)
					var box2 := SheetProp.box("crate_metal", Vector3(0.9, 0.55, 0.66))
					box2.position = p + Vector3(0.03, 0.6, 0.02)
					box2.rotation.y = -0.12
					add_child(box2)
				"M" when SheetProp.has("lathe"):         # станок: токарный или пресс, по очереди
					var mid: String = "lathe" if (c + r) % 2 == 0 else "press"
					var msz: Vector3 = SheetProp.size_for(mid, 0.98, 1.9)
					var mach := SheetProp.box(mid, msz)
					mach.position = p
					add_child(mach)
				"#":                                     # деревянный ящик: коробка + планки по краям и крест-накрест
					var h := 0.95 + 0.25 * ((c * 7 + r * 3) % 3)
					var yaw := 0.09 * ((c * 5 + r) % 3 - 1)
					Maps._box(solid, Vector3(0.9, h, 0.9), p + Vector3(0, h / 2.0, 0), crate_m, yaw)
					for s in [-1.0, 1.0]:
						Maps._box(solid, Vector3(0.98, 0.12, 0.98), p + Vector3(0, h / 2.0 + s * (h / 2.0 - 0.06), 0), plank_m, yaw)
						Maps._box(solid, Vector3(0.12, h, 0.98), p + Vector3(s * 0.43, h / 2.0, 0), plank_m, yaw)
				"S":                                     # армейский стальной ящик: два яруса, ручки, жёлтая метка
					Maps._box(solid, Vector3(0.96, 0.62, 0.7), p + Vector3(0, 0.31, 0), case_m, 0.04)
					Maps._box(solid, Vector3(0.9, 0.55, 0.66), p + Vector3(0.03, 0.9, 0.02), case_m, -0.12)
					Maps._box(solid, Vector3(1.0, 0.07, 0.74), p + Vector3(0, 0.62, 0), dark_m, 0.04)
					Maps._box(solid, Vector3(0.3, 0.05, 0.05), p + Vector3(0.03, 1.2, 0.2), stripe_m)
				"M":                                     # станок: станина, корпус, вал, пульт с лампочкой
					Maps._box(solid, Vector3(1.0, 0.5, 1.0), p + Vector3(0, 0.25, 0), dark_m)
					Maps._box(solid, Vector3(0.86, 1.2, 0.8), p + Vector3(0, 1.1, -0.06), steel_m)
					Maps._box(solid, Vector3(1.02, 0.18, 0.5), p + Vector3(0, 1.75, 0.1), dark_m)
					Maps._box(solid, Vector3(0.28, 0.28, 0.12), p + Vector3(0.22, 1.25, 0.4), dark_m)
					Maps._box(solid, Vector3(0.12, 0.12, 0.05), p + Vector3(0.22, 1.27, 0.47), stripe_m)
				"W":                                     # ИЗМЕНЕНО 26.12.2026, 22:40 (склад): внутренняя стена — высокая, через неё не видно и не перелезть
					Maps._box(solid, Vector3(1.0, 2.6, 1.0), p + Vector3(0, 1.3, 0), wall_m)
				"R":                                     # стеллаж склада: стойки, три полки, на них коробки. Высокий — закрывает обзор
					Maps._box(solid, Vector3(1.0, 0.1, 0.9), p + Vector3(0, 0.15, 0), dark_m)
					for k in 3:                          # полки — только две балки спереди и сзади: сверху видно коробки, а не «крышу»
						for bz in [-0.42, 0.42]:
							Maps._box(solid, Vector3(1.0, 0.07, 0.07), p + Vector3(0, 0.75 + k * 0.7, bz), stripe_m if k == 2 else steel_m)
						if (c * 3 + r * 5 + k) % 4 != 0:
							Maps._box(solid, Vector3(0.72, 0.5, 0.62), p + Vector3(((c + k) % 3 - 1) * 0.1, 0.3 + k * 0.7, 0), crate_m, 0.15 * ((c + r + k) % 3 - 1))
					for sx in [-0.46, 0.46]:
						for sz in [-0.4, 0.4]:
							Maps._box(solid, Vector3(0.07, 2.4, 0.07), p + Vector3(sx, 1.2, sz), stripe_m if k_stripe(c, r) else dark_m)
				"H", "B", "L", "T", "D", "+", "C", "$":
					loot[cell] = _furniture(ch, p, c, [steel_m, dark_m, crate_m, plank_m, case_m])
				"b", "a":
					_barrels[cell] = _barrel(p, ch == "a")
	_scenery(solid, steel_m, dark_m, stripe_m)
	MeshMerge.merge_static(solid)
	_build_door(z_far, th[4])


# ДВЕРЬ (ИЗМЕНЕНО 26.12.2026, 15:00; Никита: «самое главное — двери»). Раньше были две гладкие плиты. Теперь у каждого этапа своя:
#   цех — ворота с жёлто-чёрными полосами, химический — гермодверь с круглыми стёклами, литейный — чёрная броня с раскалёнными щелями.
#   К боссу — тёмная, с цепями и красной лампой. Рама стоит всегда, створки разъезжаются. Когда придут рисунки ChatGPT
#   (assets/textures/raid/door_*.png), они лягут на створки вместо этих деталей.
func _build_door(z: float, color: Color) -> void:
	var dark := Maps._tex("tex_metal_rust", 1.2, Color(0.42, 0.42, 0.46))
	var leaf_m := Maps._tex("tex_op_corrugated" if stage == 0 else "tex_metal_rust", 1.5, [Color(0.75, 0.68, 0.52), Color(0.72, 0.82, 0.76), Color(0.3, 0.29, 0.3)][stage])
	if is_boss:
		leaf_m = Maps._tex("tex_metal_rust", 1.2, Color(0.4, 0.2, 0.18))
	var glow := _glow(Color(1.0, 0.12, 0.05) if is_boss else color, 1.6)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.05, 0.05, 0.055)
	# ИЗМЕНЕНО 26.12.2026, 19:10 (задание 8, часть A): есть рисунок двери этапа — створки берут его, детали из брусков не нужны.
	var art_path := "res://assets/textures/raid/door_%s.png" % ("boss" if is_boss else ["factory", "chemical", "foundry"][stage % 3])
	if Style.TOY and not is_boss and ResourceLoader.exists("res://assets/textures/raid/toy_door.png"):
		art_path = "res://assets/textures/raid/toy_door.png"    # ИЗМЕНЕНО 28.12.2026: игрушечная дверь ChatGPT (задание 14D)
	var art: Texture2D = load(art_path) if ResourceLoader.exists(art_path) else null
	for s in [-1.0, 1.0]:                                  # рама: столбы и балка
		Maps._box(self, Vector3(0.36, 2.9, 0.5), Vector3(s * (DOOR_HALF + 0.18), 1.45, z - 0.2), dark)
		Maps._box(self, Vector3(0.08, 2.3, 0.06), Vector3(s * (DOOR_HALF + 0.18), 1.3, z + 0.08), glow)
	Maps._box(self, Vector3(DOOR_HALF * 2.0 + 0.72, 0.45, 0.5), Vector3(0, 2.75, z - 0.2), dark)
	for s in [-1.0, 1.0]:
		var leaf := Node3D.new()                             # створка: все детали внутри, поэтому едут вместе
		leaf.position = Vector3(s * DOOR_HALF / 2.0, 0, z - 0.35)
		add_child(leaf)
		Maps._box(leaf, Vector3(DOOR_HALF, 2.55, 0.2), Vector3(0, 1.27, 0), dark if art else leaf_m)
		if art:
			# Рисунок двери ChatGPT: левой створке — левая половина картинки, правой — правая (uv1_offset).
			var face := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(DOOR_HALF, 2.55)
			face.mesh = q
			var fm := StandardMaterial3D.new()
			fm.albedo_texture = art
			fm.uv1_scale = Vector3(0.5, 1, 1)
			fm.uv1_offset = Vector3(0.0 if s < 0 else 0.5, 0, 0)
			fm.roughness = 0.9
			face.material_override = fm
			face.position = Vector3(0, 1.27, 0.105)
			leaf.add_child(face)
			if is_boss:                                      # красная лампа над дверью босса светится и на рисунке
				Maps._box(leaf, Vector3(0.18, 0.1, 0.05), Vector3(-s * (DOOR_HALF / 2.0 - 0.1), 2.45, 0.12), glow)
			_doors.append(leaf)
			continue
		for y in [0.25, 1.25, 2.3]:                          # рёбра жёсткости
			Maps._box(leaf, Vector3(DOOR_HALF, 0.12, 0.28), Vector3(0, y, 0), dark)
		Maps._box(leaf, Vector3(0.1, 2.5, 0.3), Vector3(-s * (DOOR_HALF / 2.0 - 0.05), 1.27, 0), dark)
		if is_boss:                                          # цепи крест-накрест
			for k in [-1.0, 1.0]:
				var chain := Maps._box(leaf, Vector3(0.09, 2.4, 0.09), Vector3(0, 1.3, 0.16), black)
				chain.rotation.z = k * 0.5
			Maps._box(leaf, Vector3(0.3, 0.3, 0.1), Vector3(0, 1.3, 0.2), glow)
		elif stage == 0:                                     # жёлто-чёрная полоса: косые бруски
			for k in 5:
				var bar := Maps._box(leaf, Vector3(0.13, 0.42, 0.05), Vector3(-0.52 + k * 0.26, 0.75, 0.13), glow if k % 2 == 0 else black)
				bar.rotation.z = -0.5
		elif stage == 1:                                     # круглое стекло
			var g := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = 0.26
			disc.bottom_radius = 0.26
			disc.height = 0.08
			disc.radial_segments = 20
			g.mesh = disc
			g.material_override = glow
			g.rotation.x = PI / 2.0
			g.position = Vector3(0, 1.75, 0.12)
			leaf.add_child(g)
		else:                                                # раскалённые щели
			for y in [0.6, 0.9, 1.6, 1.9]:
				Maps._box(leaf, Vector3(DOOR_HALF * 0.7, 0.07, 0.05), Vector3(0, y, 0.12), glow)
		_doors.append(leaf)
	# рама ChatGPT поверх столбов: середина прозрачная, створки видно сквозь неё
	if art and ResourceLoader.exists("res://assets/textures/raid/door_frame.png"):
		var frame := MeshInstance3D.new()
		var fq := QuadMesh.new()
		fq.size = Vector2(DOOR_HALF * 2.0 + 0.75, 3.1)
		frame.mesh = fq
		var frm := StandardMaterial3D.new()
		frm.albedo_texture = load("res://assets/textures/raid/door_frame.png")
		frm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		frm.alpha_scissor_threshold = 0.5
		frm.roughness = 0.9
		frame.material_override = frm
		frame.position = Vector3(0, 1.5, z + 0.02)
		add_child(frame)
	_lamp = _glow(Color(1.0, 0.15, 0.1), 3.0)
	Maps._box(self, Vector3(1.6, 0.18, 0.18), Vector3(0, 2.75, z + 0.1), _lamp)


# МЕБЕЛЬ С ДОБЫЧЕЙ. Собираем из брусков у стены, лицом в комнату. lamp — светящийся огонёк «здесь можно искать», lid — дверца, которая
#   откроется после обыска. col — столбец: у левой стены поворачиваем вправо, у правой — влево, у дальней — к игроку.
func _furniture(kind: String, p: Vector3, col: int, mats: Array) -> Dictionary:
	var root := Node3D.new()
	root.position = p
	root.rotation.y = PI / 2.0 if col == 0 else (-PI / 2.0 if col == cols - 1 else 0.0)
	add_child(root)
	# ИЗМЕНЕНО 26.12.2026, 20:20: есть модель по листу ChatGPT (sheet_prop.gd) — ставим её вместо брусков.
	#   lid — сама модель: после обыска у неё включается «открытый» вид (SheetProp.open).
	var sid: String = SHEET_LOOT.get(kind, "")
	if sid != "" and SheetProp.has(sid):
		var sz: Vector3 = SheetProp.size_for(sid, 0.98, 2.1)
		var mod := SheetProp.box(sid, sz)
		mod.position.z = 0.48 - sz.z / 2.0 if col in [0, cols - 1] or kind in ["H", "B", "L", "+", "D"] else 0.0   # шкафы — к стене
		root.add_child(mod)
		var lamp2 := Maps._box(root, Vector3(0.2, 0.2, 0.2), Vector3(0, sz.y + 0.35, 0), _glow(Color(1.0, 0.82, 0.25), 2.2))
		lamp2.rotation = Vector3(0.7, 0.8, 0)
		lamp2.create_tween().set_loops().tween_property(lamp2, "rotation:y", TAU, 2.0).as_relative()
		return {"kind": kind, "lamp": lamp2, "lid": mod, "done": false, "sheet": true}
	var steel: Material = mats[0]
	var dark: Material = mats[1]
	var wood: Material = mats[3]
	var olive: Material = mats[4]
	var things := [Color(0.6, 0.22, 0.16), Color(0.2, 0.32, 0.5), Color(0.35, 0.45, 0.22), Color(0.72, 0.62, 0.4)].map(func(t): return Maps._mat(t, 0.8))
	var lid: Node3D
	var top := 1.0
	match kind:
		"H", "B":                                            # стеллаж / книжный шкаф: полки и вещи на них
			var m: Material = wood if kind == "B" else dark
			top = 2.0
			for x in [-0.46, 0.46]:
				Maps._box(root, Vector3(0.07, 2.0, 0.5), Vector3(x, 1.0, -0.2), m)
			for y in [0.1, 0.72, 1.34, 1.96]:
				Maps._box(root, Vector3(0.96, 0.06, 0.52), Vector3(0, y, -0.2), m)
			if kind == "B":
				Maps._box(root, Vector3(0.92, 1.9, 0.05), Vector3(0, 1.0, -0.44), m)
			lid = Node3D.new()                               # вещи: после обыска часть исчезает
			root.add_child(lid)
			for y in [0.13, 0.75, 1.37]:
				var x := -0.38
				while x < 0.36:
					var w := randf_range(0.06, 0.1) if kind == "B" else randf_range(0.16, 0.3)
					var h := randf_range(0.28, 0.42) if kind == "B" else randf_range(0.18, 0.4)
					Maps._box(lid if randf() < 0.55 else root, Vector3(w, h, 0.3), Vector3(x + w / 2.0, y + h / 2.0, -0.18), things.pick_random())
					x += w + randf_range(0.01, 0.08)
		"L":                                                 # три дверцы раздевалки, средняя откроется
			top = 1.9
			Maps._box(root, Vector3(0.98, 1.9, 0.45), Vector3(0, 0.95, -0.24), dark)
			for k in 3:
				var hinge := Node3D.new()
				hinge.position = Vector3(-0.47 + k * 0.32, 0, 0.0)
				root.add_child(hinge)
				Maps._box(hinge, Vector3(0.29, 1.78, 0.04), Vector3(0.15, 0.95, 0), steel)
				Maps._box(hinge, Vector3(0.16, 0.03, 0.03), Vector3(0.15, 1.6, 0.03), dark)
				if k == 1:
					lid = hinge
		"T":                                                 # красная тележка, ящик выдвигается
			Maps._box(root, Vector3(0.9, 0.75, 0.5), Vector3(0, 0.52, -0.1), Maps._mat(Color(0.62, 0.12, 0.09), 0.5))
			lid = Maps._box(root, Vector3(0.82, 0.18, 0.46), Vector3(0, 0.72, -0.06), dark)
			for y in [0.3, 0.5]:
				Maps._box(root, Vector3(0.7, 0.04, 0.04), Vector3(0, y, 0.17), dark)
		"D":                                                 # стол мастера с лампой
			Maps._box(root, Vector3(1.0, 0.07, 0.65), Vector3(0, 0.82, -0.1), wood)
			for x in [-0.38, 0.38]:
				Maps._box(root, Vector3(0.2, 0.8, 0.55), Vector3(x, 0.4, -0.1), wood)
			lid = Maps._box(root, Vector3(0.52, 0.14, 0.5), Vector3(0, 0.7, -0.08), dark)
			Maps._box(root, Vector3(0.26, 0.02, 0.32), Vector3(-0.2, 0.87, 0.0), Maps._mat(Color(0.85, 0.83, 0.75), 0.9))
			Maps._box(root, Vector3(0.16, 0.12, 0.16), Vector3(0.34, 1.12, -0.2), _glow(Color(1.0, 0.8, 0.45), 1.4))
			Maps._box(root, Vector3(0.03, 0.3, 0.03), Vector3(0.34, 0.98, -0.2), dark)
		"+":                                                 # белая аптечка с крестом на стойке
			top = 1.5
			Maps._box(root, Vector3(0.7, 0.75, 0.25), Vector3(0, 1.15, -0.32), Maps._mat(Color(0.88, 0.88, 0.85), 0.6))
			Maps._box(root, Vector3(0.12, 0.8, 0.12), Vector3(0, 0.4, -0.36), dark)
			lid = Node3D.new()
			lid.position = Vector3(-0.34, 0, -0.18)
			root.add_child(lid)
			Maps._box(lid, Vector3(0.68, 0.72, 0.03), Vector3(0.34, 1.15, 0), Maps._mat(Color(0.95, 0.95, 0.92), 0.6))
			for size in [Vector3(0.36, 0.12, 0.03), Vector3(0.12, 0.36, 0.03)]:
				Maps._box(lid, size, Vector3(0.34, 1.15, 0.025), _glow(Color(0.9, 0.1, 0.08), 0.8))
		"C":                                                 # армейский ящик, крышка откинется
			Maps._box(root, Vector3(0.95, 0.5, 0.6), Vector3(0, 0.25, -0.08), olive)
			lid = Node3D.new()
			lid.position = Vector3(0, 0.52, -0.38)
			root.add_child(lid)
			Maps._box(lid, Vector3(0.98, 0.1, 0.64), Vector3(0, 0.03, 0.3), olive)
			Maps._box(lid, Vector3(0.12, 0.16, 0.05), Vector3(0, -0.02, 0.63), dark)
		"$":                                                 # сейф: толстая дверца с ручкой-колесом
			Maps._box(root, Vector3(0.85, 1.0, 0.65), Vector3(0, 0.5, -0.12), Maps._mat(Color(0.2, 0.24, 0.22), 0.4))
			lid = Node3D.new()
			lid.position = Vector3(-0.36, 0, 0.22)
			root.add_child(lid)
			Maps._box(lid, Vector3(0.74, 0.86, 0.08), Vector3(0.37, 0.5, 0), Maps._mat(Color(0.3, 0.35, 0.32), 0.35))
			Maps._box(lid, Vector3(0.3, 0.05, 0.06), Vector3(0.42, 0.55, 0.06), _glow(Color(1.0, 0.8, 0.3), 0.6))
			Maps._box(lid, Vector3(0.05, 0.3, 0.06), Vector3(0.42, 0.55, 0.06), _glow(Color(1.0, 0.8, 0.3), 0.6))
	# склеиваем неподвижные бруски по материалам: шкаф из 30 брусков рисуется за 4–6 команд вместо 30 (на телефоне это заметно)
	var body := Node3D.new()
	root.add_child(body)
	for n in root.get_children():
		if n is MeshInstance3D and n != lid:
			n.reparent(body)
	MeshMerge.merge_static(body)
	if not lid is MeshInstance3D:
		MeshMerge.merge_static(lid)
	var lamp := Maps._box(root, Vector3(0.2, 0.2, 0.2), Vector3(0, top + 0.35, -0.1), _glow(Color(1.0, 0.82, 0.25), 2.2))
	lamp.rotation = Vector3(0.7, 0.8, 0)
	lamp.create_tween().set_loops().tween_property(lamp, "rotation:y", TAU, 2.0).as_relative()
	return {"kind": kind, "lamp": lamp, "lid": lid, "done": false}


# Ближайшая необысканная мебель, до которой герой достаёт (1.3 м). Нет такой — Vector2i(-1, -1)
func loot_near(p: Vector3) -> Vector2i:
	for c in loot:
		if not loot[c].done and cell_pos(c).distance_to(p) < 1.3:
			return c
	return Vector2i(-1, -1)


# ОБЫСКАЛИ: огонёк гаснет, дверца открывается (у каждой мебели по-своему). Возвращает, что нашли: "part", "caps", "heart", "token" или "".
#   luck — во сколько раз чаще детали и аптечки (навык «Удача»)
func search(c: Vector2i, luck: float) -> String:
	var l: Dictionary = loot[c]
	l.done = true
	l.lamp.queue_free()
	var tw := create_tween()
	if l.get("sheet", false):                               # модель по листу: показываем «открытый» рисунок и чуть встряхиваем
		SheetProp.open(l.lid)
		var base_y: float = l.lid.position.y
		tw.tween_property(l.lid, "position:y", base_y + 0.06, 0.08)
		tw.tween_property(l.lid, "position:y", base_y, 0.12)
	else:
		match l.kind:
			"L", "+", "$": tw.tween_property(l.lid, "rotation:y", -1.9, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			"C": tw.tween_property(l.lid, "rotation:x", -1.8, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			"T", "D": tw.tween_property(l.lid, "position:z", 0.25, 0.3)
			_: tw.tween_callback(l.lid.queue_free)
	var ch: Array = LOOT[l.kind]
	var roll := randf()
	for k in 4:
		var share: float = ch[k] * (luck if k in [0, 2] else 1.0)
		if roll < share:
			return ["part", "caps", "heart", "token"][k]
		roll -= share
	return ""


# МЕДПОСТ в комнате-лечилке (ИЗМЕНЕНО 26.12.2026, 15:00): стойка с крестом, капельница, ящик лекарств и зелёный круг на полу
func build_station() -> void:
	station = Node3D.new()
	station.position = Vector3(0, 0, -rows / 2.0)
	add_child(station)
	var white := Maps._mat(Color(0.9, 0.9, 0.87), 0.6)
	var steel := Maps._tex("tex_op_corrugated", 1.2, Color(0.95, 1.0, 1.05))
	var red := _glow(Color(1.0, 0.12, 0.1), 1.6)
	# ИЗМЕНЕНО 26.12.2026, 19:10 (задание 8): круг лечения на полу вокруг медпоста — видно, куда встать
	if ResourceLoader.exists("res://assets/textures/raid/heal_floor.png"):
		var ring := Sprite3D.new()
		ring.texture = load("res://assets/textures/raid/heal_floor.png")
		ring.pixel_size = 4.2 / ring.texture.get_width()
		ring.axis = Vector3.AXIS_Y
		ring.shaded = false
		ring.position = Vector3(0, 0.025, 1.2)
		station.add_child(ring)
	Maps._box(station, Vector3(1.5, 0.8, 0.8), Vector3(0, 0.4, 0), white)
	Maps._box(station, Vector3(1.6, 0.08, 0.9), Vector3(0, 0.84, 0), steel)
	Maps._box(station, Vector3(1.0, 1.0, 0.12), Vector3(0, 1.7, -0.25), white)
	for size in [Vector3(0.7, 0.22, 0.06), Vector3(0.22, 0.7, 0.06)]:
		Maps._box(station, size, Vector3(0, 1.7, -0.17), red)
	Maps._box(station, Vector3(0.05, 2.1, 0.05), Vector3(1.0, 1.05, 0.1), steel)
	Maps._box(station, Vector3(0.22, 0.34, 0.12), Vector3(1.0, 1.9, 0.1), _glow(Color(0.7, 0.1, 0.12), 0.5))
	for k in 4:
		Maps._box(station, Vector3(0.12, 0.22, 0.12), Vector3(-0.55 + k * 0.22, 0.98, 0.1), Maps._mat([Color(0.3, 0.6, 0.35), Color(0.75, 0.5, 0.2), Color(0.3, 0.45, 0.75), Color(0.8, 0.78, 0.7)][k], 0.3))
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.75
	torus.outer_radius = 1.95
	ring.mesh = torus
	ring.scale.y = 0.15
	ring.position.y = 0.04
	ring.material_override = _glow(Color(0.25, 1.0, 0.4), 1.5)
	station.add_child(ring)
	for x in [-1, 0]:                                       # стойка занимает две клетки — сквозь неё не пройти
		_solid[cell_of(station.position + Vector3(x + 0.5, 0, 0))] = "S"


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


# БОЧКА: железная, с рёбрами, крышкой и светящимся пояском. Красная — топливо, зелёная — кислота (с потёками у дна).
func _barrel(p: Vector3, acid: bool) -> Node3D:
	var bid := "barrel_acid" if acid else "barrel_fuel"
	if SheetProp.has(bid):                                  # ИЗМЕНЕНО 26.12.2026, 20:20: бочка по листу ChatGPT
		var br := Node3D.new()
		br.add_child(SheetProp.barrel(bid, 0.38, 1.05))
		br.position = p
		br.rotation = Vector3(randf_range(-0.04, 0.04), randf() * TAU, randf_range(-0.04, 0.04))
		add_child(br)
		return br
	var root := Node3D.new()
	var color := Color(1.0, 1.7, 0.4) if acid else Color(2.1, 0.42, 0.25)
	var body := Maps._tex("tex_metal_rust", 0.9, color)
	var rib := Maps._tex("tex_metal_rust", 0.9, color.darkened(0.45))
	for part in [[0.38, 1.05, 0.525, body], [0.41, 0.07, 0.36, rib], [0.41, 0.07, 0.72, rib], [0.4, 0.06, 1.05, rib], [0.395, 0.1, 0.54, _glow(Color(0.5, 1.0, 0.2) if acid else Color(1.0, 0.45, 0.1), 1.0)]]:
		var n := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = part[0]
		cyl.bottom_radius = part[0]
		cyl.height = part[1]
		cyl.radial_segments = 14
		cyl.rings = 1
		n.mesh = cyl
		n.material_override = part[3]
		n.position.y = part[2]
		root.add_child(n)
	root.position = p
	root.rotation = Vector3(randf_range(-0.04, 0.04), randf() * TAU, randf_range(-0.04, 0.04))   # стоят не по линейке
	add_child(root)
	return root


# через одну стойку — светящаяся (видно ряды стеллажей в темноте склада)
func k_stripe(c: int, r: int) -> bool:
	return (c + r) % 5 == 0


# ОБСТАНОВКА, которая не мешает ходить: трубы и вентили вдоль стен, лампы-полосы, балки под потолком у дальней стены.
func _scenery(solid: Node3D, steel: Material, dark: Material, stripe: Material) -> void:
	for s in [-1.0, 1.0]:
		var y := randf_range(1.3, 1.9)
		Maps._box(solid, Vector3(0.14, 0.14, rows - 1.0), Vector3(s * (half_x - 0.06), y, -rows / 2.0), steel)
		Maps._box(solid, Vector3(0.1, 0.1, rows - 1.0), Vector3(s * (half_x - 0.05), y - 0.3, -rows / 2.0), dark)
		for k in 5:
			var z := -randf_range(1.5, rows - 1.5)
			Maps._box(solid, Vector3(0.24, 1.0, 0.6), Vector3(s * (half_x + 0.02), 0.9, z), dark)               # электрощиток
			Maps._box(solid, Vector3(0.06, 0.1, 0.1), Vector3(s * (half_x - 0.13), 1.2, z), stripe)
	for x in [-6.0, -3.0, 3.0, 6.0]:
		Maps._box(solid, Vector3(0.5, 2.6, 0.3), Vector3(x, 1.3, -rows + 0.02), dark)                        # колонны у дальней стены


# Открыть дверь: створки разъезжаются внутрь стен, лампа зелёная
func open_door() -> void:
	opened = true
	_lamp.albedo_color = Color(0.2, 1.0, 0.3)
	_lamp.emission = Color(0.2, 1.0, 0.3)
	Effects.play_sound("gate_heavy")   # ИЗМЕНЕНО 26.12.2026, 19:20: тяжёлые ворота цеха (задание 8, часть E)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		_doors[i].create_tween().tween_property(_doors[i], "position:x", s * (DOOR_HALF * 1.5 + 0.1), 0.7).set_trans(Tween.TRANS_SINE)


# ===============================================================
# «ГДЕ ЧТО СТОИТ»
# ===============================================================
func cell_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x - half_x + 0.5, 0, -c.y - 0.5)


func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x + half_x), floori(-p.z))


# Стена или препятствие? (для пуль)
func blocked(p: Vector3) -> bool:
	if absf(p.x) > half_x or p.z > 0.0 or p.z < -rows:
		return not (opened and p.z < -rows and absf(p.x) < DOOR_HALF)
	return _solid.has(cell_of(p))


# ВЫТОЛКНУТЬ круг радиуса r из стен и ящиков. Для каждой соседней клетки ищем ближайшую к центру круга точку квадрата
#   (clamp); если до неё ближе r — отодвигаемся ровно на нехватку. Поэтому вдоль стены скользишь, а не прилипаешь.
func push_out(p: Vector3, r: float) -> Vector3:
	var c := cell_of(p)
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var n := c + Vector2i(dx, dy)
			if not _solid.has(n):
				continue
			var q := cell_pos(n)
			var near := Vector2(clampf(p.x, q.x - 0.5, q.x + 0.5), clampf(p.z, q.z - 0.5, q.z + 0.5))
			var d := Vector2(p.x, p.z) - near
			var len := d.length()
			if len >= r:
				continue
			var away := d / len if len > 0.001 else Vector2(p.x - q.x, p.z - q.z).normalized()
			p.x = near.x + away.x * r
			p.z = near.y + away.y * r
	p.x = clampf(p.x, -half_x + r, half_x - r)
	var far := -rows + r
	if opened and absf(p.x) < DOOR_HALF - r * 0.5:
		far = -rows - 1.0                                   # в проёме открытой двери можно пройти дальше
	p.z = clampf(p.z, far, -r)
	return p


# Прямая видимость: шагаем по линии по 0.3 м и смотрим, не упёрлись ли
func sees(a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / 0.3)
	for i in range(1, n):
		if _solid.has(cell_of(a.lerp(b, float(i) / n))):
			return false
	return true


# ПРОЛЕЗЕТ ли тело по прямой (ИЗМЕНЕНО 26.12.2026, 18:00). «Вижу» и «пройду» — разное: в щель между ящиками видно, но плечи
#   не проходят. Поэтому проверяем две линии — по левому и правому плечу (±0.38 м). Раньше зомби упирался в угол и стоял.
func fits(a: Vector3, b: Vector3) -> bool:
	var side := Vector3(b.z - a.z, 0, a.x - b.x).normalized() * 0.38
	return sees(a + side, b + side) and sees(a - side, b - side)


# ===============================================================
# ПУТЬ ДЛЯ ЗОМБИ — «волна» (поиск в ширину, BFS):
#   клетка героя = 0, соседние = 1, их соседи = 2 … и так вся комната. Зомби просто шагает туда, где число меньше.
#   Считаем один раз на всех (4 раза в секунду), а не каждому свой путь — на телефоне это важно.
# ===============================================================
func update_paths(hero: Vector3) -> void:
	var start := cell_of(hero).clamp(Vector2i.ZERO, Vector2i(cols - 1, rows - 1))
	_dist = {start: 0}
	var queue: Array = [start]
	var i := 0
	while i < queue.size():
		var c: Vector2i = queue[i]
		i += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= cols or n.y >= rows or _solid.has(n) or _dist.has(n):
				continue
			_dist[n] = _dist[c] + 1
			queue.append(n)


# ПЕРЕЛЕЗАНИЕ В ВЫЛАЗКЕ (ИЗМЕНЕНО 26.12.2026, 19:50; Никита: «и в бою, и в вылазке»).
#   Высота верха предмета в клетке, на который можно запрыгнуть: деревянный ящик, стальной ящик, бочка. −1 — нельзя (станок, шкаф, стена).
func climb_height(cell: Vector2i) -> float:
	match _solid.get(cell, ""):
		"#": return 0.95 + 0.25 * ((cell.x * 7 + cell.y * 3) % 3)   # та же формула, что и при постройке ящика
		"S": return 1.2
		"b", "a": return 0.9 if _barrels.has(cell) else -1.0
	return -1.0


# Сколько шагов от клетки до героя (999 — не дойти). Считает update_paths.
func path_len(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows or _solid.has(cell):
		return 999
	return _dist.get(cell, 999)


func step_to_hero(from: Vector3, hero: Vector3) -> Vector3:
	var flat := Vector3(hero.x - from.x, 0, hero.z - from.z)
	if flat.length() < 1.0 or fits(from, hero):
		return flat.normalized()                             # видит героя — прямо к нему
	var c := cell_of(from)
	var best := c
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _dist.get(c + d, 999) < _dist.get(best, 999):
			best = c + d
	var to := cell_pos(best) - from
	to.y = 0.0
	return to.normalized() if to.length() > 0.05 else flat.normalized()


# Свободные клетки не ближе min_d к точке — где появляться зомби
func free_spots(away_from: Vector3, min_d: float) -> Array:
	var out: Array = []
	for r in rows:
		for c in cols:
			var cell := Vector2i(c, r)
			if not _solid.has(cell) and cell_pos(cell).distance_to(away_from) >= min_d:
				out.append(cell_pos(cell))
	out.shuffle()
	return out


# Пуля попала сюда: если это бочка — убрать её (взрыв или лужу делает raid.gd).
#   Возвращает "" — бочки нет, "b" — была с топливом, "a" — с кислотой.
func pop_barrel(p: Vector3) -> String:
	var c := cell_of(p)
	if not _barrels.has(c):
		return ""
	var what: String = _solid[c]
	_barrels[c].queue_free()
	_barrels.erase(c)
	_solid.erase(c)
	return what


# Бочки в радиусе взрыва — чтобы они рванули цепочкой
func barrels_near(p: Vector3, r: float) -> Array:
	return _barrels.keys().map(func(c): return cell_pos(c)).filter(func(q): return q.distance_to(p) < r)
