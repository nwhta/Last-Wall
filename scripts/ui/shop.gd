# shop.gd — ИЗМЕНЕНО 26.12.2026, 01:20 (новый файл): МАГАЗИН — товары, цены и сама покупка (без рисования).
#
# Рисует всё это shop_tab.gd. Разделено нарочно: цены и правила можно менять (и проверять), не трогая экран.
# Всё продаётся за крышки (gold). ТОВАР — словарь:
#   img — картинка (путь внутри assets/ui), name — ключ перевода, price — цена, и ЧТО дают (что-то одно):
#   res {ресурс: сколько} | token [герой, сколько] | boost "xp" | crate "rare";   sale — скидка в % (только у дневных)
extends RefCounted

const Survivors = preload("res://scripts/td/survivors.gd")

const TABS := ["daily", "crates", "res", "tokens", "boost"]
const TAB_NAMES := {"daily": "Daily", "crates": "Crates", "res": "Resources", "tokens": "Tokens", "boost": "Boosters"}

# Большой набор выгоднее маленького на ~17 % — обычное правило магазинов, чтобы был смысл копить
const RES_PACKS := [
	{"img": "shop/pack_scrap_small", "name": "Wood", "price": 60, "res": {"wood": 50}},
	{"img": "shop/pack_concrete_small", "name": "Stone", "price": 60, "res": {"stone": 42}},
	{"img": "shop/pack_fuel_small", "name": "Metal", "price": 60, "res": {"metal": 35}},
	{"img": "shop/pack_scrap_big", "name": "Wood", "price": 150, "res": {"wood": 150}},
	{"img": "shop/pack_concrete_big", "name": "Stone", "price": 150, "res": {"stone": 126}},
	{"img": "shop/pack_fuel_big", "name": "Metal", "price": 150, "res": {"metal": 105}},
]
const BOOSTS := [
	{"img": "shop/boost_xp", "name": "Double XP", "price": 60, "boost": "xp"},
	{"img": "shop/boost_reroll", "name": "Reroll", "price": 40, "boost": "reroll"},
	{"img": "shop/boost_second", "name": "Second chance", "price": 120, "boost": "second"},
]
# ЯЩИКИ. tokens — сколько жетонов внутри (все одного героя), min — редкость героя не ниже этой;
#   res — сколько каждого из трёх ресурсов (от, до); boost — шанс усилителя
const CRATES := {
	"common": {"tokens": 3, "min": "common", "res": [12, 24], "boost": 0.10},
	"rare": {"tokens": 7, "min": "common", "res": [30, 50], "boost": 0.35},
	"epic": {"tokens": 12, "min": "rare", "res": [60, 100], "boost": 1.0},
}
const CRATE_ITEMS := [
	{"img": "shop/crate_common", "name": "Supply crate", "price": 90, "crate": "common"},
	{"img": "shop/crate_rare", "name": "Rare crate", "price": 240, "crate": "rare"},
	{"img": "shop/crate_epic", "name": "Epic crate", "price": 520, "crate": "epic"},
]


# Что лежит на полке
static func items(tab: String) -> Array:
	match tab:
		"daily": return daily()
		"crates": return CRATE_ITEMS
		"res": return RES_PACKS
		"boost": return BOOSTS
	var list: Array = []                       # жетоны: по 5 штук на каждого из шести героев
	for id in Survivors.DATA:
		list.append(_token_item(id, 5))
	return list


static func _token_item(id: String, n: int) -> Dictionary:
	var price: int = Survivors.RARITY[Survivors.DATA[id].rarity].price
	return {"img": "heroes/token_" + id, "name": Survivors.DATA[id].name, "price": price * n / 5, "token": [id, n]}


# ===============================================================
# ПРЕДЛОЖЕНИЯ ДНЯ: жетоны, большой набор ресурсов и усилитель со скидкой 30 %. Каждое можно купить один раз.
#   Как сделать, чтобы весь день были ОДНИ И ТЕ ЖЕ, а завтра — другие, и ничего не хранить:
#   генератор случайных чисел с «зерном» (seed). Одинаковое зерно → одинаковые «случайные» числа.
#   Зерно = дата + своё число игрока (castle_seed), поэтому у разных игроков товары разные.
# ===============================================================
static func daily() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [today(), Profile.get_castle_seed()])
	var list: Array = [
		_token_item(Survivors.random_id("common", rng), 8),
		RES_PACKS[rng.randi_range(3, 5)].duplicate(),
		BOOSTS[rng.randi_range(0, 2)].duplicate(),
	]
	for it in list:
		it["sale"] = 30
		it["old_price"] = it.price
		it["price"] = roundi(it.price * 0.7)
	return list


static func today() -> String:
	return Time.get_date_string_from_system()


static func daily_bought(index: int) -> bool:
	return Profile.shop_day == today() and Profile.shop_bought.has(index)


# Сколько осталось до полуночи — «7 ч 12 мин» пишет экран
static func seconds_left() -> int:
	var t := Time.get_time_dict_from_system()
	return 86400 - (t.hour * 3600 + t.minute * 60 + t.second)


# ===============================================================
# ПОКУПКА. Возвращает список того, что получили: [[картинка, "+50"], …]. Пустой список — не хватило крышек
#   (или предложение дня уже куплено). daily_index — номер предложения дня, −1 — обычный товар.
# ===============================================================
static func buy(it: Dictionary, daily_index: int = -1) -> Array:
	if Profile.resources.metal < it.price or (daily_index >= 0 and daily_bought(daily_index)):
		return []
	Profile.resources.metal -= it.price
	if daily_index >= 0:
		if Profile.shop_day != today():        # первая покупка нового дня — забыть вчерашние
			Profile.shop_day = today()
			Profile.shop_bought = []
		Profile.shop_bought.append(daily_index)
	var got: Array = []
	if it.has("res"):
		for res in it.res:
			got.append(_give_res(res, it.res[res]))
	elif it.has("token"):
		got.append(_give_tokens(it.token[0], it.token[1]))
	elif it.has("boost"):
		got.append(_give_boost(it.boost))
	elif it.has("crate"):
		got = _open_crate(it.crate)
	Profile._save()
	return got


static func _open_crate(kind: String) -> Array:
	var c: Dictionary = CRATES[kind]
	var got: Array = [_give_tokens(Survivors.random_id(c.min), c.tokens)]
	for res in ["wood", "stone", "metal"]:
		got.append(_give_res(res, randi_range(c.res[0], c.res[1])))
	if randf() < c.boost:
		got.append(_give_boost(Profile.BOOSTERS.pick_random()))
	return got


static func _give_res(res: String, n: int) -> Array:
	Profile.resources[res] += n
	return ["icons/" + preload("res://scripts/ui/skin.gd").RES_ICONS[res], "+%d" % n]


static func _give_tokens(id: String, n: int) -> Array:
	Profile.add_tokens(id, n)
	return ["heroes/token_" + id, "+%d" % n]


static func _give_boost(id: String) -> Array:
	Profile.boosters[id] += 1
	return ["shop/boost_" + id, "+1"]
