# Проверка ран: модель зомби крупно, раны на костях (та же логика, что enemy._add_wounds)
extends SceneTree
const E = preload("res://scripts/td/enemy.gd")
var t := 0.0
func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 3.2)
	cam.look_at_from_position(cam.position, Vector3(0, 1.1, 0))
	w.add_child(cam)
	var l := DirectionalLight3D.new()
	l.rotation = Vector3(-0.8, 0.4, 0)
	w.add_child(l)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.35, 0.4)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	w.add_child(env)
	for k in 2:
		var holder := Node3D.new()
		holder.scale = Vector3.ONE * (2.3 / 2.03)
		holder.position.x = -0.6 + k * 1.2
		w.add_child(holder)
		var body: Node3D = E.ZOMBIE_SCENES[["parasite", "skeleton"][k]].instantiate()
		holder.add_child(body)          # лицом к камере (+Z) — без поворота
		var sk: Skeleton3D = body.find_child("Skeleton3D", true, false)
		var ap: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
		ap.play("walk")
		for spot in E.WOUND_SPOTS:
			var att := BoneAttachment3D.new()
			att.bone_name = spot[0]
			sk.add_child(att)
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2.ONE * spot[2]
			q.mesh = qm
			q.material_override = E._wound_mat(spot[3][randi() % 2])
			q.position = spot[1]
			att.add_child(q)
func _process(d: float) -> bool:
	t += d
	if t > 1.5:
		root.get_texture().get_image().save_png("/tmp/wht/wounds.png")
		return true
	return false
