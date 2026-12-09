class_name MarRules
extends RefCounted
## Luật thuần (không giữ trạng thái, không gọi Node): Δv, sức nâng, sự cố, hồi vận, mốc chiến dịch, hợp đồng.
## Test được bằng tools/test_mar.gd mà không cần chạy cảnh.

## Δv (m/s) mà tên lửa có khi mang tải payload_t (tấn). Tsiolkovsky hai tầng, tầng 1 tách sau khi cháy hết.
## Tầng 1 đốt từ (khô1 + đẩy1 + tầng 2 + tải) xuống (tầng 2 + tải); tầng 2 đốt tiếp tới (khô2 + tải).
static func dv_budget(payload_t: float) -> float:
	var s1: Dictionary = MarData.ROCKET.stage1
	var s2: Dictionary = MarData.ROCKET.stage2
	var before1 := float(s1.dry) + float(s1.prop) + float(s2.dry) + float(s2.prop) + payload_t
	var after1 := float(s2.dry) + float(s2.prop) + payload_t
	var after2 := float(s2.dry) + payload_t
	var dv1 := float(s1.isp) * MarData.G0 * log(before1 / after1)
	var dv2 := float(s2.isp) * MarData.G0 * log(after1 / after2)
	return dv1 + dv2


## Δv cần để tới quỹ đạo trạm ISS (400 km): Δv lên 200 km + Δv Hohmann từ 200 km lên 400 km.
static func required_dv() -> float:
	var h := OrbitMath.to_iss()
	return MarData.LEO_LOSS_DV + (float(h.dv1) + float(h.dv2)) * 1000.0


## Khối lượng tải tối đa (tấn) để còn đủ Δv tới ISS. Chia đôi trên khoảng [0, 50] t.
static func max_payload_t() -> float:
	var need := required_dv()
	if dv_budget(0.0) < need:
		return 0.0
	var lo := 0.0
	var hi := 50.0
	for i in 60:
		var mid := (lo + hi) * 0.5
		if dv_budget(mid) >= need:
			lo = mid
		else:
			hi = mid
	return lo


## Xác suất sự cố khi phóng với tải payload_t (tấn). Tải vượt 90 % sức nâng thì rủi ro tăng.
static func fail_chance(payload_t: float, max_t: float) -> float:
	var c := MarData.FAIL_BASE
	if max_t > 0.0 and payload_t > 0.9 * max_t:
		c += MarData.FAIL_NEAR_LIMIT
	return c


## Hồi vận sau một chuyến giao thành công. Chuyến đầu luôn rơi khoang hướng dẫn; các chuyến sau rơi ngẫu nhiên.
## Trả về id món hoặc "" nếu không rơi gì.
static func roll_salvage(rng: RandomNumberGenerator, have_count: int) -> String:
	if have_count == 0:
		return MarData.SALVAGE_GUIDED
	if rng.randf() >= MarData.SALVAGE_CHANCE:
		return ""
	var ids := MarData.SALVAGE_NAMES.keys()
	return String(ids[rng.randi_range(0, ids.size() - 1)])


## Trạng thái bốn mốc (true = đã đạt). Đọc từ dictionary trạng thái của Game.
static func milestones_done(s: Dictionary) -> Array:
	var m1 := int(s.get("crates_delivered", 0)) >= 1
	var m2 := int(s.get("contracts_done", 0)) >= 2 and (s.get("salvage", []) as Array).size() >= 1
	var m3 := int(s.get("frames_delivered", 0)) >= 1
	var m4 := int(s.get("power_tests_ok", 0)) >= 1
	return [m1, m2, m3, m4]


## Mốc đang làm (1–4), hoặc số mốc + 1 khi đã xong hết mốc có trong bản này.
static func current_milestone(s: Dictionary) -> int:
	var done := milestones_done(s)
	for i in done.size():
		if not done[i]:
			return i + 1
	return done.size() + 1


## Đơn thiết bị: đặt làm POWER_UNITS_ORDER bộ nguồn đã chạy thử. Giao được qua nhiều chuyến.
static func make_device_contract(id: int) -> Dictionary:
	return {
		"id": "d%d" % id,
		"title": "Bộ nguồn cho ISS",
		"kind": "device",
		"fare": MarData.DEVICE_FARE,
		"units": MarData.POWER_UNITS_ORDER,
		"delivered": 0,
		"crates": [],
	}


## Số bộ nguồn còn phải giao của đơn thiết bị (không âm).
static func device_remaining(act: Dictionary) -> int:
	return maxi(0, int(act.get("units", 0)) - int(act.get("delivered", 0)))


## Bộ nguồn vừa ghép xong: chưa chạy thử, chưa thuộc hợp đồng nào. Game gán uid.
static func make_power_unit() -> Dictionary:
	return {
		"name": "Bộ nguồn",
		"mass": MarData.POWER_UNIT_MASS_KG,
		"kind": "device",
		"contract": "",
		"fare": 0,
		"tested": false,
	}


## Nguồn pin cho một lần ghép: ưu tiên cụm pin thu hồi (không tốn xu), sau đó pin mua; "" nếu không có pin.
static func battery_source(s: Dictionary) -> String:
	if (s.get("salvage", []) as Array).has(MarData.SALVAGE_BATTERY):
		return "salvage"
	if int(s.get("batteries", 0)) >= 1:
		return "bought"
	return ""


