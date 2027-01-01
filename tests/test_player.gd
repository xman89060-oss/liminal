extends RefCounted


func test_speed_and_water() -> String:
	if PlayerMotion.speed(false, 0.0) != 3.0 or PlayerMotion.speed(true, 0.0) != 5.0:
		return "行走或快走速度不對"
	if not PlayerMotion.speed(false, 0.8) < PlayerMotion.speed(false, 0.3):
		return "水越深應該越慢"
	if PlayerMotion.speed(false, 100.0) <= 0.0:
		return "深水不可讓玩家停住"
	return ""


func test_velocity_follows_yaw() -> String:
	var forward: Vector3 = PlayerMotion.velocity(Vector2(0, -1), 0.0, false, 0.0)
	if not forward.is_equal_approx(Vector3(0, 0, -3)):
		return "朝北時前進應往 -Z：%s" % forward
	var left: Vector3 = PlayerMotion.velocity(Vector2(0, -1), PI / 2.0, false, 0.0)
	if not left.is_equal_approx(Vector3(-3, 0, 0)):
		return "左轉 90 度後前進應往 -X：%s" % left
	if not is_equal_approx(PlayerMotion.velocity(Vector2(1, -1), 0.0, false, 0.0).length(), 3.0):
		return "斜走不可比直走快"
	return ""


func test_pitch_and_fov_limits() -> String:
	if PlayerMotion.pitch(0.0, 10.0) != PlayerMotion.PITCH_LIMIT or PlayerMotion.pitch(0.0, -10.0) != -PlayerMotion.PITCH_LIMIT:
		return "俯仰角沒有限制"
	if PlayerMotion.vertical_fov(16.0 / 9.0) != PlayerMotion.BASE_FOV:
		return "橫向畫面應使用基本視角"
	var wide: float = PlayerMotion.vertical_fov(844.0 / 390.0)
	var horizontal: float = rad_to_deg(atan(tan(deg_to_rad(wide) / 2.0) * 844.0 / 390.0)) * 2.0
	if wide >= PlayerMotion.BASE_FOV or horizontal > PlayerMotion.MAX_HORIZONTAL_FOV + 0.01:
		return "寬螢幕的水平視角太大：%f" % horizontal
	var portrait: float = PlayerMotion.vertical_fov(0.46)
	if portrait <= PlayerMotion.BASE_FOV or portrait > PlayerMotion.MAX_VERTICAL_FOV:
		return "直向畫面視角不對：%f" % portrait
	return ""


func test_stick_and_look_use_separate_fingers() -> String:
	var touch: TouchInput = TouchInput.new()
	touch.press(0, Vector2(100, 500), 720.0)
	touch.press(1, Vector2(600, 500), 720.0)
	touch.press(2, Vector2(50, 50), 720.0)
	if touch.drag(0, Vector2(100, 455), Vector2(0, -45)) != Vector2.ZERO:
		return "移動的手指不可轉視角"
	if not touch.move_vector().is_equal_approx(Vector2(0, -0.5)) or touch.is_running():
		return "推一半應慢慢往前：%s" % touch.move_vector()
	if touch.drag(1, Vector2(630, 500), Vector2(30, 0)) != Vector2(30, 0):
		return "右側拖曳應轉視角"
	if touch.drag(2, Vector2(300, 300), Vector2(9, 9)) != Vector2.ZERO or touch.origin != Vector2(100, 500):
		return "第三指不可搶走搖桿"
	touch.drag(0, Vector2(100, 300), Vector2.ZERO)
	if not touch.is_running() or not is_equal_approx(touch.move_vector().length(), 1.0):
		return "推遠應快走且向量不超過 1"
	touch.release(0)
	if touch.move_vector() != Vector2.ZERO or touch.is_running() or touch.look_finger != 1:
		return "放開移動指應停下，且不影響轉視角的手指"
	touch.reset()
	if touch.look_finger != -1:
		return "reset 沒有清掉手指"
	return ""


func test_scene_matches_interface() -> String:
	var player: Player = (load("res://src/player/player.tscn") as PackedScene).instantiate()
	player.set_input_enabled(false)
	var problem: String = ""
	if player.peer_id != 1 or player.water_depth != 0.0:
		problem = "預設值不對"
	elif not player.is_in_group("players") or not player.has_signal("stepped"):
		problem = "缺少 players 群組或 stepped signal"
	elif player.collision_layer != 2 or player.collision_mask != 1:
		problem = "碰撞層不對"
	player.free()
	return problem


func test_look_sensitivity_scales_turning() -> String:
	var player: Player = (load("res://src/player/player.tscn") as PackedScene).instantiate()
	var head: Node3D = player.get_node("Head")
	player._head = head
	var problem: String = ""
	if player.look_sensitivity != 1.0:
		problem = "靈敏度預設值應為 1.0"
	else:
		player.look_sensitivity = 2.0
		player._look(Vector2(0.1, 0.2))
		if not is_equal_approx(player.rotation.y, -0.2) or not is_equal_approx(head.rotation.x, -0.4):
			problem = "倍率沒有套用到左右與上下轉動"
	player.free()
	return problem


func test_input_actions_exist() -> String:
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "run"]:
		if not InputMap.has_action(action) or InputMap.action_get_events(action).is_empty():
			return "缺少 input action %s" % action
	return ""
