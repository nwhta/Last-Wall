# ИЗМЕНЕНО 29.12.2026 23:20 — НОВЫЙ ФАЙЛ: дописать НОРМАЛИ в модели .glb, где их нет.
# Нормаль — стрелка «куда смотрит поверхность». Без неё движок не знает, с какой стороны падает свет:
#   люди базы были почти чёрными, а ящики и деревья — плоскими.
# Правим сам файл glTF (узлы, текстуры и точки вращения не трогаем): считаем стрелки и дописываем их в конец данных.
# Гладкость: в одной точке усредняем только грани, которые смотрят почти в одну сторону (до 55°) —
#   голова остаётся круглой, а у ящика рёбра остаются острыми.
# Запуск: python3 tools/add_normals.py            (все модели, где нормалей нет)
import glob, json, struct, sys
import numpy as np

CREASE = np.cos(np.radians(55.0))
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
COMPS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read_glb(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    js = json.loads(b[20:20 + n])
    start = 20 + n
    m = struct.unpack("<I", b[start:start + 4])[0]
    return js, bytearray(b[start + 8:start + 8 + m])


def write_glb(path, js, data):
    while len(data) % 4:
        data.append(0)
    js["buffers"][0]["byteLength"] = len(data)
    t = json.dumps(js, separators=(",", ":")).encode()
    t += b" " * (-len(t) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(t) + 8 + len(data)))
        f.write(struct.pack("<II", len(t), 0x4E4F534A) + t)
        f.write(struct.pack("<II", len(data), 0x004E4942) + bytes(data))


def accessor(js, data, i):
    a = js["accessors"][i]
    v = js["bufferViews"][a["bufferView"]]
    dt, c = TYPES[a["componentType"]], COMPS[a["type"]]
    off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride", 0)
    size = np.dtype(dt).itemsize * c
    if stride and stride != size:
        return np.stack([np.frombuffer(data, dt, c, off + k * stride) for k in range(a["count"])])
    return np.frombuffer(bytes(data[off:off + size * a["count"]]), dt).reshape(-1, c)


def normals(P, F):
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])      # длина = площадь: большие грани важнее
    unit = fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-20)
    _, pos = np.unique(np.round(P, 4), axis=0, return_inverse=True)      # одинаковые точки (швы текстуры) — одна группа
    pos = pos.ravel()
    own = np.zeros_like(P)
    for k in range(3):
        np.add.at(own, F[:, k], fn)
    own /= np.maximum(np.linalg.norm(own, axis=1, keepdims=True), 1e-20)
    at = [[] for _ in range(pos.max() + 1)]
    for fi, t in enumerate(F):
        for q in {pos[t[0]], pos[t[1]], pos[t[2]]}:
            at[q].append(fi)
    out = np.zeros_like(P)
    for v in range(len(P)):
        fs = np.array(at[pos[v]], int)
        if len(fs) == 0:
            out[v] = (0, 1, 0)
            continue
        near = fs[unit[fs] @ own[v] > CREASE]
        n = fn[near].sum(0) if len(near) else own[v]
        ln = np.linalg.norm(n)
        out[v] = n / ln if ln > 1e-20 else (0, 1, 0)
    return out.astype(np.float32)


def fix(path):
    js, data = read_glb(path)
    done = {}
    for mesh in js.get("meshes", []):
        for p in mesh["primitives"]:
            if "NORMAL" in p["attributes"] or p.get("mode", 4) != 4:
                continue
            key = (p["attributes"]["POSITION"], p.get("indices"))
            if key not in done:
                P = accessor(js, data, key[0]).astype(np.float64)
                F = (accessor(js, data, key[1]).ravel() if key[1] is not None else np.arange(len(P))).astype(int).reshape(-1, 3)
                raw = normals(P, F).tobytes()
                while len(data) % 4:
                    data.append(0)
                js["bufferViews"].append({"buffer": 0, "byteOffset": len(data), "byteLength": len(raw)})
                data.extend(raw)
                js["accessors"].append({"bufferView": len(js["bufferViews"]) - 1, "componentType": 5126, "count": len(P), "type": "VEC3"})
                done[key] = len(js["accessors"]) - 1
            p["attributes"]["NORMAL"] = done[key]
    if done:
        write_glb(path, js, data)
    return len(done)


if __name__ == "__main__":
    total = 0
    for path in sorted(sys.argv[1:] or glob.glob("assets/models/**/*.glb", recursive=True)):
        if any(s in path for s in ("/toy/", "/chars/", "/sheets/")):
            continue
        if fix(path):
            total += 1
    print("дописаны нормали в моделях:", total)
