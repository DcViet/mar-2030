extends SceneTree
## Kiểm thử luật và luồng kinh tế của MAR 2030 (không ghi file lưu).
## Chạy: godot --headless --path E:\dcv-game\mar-2030 --script res://tools/test_mar.gd
## Thoát mã 0 nếu mọi kiểm thử đạt, mã 1 nếu có lỗi.

var _fails := 0
var _passes := 0
var _frame := 0


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	_run()
	print("---- %d đạt, %d lỗi ----" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
	return true


func _has_kind(list: Array, kind: String) -> bool:
	for o in list:
		if (o as Dictionary).kind == kind:
			return true
	return false


func _device_offer_index(offers: Array) -> int:
	for i in offers.size():
		if (offers[i] as Dictionary).kind == "device":
			return i
	return -1


func _first_device_uid(list: Array, tested: bool) -> int:
	for c in list:
		var d := c as Dictionary
		if d.kind == "device" and bool(d.get("tested", false)) == tested:
			return int(d.uid)
	return -1


## Bay n chuyến thất bại không có hàng: tăng số chuyến rồi chốt, để kiểm tra hạn vay.
func _fly(game, n: int) -> void:
	for _i in n:
		game.s.flights = int(game.s.flights) + 1
		game.finish_launch({"success": false})


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", label)
	else:
		_fails += 1
		print("  LỖI  ", label)


func _run() -> void:
	print("== Luật thuần ==")
	var need := MarRules.required_dv()
	_check(need > 9380.0 and need < 9450.0, "Δv tới ISS khoảng 9,41 km/s (thực tế %.1f m/s)" % need)
	_check(MarRules.dv_budget(0.0) > need, "tên lửa không tải vẫn đủ Δv")
	_check(MarRules.dv_budget(1.0) > need, "tải 1 t vẫn đủ Δv")
	var max_t := MarRules.max_payload_t()
	_check(max_t > 2.2 and max_t < 2.9, "sức nâng tối đa khoảng 2,5 t (thực tế %.3f t)" % max_t)
	_check(absf(MarRules.dv_budget(max_t) - need) < 1.0, "tải tối đa đúng bằng Δv cần")
	_check(absf(MarRules.fail_chance(1.0, 2.5) - MarData.FAIL_BASE) < 0.0001, "tải nhẹ: rủi ro nền")
	_check(absf(MarRules.fail_chance(2.4, 2.5) - (MarData.FAIL_BASE + MarData.FAIL_NEAR_LIMIT)) < 0.0001, "tải gần sức nâng: rủi ro cộng thêm")

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_check(MarRules.roll_salvage(rng, 0) == MarData.SALVAGE_GUIDED, "chuyến đầu luôn rơi khoang hướng dẫn")
	var hits := 0
	for i in 400:
		if MarRules.roll_salvage(rng, 1) != "":
			hits += 1
	_check(hits > 80 and hits < 160, "chuyến sau rơi hồi vận khoảng 30%% (thực tế %d/400)" % hits)

	var c := MarRules.make_iss_contract(5, rng)
	var n: int = (c.crates as Array).size()
	_check(n >= 1 and n <= 4, "hợp đồng có 1–4 kiện")
	var ok_mass := true
	for k in c.crates:
		ok_mass = ok_mass and int(k.mass) >= 250 and int(k.mass) <= 400
	_check(ok_mass, "kiện nặng 250–400 kg")

	print("== Luật mốc 4 ==")
	var dev := MarRules.make_device_contract(9)
	_check(dev.kind == "device" and int(dev.units) == MarData.POWER_UNITS_ORDER and int(dev.fare) == MarData.DEVICE_FARE, "đơn thiết bị đúng số bộ và cước đề xuất")
	_check(MarRules.device_remaining({"units": 2, "delivered": 1}) == 1, "đơn hai bộ, đã giao một: còn một")
	_check(MarRules.device_remaining({"units": 2, "delivered": 3}) == 0, "còn lại không âm")
	_check(MarRules.battery_source({"salvage": ["pin_thu_hoi"], "batteries": 1}) == "salvage", "ưu tiên cụm pin thu hồi")
	_check(MarRules.battery_source({"salvage": ["dau_noi_kin"], "batteries": 1}) == "bought", "không có pin thu hồi thì dùng pin mua")
	_check(MarRules.battery_source({"salvage": ["dau_noi_kin"]}) == "", "không có pin nào thì không ghép")
	var unit := MarRules.make_power_unit()
	_check(unit.kind == "device" and bool(unit.tested) == false and int(unit.mass) == MarData.POWER_UNIT_MASS_KG, "bộ nguồn mới chưa chạy thử")
	var four := MarRules.milestones_done({"crates_delivered": 1, "contracts_done": 2, "salvage": ["x"], "frames_delivered": 1})
	_check(four.size() == 4 and four[2] == true and four[3] == false, "chưa chạy thử: mốc 4 chưa đạt")
	_check(MarRules.current_milestone({"crates_delivered": 1, "contracts_done": 2, "salvage": ["x"], "frames_delivered": 1}) == 4, "đang làm mốc 4")
	_check(MarRules.current_milestone({"crates_delivered": 1, "contracts_done": 2, "salvage": ["x"], "frames_delivered": 1, "power_tests_ok": 1}) == 5, "xong bốn mốc: chờ mốc 5")

	print("== Luật tài chính ==")
	_check(MarRules.loan_interest(200, 0.1) == 20, "lãi 10 % trên 200 xu là 20 xu")
	_check(MarRules.pledge_loan_amount(300) == 150 and MarRules.pledge_loan_amount(400) == 200, "cầm cố vay 50 % giá trị")
	_check(MarRules.rollover_owed(220) == 231, "gia hạn cộng 5 %")
	_check(MarRules.penalty_owed(231) == 254, "vỡ nợ cộng phạt 10 %")
	var loan := MarRules.make_loan(1, "unsecured", 200, 0.1, 3, 5, "", -1)
	_check(int(loan.owed) == 220 and int(loan.due) == 8 and not bool(loan.defaulted), "khoản vay 200: nợ 220, đến hạn chuyến 8")
	_check(MarRules.due_action(loan, 1000, 150) == "repay", "đủ tiền dư: tự trả khi đến hạn")
	_check(MarRules.due_action(loan, 160, 150) == "rollover", "thiếu tiền dư, chưa gia hạn: gia hạn")
	loan["rolled"] = true
	_check(MarRules.due_action(loan, 220, 150) == "repay", "đã gia hạn nhưng đủ nợ gốc: trả nốt")
	_check(MarRules.due_action(loan, 160, 150) == "default", "đã gia hạn, không trả nổi: vỡ nợ")
	var pl := MarRules.make_loan(2, "pledge", 150, 0.08, 4, 0, "workshop", -1)
	_check(MarRules.unsecured_outstanding([loan, pl]) == 220, "tổng nợ không thế chấp không tính khoản cầm cố")

	print("== Luật kim cương, điểm danh, tăng tốc ==")
	_check(MarRules.speedup_cost(0.0) == 0, "đã xong thì tăng tốc miễn phí")
	_check(MarRules.speedup_cost(10.0) == 1 and MarRules.speedup_cost(30.0) == 1 and MarRules.speedup_cost(31.0) == 2, "tăng tốc: 1 kim cương mỗi 30 giây, làm tròn lên")
	_check(MarRules.checkin_reward(1) == 50 and MarRules.checkin_reward(7) == 200 and MarRules.checkin_reward(8) == 50, "điểm danh: ngày 7 rồi lặp lại từ ngày 1")
	_check(MarRules.checkin_streak("", "2026-12-10", 0) == 1, "lần đầu điểm danh là ngày 1")
	_check(MarRules.checkin_streak("2026-12-09", "2026-12-10", 3) == 4, "điểm danh liên tiếp: tăng lên ngày 4")
	_check(MarRules.checkin_streak("2026-12-09", "2026-12-10", 7) == 1, "sau ngày 7: quay lại ngày 1")
	_check(MarRules.checkin_streak("2026-12-01", "2026-12-10", 3) == 1, "bỏ ngày: về ngày 1")
	_check(MarRules.checkin_streak("2026-12-10", "2026-12-10", 3) == 3, "cùng ngày: giữ nguyên")
	_check(int(MarRules.find_package("kc_vua").gems) == 320 and MarRules.find_package("khong_co").is_empty(), "tìm gói kim cương và gói không có")

	print("== Luồng kinh tế ==")
	var game := root.get_node("Game")
	game.save_enabled = false
	game.new_game()
	_check(game.coins() == MarData.START_COINS, "xu khởi đầu %d" % MarData.START_COINS)
	_check(game.active().id == "c0", "hợp đồng mở đầu đã nhận sẵn")
	_check(game.warehouse().size() == 2, "hai kiện khởi đầu nằm trong kho")
	_check(game.offers().is_empty(), "chưa có bảng hợp đồng trước mốc 1")

	for c2 in game.warehouse().duplicate():
		game.move_to_pad(int(c2.uid))
	_check(game.pad().size() == 2, "chuyển hai kiện lên bệ")

	var plan: Dictionary = game.start_launch()
	_check(not plan.is_empty(), "được phép phóng")
	_check(game.coins() == MarData.START_COINS - MarData.LAUNCH_COST, "trừ nhiên liệu khi phóng")
	game.finish_launch({"success": true})
	_check(game.coins() == MarData.START_COINS - MarData.LAUNCH_COST + 500, "thành công: cộng cước 2 × 250 xu")
	_check(game.milestones_done()[0] == true, "mốc 1 đạt sau khi giao kiện")
	_check((game.salvage() as Array).size() == 1, "chuyến đầu rơi khoang hướng dẫn")
	_check(game.offers().size() == 3, "bảng hợp đồng có ba đề nghị sau mốc 1")
	_check(game.active().is_empty(), "hợp đồng mở đầu đã đóng")

	print("== Sự cố và phục hồi ==")
	game.accept_offer(0)
	var first_offer_crates: int = (game.active().crates as Array).size()
	for c3 in game.warehouse().duplicate():
		game.move_to_pad(int(c3.uid))
	var coins_before: int = game.coins()
	game.start_launch()
	game.finish_launch({"success": false})
	_check(game.coins() == coins_before - MarData.LAUNCH_COST, "sự cố: mất nhiên liệu")
	_check(game.pad().is_empty(), "sự cố: bệ trống")
	_check(game.warehouse().size() == first_offer_crates, "sự cố: kiện về kho, không mất")
	_check(not game.active().is_empty(), "sự cố: hợp đồng vẫn đang nhận")

	game.s.coins = 10
	game.s.warehouse = []
	game.s.pad = []
	game.finish_launch({"success": false})
	_check(game.coins() == 10 + MarData.RECOVERY_FUND, "cạn xu: quỹ phục hồi cấp %d" % MarData.RECOVERY_FUND)

	print("== Mốc 2–3 ==")
	game.new_game()
	game.s.active = {}
	game.s.warehouse = []
	game.s.crates_delivered = 1
	game.s.contracts_done = 2
	game.s.salvage = ["pin_thu_hoi"]
	game.s.coins = 1000
	game.s.offers = []
	game._refresh_offers()
	_check(game.workshop_unlocked(), "mốc 2: xưởng mở khi đủ điều kiện")
	game.build_workshop()
	_check(game.s.workshop_built == true, "xây xưởng khi đủ xu")
	var has_frame := false
	for o in game.offers():
		if o.kind == "frame":
			has_frame = true
	_check(has_frame, "xưởng xây xong thì có hợp đồng khung")
	game.buy_steel(2)
	game.craft_frame()
	_check((game.s.craft_jobs as Array).size() == 1, "đang chế tạo một khung")
	game.s.craft_jobs[0] = 0.0
	game._process(0.0)
	_check(game.warehouse().size() == 1 and game.warehouse()[0].kind == "frame", "khung hoàn tất đưa vào kho")

	var fi := -1
	for i in game.offers().size():
		if game.offers()[i].kind == "frame":
			fi = i
	game.accept_offer(fi)
	game.move_to_pad(int(game.warehouse()[0].uid))
	_check(game.pad().size() == 1, "khung lên bệ đúng hợp đồng")
	game.start_launch()
	game.finish_launch({"success": true})
	_check(game.s.frames_delivered == 1, "khung được giao")
	_check(game.milestone() == 4, "đã xong ba mốc đầu")
	_check(game.active().is_empty(), "hợp đồng khung đóng")
	print("== Mốc 4 ==")
	game.s.coins = 3000
	game.s.salvage = ["dau_noi_kin"]
	_check(game.milestone() == 4, "mốc 4 đang làm sau khi xong ba mốc")
	_check(game.industry_unlocked(), "Xưởng điện và Nhà lắp ráp mở khi vào mốc 4")
	_check(_has_kind(game.offers(), "device"), "đơn thiết bị hiện trong bảng hợp đồng")
	game.accept_offer(_device_offer_index(game.offers()))
	_check(game.active().is_empty(), "chưa xây Nhà lắp ráp thì không nhận được đơn thiết bị")

	game.build_electronics()
	_check(bool(game.s.electronics_built) and game.coins() == 3000 - MarData.ELECTRONICS_BUILD_COST, "xây Xưởng điện và trừ xu")
	game.build_electronics()
	_check(game.coins() == 3000 - MarData.ELECTRONICS_BUILD_COST, "xây lần hai không trừ xu")
	game.buy_part(2)
	_check(int(game.s.parts) == 2, "mua hai linh kiện")
	game.craft_controller()
	_check((game.s.ctrl_jobs as Array).size() == 1 and int(game.s.parts) == 0, "đang chế tạo một bộ điều khiển")
	game.s.ctrl_jobs[0] = 0.0
	game._process(0.0)
	_check(int(game.s.controllers) == 1, "bộ điều khiển hoàn tất")

	game.assemble_power_unit()
	_check((game.s.asm_jobs as Array).is_empty(), "chưa xây Nhà lắp ráp thì không ghép được")
	game.build_assembly()
	_check(bool(game.s.assembly_built) and game.coins() == 3000 - MarData.ELECTRONICS_BUILD_COST - 2 * MarData.PART_PRICE - MarData.ASSEMBLY_BUILD_COST, "xây Nhà lắp ráp và trừ xu linh kiện")
	game.assemble_power_unit()
	_check((game.s.asm_jobs as Array).is_empty(), "thiếu pin và khung: không ghép")
	game.buy_battery()
	_check(int(game.s.batteries) == 1, "mua một pin tiêu chuẩn")
	game.assemble_power_unit()
	_check((game.s.asm_jobs as Array).is_empty(), "thiếu khung: không ghép")

	game.buy_steel(2)
	game.craft_frame()
	game.s.craft_jobs[0] = 0.0
	game._process(0.0)
	game.assemble_power_unit()
	_check((game.s.asm_jobs as Array).size() == 1 and int(game.s.controllers) == 0 and int(game.s.batteries) == 0, "ghép bộ nguồn đầu tiên, tiêu hao bộ điều khiển và pin mua")
	game.s.asm_jobs[0] = 0.0
	game._process(0.0)
	var uid_a := _first_device_uid(game.warehouse(), false)
	_check(uid_a >= 0, "bộ nguồn A hoàn tất, chưa chạy thử")
	game.test_power_unit(uid_a)
	_check(game.milestones_done()[3] == true and game.milestone() == 5, "chạy thử đạt: mốc 4 xong")
	game.test_power_unit(uid_a)
	_check(int(game.s.power_tests_ok) == 1, "chạy thử lần hai không cộng thêm")

	game.s.salvage = ["dau_noi_kin", MarData.SALVAGE_BATTERY]
	game.buy_part(2)
	game.craft_controller()
	game.s.ctrl_jobs[0] = 0.0
	game._process(0.0)
	game.buy_steel(2)
	game.craft_frame()
	game.s.craft_jobs[0] = 0.0
	game._process(0.0)
	game.assemble_power_unit()
	_check((game.s.salvage as Array).size() == 1 and not (game.s.salvage as Array).has(MarData.SALVAGE_BATTERY), "ghép bộ nguồn B bằng cụm pin thu hồi, còn lại món khác")
	game.s.asm_jobs[0] = 0.0
	game._process(0.0)
	var uid_b := _first_device_uid(game.warehouse(), false)
	_check(uid_b >= 0 and uid_b != uid_a, "bộ nguồn B hoàn tất, chưa chạy thử")

	game.accept_offer(_device_offer_index(game.offers()))
	_check(game.active().kind == "device" and int(game.active().units) == 2, "nhận đơn thiết bị hai bộ")
	game.move_to_pad(uid_b)
	_check(game.pad().is_empty(), "bộ chưa chạy thử không lên bệ")
	game.test_power_unit(uid_b)
	game.move_to_pad(uid_a)
	_check(game.pad().size() == 1 and game.pad_mass_kg() == MarData.POWER_UNIT_MASS_KG, "bộ đã chạy thử A lên bệ")

	var coins_m4: int = game.coins()
	game.start_launch()
	game.finish_launch({"success": true})
	_check(int(game.active().delivered) == 1 and not game.active().is_empty(), "giao một bộ: đơn còn mở sang chuyến sau")
	_check(game.coins() == coins_m4 - MarData.LAUNCH_COST + MarData.DEVICE_FARE, "cước bộ nguồn trả khi giao")
	_check(int(game.s.power_units_delivered) == 1, "đã giao một bộ nguồn")

	game.move_to_pad(uid_b)
	game.start_launch()
	game.finish_launch({"success": false})
	_check(game.pad().is_empty() and _first_device_uid(game.warehouse(), true) == uid_b, "sự cố: bộ B về kho, vẫn là bộ đã chạy thử")
	_check(not game.active().is_empty() and int(game.active().delivered) == 1, "sự cố: đơn vẫn mở, số đã giao không đổi")
	game.move_to_pad(uid_b)
	game.start_launch()
	game.finish_launch({"success": true})
	_check(game.active().is_empty(), "giao đủ hai bộ: đơn đóng")
	_check(int(game.s.power_units_delivered) == 2, "đã giao hai bộ nguồn")
	_check(_has_kind(game.offers(), "device"), "đơn thiết bị mới được mở lại sau khi đóng")
	game.s.coins = 3000

	print("== Tài chính ==")
	game.s.coins = 160
	game.s.active = {}
	game.borrow_unsecured(200)
	_check(game.coins() == 360 and game.loans().size() == 1, "vay 200 không thế chấp: nhận đủ 200 xu")
	_check(int(game.loans()[0].owed) == 220, "lãi 10 % cộng một lần: còn nợ 220")
	game.borrow_unsecured(200)
	_check(game.loans().size() == 1 and game.coins() == 360, "vượt hạn mức không thế chấp: không vay thêm")
	var loan_id := int(game.loans()[0].uid)
	game.repay_loan(loan_id, 100)
	_check(int(game.loans()[0].owed) == 120 and game.coins() == 260, "trả một phần 100 xu: còn nợ 120")
	game.repay_loan(loan_id, 500)
	_check(game.loans().is_empty() and game.coins() == 140, "trả nốt phần còn lại: khoản vay đóng")

	print("== Vỡ nợ không thế chấp ==")
	game.s.coins = 160
	game.borrow_unsecured(200)
	game.s.coins = 160
	_fly(game, 2)
	_check(int(game.loans()[0].owed) == 220, "chưa đến hạn: nợ chưa đổi")
	_fly(game, 1)
	_check(int(game.loans()[0].owed) == 231 and not bool(game.loans()[0].defaulted), "đến hạn thiếu xu: gia hạn một lần, nợ 231")
	_fly(game, 3)
	_check(bool(game.loans()[0].defaulted) and int(game.loans()[0].owed) == 254, "gia hạn vẫn không trả nổi: vỡ nợ, phạt lên 254")
	game.borrow_unsecured(200)
	_check(game.loans().size() == 1, "đang vỡ nợ: không vay thêm")
	game.s.coins = 1000
	_fly(game, 1)
	_check(game.loans().is_empty() and game.coins() == 746, "có đủ tiền: tự trả nợ vỡ, còn 746 xu")

	print("== Cầm cố nhà máy ==")
	game.s.coins = 500
	game.pledge_building("workshop")
	_check(game.building_pledged("workshop") and game.coins() == 650, "cầm cố Xưởng cơ khí: vay 150 xu")
	_check(int(game.loans()[0].owed) == 162, "lãi 8 %: còn nợ 162")
	game.buy_steel(2)
	game.craft_frame()
	_check((game.s.craft_jobs as Array).size() == 1, "nhà máy cầm cố vẫn chạy được")
	game.s.coins = 160
	_fly(game, 4)
	_check(int(game.loans()[0].owed) == 170 and game.building_built("workshop"), "đến hạn thiếu xu: gia hạn, nợ 170, xưởng còn")
	_fly(game, 4)
	_check(game.loans().is_empty() and not game.building_built("workshop"), "vỡ nợ cầm cố: Xưởng cơ khí bị tịch thu")
	_check((game.s.craft_jobs as Array).is_empty(), "mẻ đang làm trong xưởng bị tịch thu bị hủy")
	game.s.coins = 500
	game.build_workshop()
	_check(game.building_built("workshop"), "xưởng bị tịch thu có thể xây lại")

	print("== Cầm cố bộ nguồn ==")
	game.s.coins = 160
	var tested_unit: Dictionary = game._new_power_unit()
	tested_unit["tested"] = true
	(game.s.warehouse as Array).append(tested_unit)
	var uid_u := int(tested_unit.uid)
	game.pledge_unit(uid_u)
	_check(game.unit_pledged(uid_u) and game.coins() == 360, "cầm cố bộ nguồn: vay 200 xu")
	game.s.active = MarRules.make_device_contract(7)
	game.move_to_pad(uid_u)
	_check(game.pad().is_empty(), "bộ đang cầm cố không lên bệ")
	game.repay_loan(int(game.loans()[0].uid), 216)
	_check(not game.unit_pledged(uid_u) and game.coins() == 144, "trả đủ 216 xu: bộ nguồn được giải tỏa")
	game.move_to_pad(uid_u)
	_check(game.pad().size() == 1, "bộ đã giải tỏa lên bệ")
	game.move_to_warehouse(uid_u)
	game.s.active = {}
	game.pledge_unit(uid_u)
	game.s.coins = 160
	_fly(game, 4)
	_fly(game, 4)
	_check(game.loans().is_empty() and game.warehouse().is_empty(), "vỡ nợ cầm cố: bộ nguồn bị tịch thu")

	print("== Nạp xu giả lập ==")
	game.s.coins = 100
	game.buy_package("goi_nho")
	_check(game.coins() == 600, "gói nhỏ: cộng 500 xu")
	_check(game.grant_purchase("tx-test-1", "goi_vua") and game.coins() == 1800, "giao dịch mới: cộng 1200 xu")
	_check(not game.grant_purchase("tx-test-1", "goi_vua") and game.coins() == 1800, "giao dịch trùng mã: không cộng lần hai")
	_check(not game.grant_purchase("tx-test-2", "goi_khong_co") and game.coins() == 1800, "gói không tồn tại: không cộng")
	game.buy_package("goi_khong_co")
	_check(game.coins() == 1800, "mua gói không tồn tại: không đổi xu")
	var r1: Dictionary = game.PAYMENT.request("goi_nho")
	var r2: Dictionary = game.PAYMENT.request("goi_nho")
	_check(bool(r1.ok) and String(r1.tx_id) != String(r2.tx_id), "giả lập luôn thành công, mỗi lần một mã giao dịch")
	_check(int(MarRules.find_package("goi_lon").coins) == 3000, "gói lớn 3000 xu")
	_check((game.loans() as Array).size() == 0 and game.coins() > 0, "nạp xu không ảnh hưởng khoản vay")

	print("== Kim cương và điểm danh ==")
	game.s.coins = 100
	game.s.gems = 0
	game.buy_package("kc_nho")
	_check(game.gems() == 60 and game.coins() == 100, "gói kim cương nhỏ: cộng 60 kim cương, không đổi xu")
	_check(game.grant_purchase("tx-gem-1", "kc_lon") and game.gems() == 1060, "giao dịch kim cương mới")
	_check(not game.grant_purchase("tx-gem-1", "kc_lon") and game.gems() == 1060, "giao dịch kim cương trùng mã: không cộng lần hai")
	_check((game.s.milestone_rewards as Array).size() == 4, "mỗi mốc đã đạt thưởng một lần (4 mốc)")
	game._reward_milestones()
	_check((game.s.milestone_rewards as Array).size() == 4 and game.gems() == 1060 + 0, "gọi lại thưởng mốc: không thưởng thêm")
	game._grant_gems(50, "tu_kiem")
	_check(game.gems() == 1060, "nguồn kim cương không hợp lệ bị bỏ qua")

	game.s.checkin_last = ""
	game.s.checkin_streak = 0
	var gems_before: int = game.gems()
	var coins_ck: int = game.coins()
	game.check_in()
	_check(game.coins() == coins_ck + 50 and int(game.s.checkin_streak) == 1, "điểm danh lần đầu: nhận 50 xu, ngày 1")
	game.check_in()
	_check(game.coins() == coins_ck + 50, "cùng ngày: không nhận thêm")
	_check(game.gems() == gems_before, "điểm danh không cho kim cương")

	print("== Tăng tốc ==")
	game.s.gems = 5
	game.s.coins = 500
	game.buy_steel(2)
	var wh0: int = game.warehouse().size()
	game.craft_frame()
	_check((game.s.craft_jobs as Array).size() == 1, "đang chế tạo khung để thử tăng tốc")
	game.speed_up("craft_jobs", 0)
	_check((game.s.craft_jobs as Array).is_empty() and game.warehouse().size() == wh0 + 1 and game.gems() == 4, "tăng tốc 1 kim cương: khung xong ngay")
	game.buy_steel(2)
	game.craft_frame()
	game.s.gems = 0
	game.speed_up("craft_jobs", 0)
	_check((game.s.craft_jobs as Array).size() == 1, "không đủ kim cương: mẻ vẫn chạy")
	game.s.craft_jobs = []

	print("== Cảnh bay ==")
	var fv := FlightView.new()
	root.add_child(fv)
	var got: Array = []
	fv.finished.connect(func(p): got.append(p))
	fv.play({"success": true, "payload_t": 1.0, "max_t": 2.5, "contract": "c9"})
	_check(fv.visible, "cảnh bay hiện khi bắt đầu")
	fv._process(MarData.ASCENT_SECONDS + 0.1)
	_check(fv._phase == "transfer", "phần phóng xong thì sang đoạn Hohmann")
	fv._process(1000.0)
	_check(got.size() == 1 and bool(got[0].success), "đoạn Hohmann xong thì phát finished đúng phiếu")
	fv.play({"success": false, "payload_t": 2.4, "max_t": 2.5, "contract": "c9"})
	fv._process(MarData.ASCENT_SECONDS + 0.1)
	_check(fv._phase == "fail", "sự cố: dừng ở tầng 2 rồi sang trạng thái hỏng")
	fv._process(10.0)
	_check(got.size() == 2 and not bool(got[1].success), "sự cố xong thì phát finished với kết quả hỏng")
	game.save_enabled = true