## Tạo hợp đồng chở hàng lên ISS: 1–4 kiện, mỗi kiện 250–400 kg, cước 120–180 xu mỗi kiện.
static func make_iss_contract(id: int, rng: RandomNumberGenerator) -> Dictionary:
	var crates: Array = []
	var n := rng.randi_range(1, 4)
	for i in n:
		crates.append({"name": "Kiện hàng %d" % (i + 1), "mass": rng.randi_range(250, 400)})
	return {
		"id": "c%d" % id,
		"title": "Chở hàng lên ISS",
		"kind": "ship",
		"fare": rng.randi_range(120, 180),
		"crates": crates,
	}


## Hợp đồng khung đặt làm: cần một khung do xưởng cơ khí tự chế.
static func make_frame_contract(id: int) -> Dictionary:
	return {
		"id": "f%d" % id,
		"title": "Khung đặt làm cho ISS",
		"kind": "frame",
		"fare": MarData.FRAME_FARE,
		"crates": [],
	}


## Hợp đồng mở đầu: hai kiện có sẵn trong kho, cước 250 xu mỗi kiện.
static func make_starter_contract() -> Dictionary:
	return {
		"id": "c0",
		"title": "Hàng ISS đầu tiên",
		"kind": "ship",
		"fare": 250,
		"crates": [{"name": "Kiện hàng 1", "mass": 300}, {"name": "Kiện hàng 2", "mass": 350}],
	}


## Lãi một lần: principal × rate, làm tròn xu.
static func loan_interest(principal: int, rate: float) -> int:
	return roundi(principal * rate)


## Khoản vay mới. `due` là số chuyến đã chốt khi tới hạn; `asset` là "" (không thế chấp), tên nhà máy, hoặc "unit".
static func make_loan(uid: int, kind: String, principal: int, rate: float, term: int, flight_now: int, asset: String, unit_uid: int) -> Dictionary:
	return {
		"uid": uid,
		"kind": kind,
		"principal": principal,
		"owed": principal + loan_interest(principal, rate),
		"term": term,
		"due": flight_now + term,
		"rolled": false,
		"defaulted": false,
		"asset": asset,
		"unit_uid": unit_uid,
	}


## Số xu vay được khi cầm cố tài sản có giá trị `value`.
static func pledge_loan_amount(value: int) -> int:
	return floori(value * MarData.PLEDGE_RATIO)


## Nợ sau khi gia hạn một lần (cộng lãi gia hạn).
static func rollover_owed(owed: int) -> int:
	return owed + roundi(owed * MarData.ROLLOVER_RATE)


## Nợ sau khi vỡ nợ không thế chấp (cộng phạt).
static func penalty_owed(owed: int) -> int:
	return owed + roundi(owed * MarData.DEFAULT_PENALTY)


## Việc xảy ra khi khoản vay đến hạn: "repay" (tự trả), "rollover" (gia hạn), "default" (vỡ nợ).
## Tự trả khi đủ xu dư để chạy chuyến; thiếu thì gia hạn một lần; đã gia hạn mà vẫn đủ nợ gốc thì trả nốt.
static func due_action(loan: Dictionary, coins: int, reserve: int) -> String:
	var owed := int(loan.owed)
	if coins >= owed + reserve:
		return "repay"
	if not bool(loan.get("rolled", false)):
		return "rollover"
	if coins >= owed:
		return "repay"
	return "default"


## Tổng nợ còn lại của các khoản không thế chấp.
static func unsecured_outstanding(list: Array) -> int:
	var t := 0
	for l in list:
		var d := l as Dictionary
		if d.kind == "unsecured":
			t += int(d.owed)
	return t


## Gói nạp có id này, hoặc {} nếu không có.
static func find_package(package_id: String) -> Dictionary:
	for p in MarData.TOPUP_PACKAGES + MarData.GEM_PACKS:
		if String((p as Dictionary).id) == package_id:
			return p as Dictionary
	return {}


## Số kim cương để tăng tốc một công việc còn `seconds_left` giây: 1 kim cương mỗi SPEEDUP_SECONDS_PER_GEM, làm tròn lên.
static func speedup_cost(seconds_left: float) -> int:
	if seconds_left <= 0.0:
		return 0
	return maxi(1, ceili(seconds_left / MarData.SPEEDUP_SECONDS_PER_GEM))


## Số xu điểm danh của ngày thứ `streak` (1–7, lặp lại).
static func checkin_reward(streak: int) -> int:
	var rewards: Array = MarData.CHECKIN_REWARDS
	return int(rewards[(maxi(streak, 1) - 1) % rewards.size()])


## Ngày điểm danh (1–7) khi điểm danh hôm `today`. Điểm danh liên tiếp thì tăng; bỏ một ngày thì về 1.
## `last` và `today` có dạng "YYYY-MM-DD"; `last` rỗng là chưa điểm danh bao giờ.
static func checkin_streak(last: String, today: String, streak: int) -> int:
	if last == "":
		return 1
	var diff := _day_diff(last, today)
	if diff == 0:
		return maxi(streak, 1)
	if diff == 1:
		return streak % MarData.CHECKIN_REWARDS.size() + 1
	return 1


static func _day_diff(a: String, b: String) -> int:
	var ua := Time.get_unix_time_from_datetime_string(a + "T00:00:00")
	var ub := Time.get_unix_time_from_datetime_string(b + "T00:00:00")
	return roundi((ub - ua) / 86400.0)


## Tổng khối lượng (kg) của danh sách kiện.
static func total_mass_kg(crates: Array) -> int:
	var t := 0
	for c in crates:
		t += int((c as Dictionary).get("mass", 0))
	return t
