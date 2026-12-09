extends Node
## Trạng thái và thao tác của trò chơi (autoload "Game"). Không vẽ gì: giao diện (main.gd) nghe tín hiệu `changed`.
## Vòng chơi: nhận hợp đồng ở Đài chỉ huy → kiện nằm trong Kho → chuyển lên Bệ phóng (không vượt sức nâng)
## → start_launch() trả về phiếu phóng và trừ tiền nhiên liệu → cảnh bay chạy → finish_launch(plan) chốt kết quả.
## Luật tính toán nằm ở MarRules; số liệu nằm ở MarData.

## Cổng thanh toán nạp xu (hiện là giả lập; xem scripts/payment.gd).
const PAYMENT := preload("res://scripts/payment.gd")

signal changed
signal toast(msg: String)

## Khi false, không ghi file (dùng trong kiểm thử).
var save_enabled: bool = true
## Phiếu phóng đang bay (rỗng khi không bay). Không lưu: thoát giữa chừng thì kiện được đưa về kho.
var plan: Dictionary = {}

var rng := RandomNumberGenerator.new()
var s: Dictionary = {}


func _ready() -> void:
	rng.randomize()
	if not load_game():
		new_game()


func _process(_delta: float) -> void:
	var now := Time.get_unix_time_from_system()
	var done_any := false
	for key in ["craft_jobs", "ctrl_jobs", "asm_jobs"]:
		for _i in _pop_due(key, now):
			_job_done(key)
			done_any = true
	if done_any:
		save_game()
		changed.emit()


## Hoàn thành một công việc trong hàng đợi `key`: tạo ra sản phẩm tương ứng.
func _job_done(key: String) -> void:
	match key:
		"craft_jobs":
			(s.warehouse as Array).append({"uid": _next_uid(), "name": "Khung tự chế", "mass": MarData.FRAME_MASS_KG, "kind": "frame", "contract": "", "fare": 0})
			_log("Xưởng cơ khí hoàn thành một khung.")
		"ctrl_jobs":
			s.controllers = int(s.get("controllers", 0)) + 1
			_log("Xưởng điện hoàn thành một bộ điều khiển.")
		"asm_jobs":
			(s.warehouse as Array).append(_new_power_unit())
			_log("Nhà lắp ráp hoàn thành một bộ nguồn.")


# ---------- Khởi tạo và lưu ----------

func new_game() -> void:
	s = {
		"v": MarData.SAVE_VERSION,
		"coins": MarData.START_COINS,
		"contracts_done": 0,
		"crates_delivered": 0,
		"frames_delivered": 0,
		"flights": 0,
		"launches_ok": 0,
		"salvage": [],
		"workshop_built": false,
		"steel": 0,
		"craft_jobs": [],
		"parts": 0,
		"controllers": 0,
		"batteries": 0,
		"power_tests_ok": 0,
		"power_units_delivered": 0,
		"electronics_built": false,
		"assembly_built": false,
		"ctrl_jobs": [],
		"asm_jobs": [],
		"loans": [],
		"purchases": [],
		"gems": 0,
		"milestone_rewards": [],
		"checkin_last": "",
		"checkin_streak": 0,
		"recovery_used": 0,
		"uid": 0,
		"offers": [],
		"active": {},
		"warehouse": [],
		"pad": [],
		"log": [],
	}
	accept_contract(MarRules.make_starter_contract())
	_log("Trạm mở cửa. Hàng ISS đầu tiên đã có sẵn trong kho.")
	save_game()
	changed.emit()


func save_game() -> void:
	if not save_enabled:
		return
	var f := FileAccess.open(MarData.SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(s))


func load_game() -> bool:
	if not FileAccess.file_exists(MarData.SAVE_PATH):
		return false
	var f := FileAccess.open(MarData.SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var v: Variant = JSON.parse_string(f.get_as_text())
	if not (v is Dictionary) or int((v as Dictionary).get("v", 0)) != MarData.SAVE_VERSION:
		return false
	s = v
	# Kiện đang trên bệ khi thoát giữa chừng: đưa về kho, không mất.
	for c in s.pad:
		(s.warehouse as Array).append(c)
	s.pad = []
	return true


# ---------- Truy vấn ----------

func coins() -> int:
	return int(s.get("coins", 0))


func milestone() -> int:
	return MarRules.current_milestone(s)


func milestones_done() -> Array:
	return MarRules.milestones_done(s)


func active() -> Dictionary:
	return s.get("active", {}) as Dictionary


func warehouse() -> Array:
	return s.get("warehouse", []) as Array


func pad() -> Array:
	return s.get("pad", []) as Array


func offers() -> Array:
	return s.get("offers", []) as Array


func salvage() -> Array:
	return s.get("salvage", []) as Array


func pad_mass_kg() -> int:
	return MarRules.total_mass_kg(pad())


func max_payload_kg() -> int:
	return int(floor(MarRules.max_payload_t() * 1000.0))


## Lý do không thể phóng ngay bây giờ, hoặc "" nếu được phép.
func launch_block_reason() -> String:
	if not plan.is_empty():
		return "Tên lửa đang bay."
	if active().is_empty():
		return "Chưa có hợp đồng đang nhận."
	if pad().is_empty():
		return "Chưa có kiện nào trên bệ."
	if coins() < MarData.LAUNCH_COST:
		return "Cần %d xu nhiên liệu." % MarData.LAUNCH_COST
	return ""


# ---------- Hợp đồng và kiện ----------

## Nhận một hợp đồng. Kiện của hợp đồng được đưa vào kho ngay.
func accept_contract(contract: Dictionary) -> void:
	if not active().is_empty():
		_toast("Đang có một hợp đồng. Giao xong rồi mới nhận hợp đồng khác.")
		return
	var id := String(contract.id)
	s.active = contract
	for c in contract.crates:
		var d := c as Dictionary
		(s.warehouse as Array).append({
			"uid": _next_uid(),
			"name": d.name,
			"mass": int(d.mass),
			"kind": "ship",
			"contract": id,
			"fare": int(contract.fare),
		})
	_log("Nhận hợp đồng: %s (%s)." % [contract.title, id])
	_refresh_offers()
	save_game()
	changed.emit()


## Chọn một hợp đồng trong danh sách đề nghị theo chỉ số.
func accept_offer(index: int) -> void:
	var offs: Array = s.offers
	if index < 0 or index >= offs.size():
		return
	if not active().is_empty():
		_toast("Đang có một hợp đồng. Giao xong rồi mới nhận hợp đồng khác.")
		return
	var contract: Dictionary = offs[index]
	if contract.kind == "device" and not bool(s.get("assembly_built", false)):
		_toast("Cần xây Nhà lắp ráp trước khi nhận đơn thiết bị.")
		return
	offs.remove_at(index)
	accept_contract(contract)


## Đưa một kiện từ kho lên bệ. Chỉ kiện của hợp đồng đang nhận hoặc khung đúng loại mới được lên.
func move_to_pad(uid: int) -> void:
	var idx := _find_uid(warehouse(), uid)
	if idx < 0:
		return
	var c: Dictionary = warehouse()[idx]
	if c.kind == "device" and unit_pledged(uid):
		_toast("Bộ nguồn đang cầm cố: trả nợ trước khi giao.")
		return
	var act := active()
	if act.is_empty():
		_toast("Chưa có hợp đồng đang nhận.")
		return
	var ok := false
	match String(act.kind):
		"ship":
			ok = c.kind == "ship" and c.contract == act.id
		"frame":
			ok = c.kind == "frame" and c.contract == ""
		"device":
			ok = c.kind == "device" and c.contract == "" and bool(c.get("tested", false))
	if not ok:
		_toast("Kiện này không thuộc hợp đồng đang nhận.")
		return
	if act.kind == "device" and _pad_count("device") >= MarRules.device_remaining(act):
		_toast("Đơn này chỉ cần %d bộ nguồn nữa." % MarRules.device_remaining(act))
		return
	if pad_mass_kg() + int(c.mass) > max_payload_kg():
		_toast("Vượt sức nâng: tối đa %d kg." % max_payload_kg())
		return
	(s.warehouse as Array).remove_at(idx)
	(s.pad as Array).append(c)
	save_game()
	changed.emit()


func move_to_warehouse(uid: int) -> void:
	var idx := _find_uid(pad(), uid)
	if idx < 0:
		return
	var c: Dictionary = pad()[idx]
	(s.pad as Array).remove_at(idx)
	(s.warehouse as Array).append(c)
	save_game()
	changed.emit()


# ---------- Phóng ----------

## Bắt đầu một chuyến. Trả về phiếu phóng; trả về {} nếu không được phép.
## Tiền nhiên liệu trừ ngay; sự cố được quyết định ngay nhưng chỉ hiện khi cảnh bay chạy xong.
func start_launch() -> Dictionary:
	var reason := launch_block_reason()
	if reason != "":
		_toast(reason)
		return {}
	var payload_t := pad_mass_kg() / 1000.0
	var max_t := MarRules.max_payload_t()
	var fail := MarRules.fail_chance(payload_t, max_t)
	plan = {
		"payload_t": payload_t,
		"max_t": max_t,
		"dv_budget": MarRules.dv_budget(payload_t),
		"dv_need": MarRules.required_dv(),
		"fail_chance": fail,
		"success": rng.randf() >= fail,
		"crates": pad().size(),
		"mass_kg": pad_mass_kg(),
		"contract": String(active().get("id", "")),
	}
	s.coins = coins() - MarData.LAUNCH_COST
	s.flights = int(s.flights) + 1
	_log("Phóng %s với %d kiện (%d kg)." % [MarData.ROCKET.name, pad().size(), pad_mass_kg()])
	save_game()
	changed.emit()
	return plan


## Chốt kết quả chuyến bay sau khi cảnh bay chạy xong.
## Thành công: giao kiện, trả cước, rơi hồi vận, đóng hợp đồng nếu đủ kiện.
## Sự cố: kiện được đưa về kho (đường phục hồi), chỉ mất nhiên liệu.
func finish_launch(result: Dictionary) -> void:
	plan = {}
	var act := active()
	if not bool(result.get("success", false)):
		for c in pad():
			(s.warehouse as Array).append(c)
		s.pad = []
		_log("Sự cố khi phóng. Kiện đã về kho, nhiên liệu đã mất.")
		_toast("Sự cố khi phóng. Kiện đã về kho.")
	else:
		var delivered_frame := false
		var delivered_device := 0
		var delivered := 0
		for c in pad():
			var d := c as Dictionary
			if d.kind == "frame":
				delivered_frame = true
				s.coins = coins() + MarData.FRAME_FARE
			elif d.kind == "device":
				delivered_device += 1
				s.coins = coins() + MarData.DEVICE_FARE
			else:
				s.coins = coins() + int(d.fare)
			s.crates_delivered = int(s.crates_delivered) + 1
			delivered += 1
		s.pad = []
		s.launches_ok = int(s.launches_ok) + 1
		if delivered_frame:
			s.frames_delivered = int(s.frames_delivered) + 1
		if delivered_device > 0:
			s.power_units_delivered = int(s.get("power_units_delivered", 0)) + delivered_device
			if not act.is_empty():
				act["delivered"] = int(act.get("delivered", 0)) + delivered_device
		_log("Giao %d kiện lên ISS." % delivered)
		var roll := MarRules.roll_salvage(rng, salvage().size())
		if roll != "":
			(s.salvage as Array).append(roll)
			_log("Hồi vận: %s." % MarData.SALVAGE_NAMES[roll])
		if _contract_finished(act, delivered_frame):
			s.contracts_done = int(s.contracts_done) + 1
			_log("Hoàn thành hợp đồng %s." % act.get("title", ""))
			s.active = {}
		_toast("Giao thành công %d kiện lên ISS." % delivered)
	_reward_milestones()
	_process_loans()
	_recover_if_broke()
	_refresh_offers()
	save_game()
	changed.emit()


func _contract_finished(act: Dictionary, delivered_frame: bool) -> bool:
	if act.is_empty():
		return false
	if act.kind == "frame":
		return delivered_frame
	if act.kind == "device":
		return MarRules.device_remaining(act) == 0
	for c in warehouse():
		if c.contract == act.id:
			return false
	for c in pad():
		if c.contract == act.id:
			return false
	return true


# ---------- Xưởng cơ khí ----------

func workshop_unlocked() -> bool:
	return (milestones_done() as Array)[1]


func build_workshop() -> void:
	if bool(s.workshop_built):
		return
	if not workshop_unlocked():
		_toast("Chưa mở xưởng: cần hoàn thành mốc 2.")
		return
	if coins() < MarData.WORKSHOP_BUILD_COST:
		_toast("Cần %d xu để xây xưởng." % MarData.WORKSHOP_BUILD_COST)
		return
	s.coins = coins() - MarData.WORKSHOP_BUILD_COST
	s.workshop_built = true
	_log("Xây xong Xưởng cơ khí.")
	_refresh_offers()
	save_game()
	changed.emit()


func buy_steel(units: int = 1) -> void:
	var cost := units * MarData.STEEL_PRICE
	if coins() < cost:
		_toast("Không đủ xu mua thép.")
		return
	s.coins = coins() - cost
	s.steel = int(s.steel) + units
	save_game()
	changed.emit()


func craft_frame() -> void:
	if not bool(s.workshop_built):
		_toast("Xưởng chưa xây.")
		return
	if int(s.steel) < MarData.STEEL_PER_FRAME:
		_toast("Cần %d thép để làm một khung." % MarData.STEEL_PER_FRAME)
		return
	s.steel = int(s.steel) - MarData.STEEL_PER_FRAME
	(s.craft_jobs as Array).append(Time.get_unix_time_from_system() + MarData.FRAME_CRAFT_SECONDS)
	_log("Bắt đầu chế tạo một khung.")
	save_game()
	changed.emit()


# ---------- Xưởng điện, Nhà lắp ráp và bộ nguồn (mốc 4) ----------

## Xưởng điện và Nhà lắp ráp mở khi bước vào mốc 4 (đạt mốc 3).
func industry_unlocked() -> bool:
	return bool((milestones_done() as Array)[2])


func build_electronics() -> void:
	if bool(s.get("electronics_built", false)):
		return
	if not industry_unlocked():
		_toast("Chưa mở Xưởng điện: cần hoàn thành mốc 3.")
		return
	if coins() < MarData.ELECTRONICS_BUILD_COST:
		_toast("Cần %d xu để xây Xưởng điện." % MarData.ELECTRONICS_BUILD_COST)
		return
	s.coins = coins() - MarData.ELECTRONICS_BUILD_COST
	s.electronics_built = true
	_log("Xây xong Xưởng điện.")
	save_game()
	changed.emit()


func buy_part(units: int = 1) -> void:
	if not bool(s.get("electronics_built", false)):
		_toast("Xưởng điện chưa xây.")
		return
	var cost := units * MarData.PART_PRICE
	if coins() < cost:
		_toast("Không đủ xu mua linh kiện.")
		return
	s.coins = coins() - cost
	s.parts = int(s.get("parts", 0)) + units
	save_game()
	changed.emit()


func craft_controller() -> void:
	if not bool(s.get("electronics_built", false)):
		_toast("Xưởng điện chưa xây.")
		return
	if int(s.get("parts", 0)) < MarData.PARTS_PER_CONTROLLER:
		_toast("Cần %d linh kiện để làm một bộ điều khiển." % MarData.PARTS_PER_CONTROLLER)
		return
	s.parts = int(s.get("parts", 0)) - MarData.PARTS_PER_CONTROLLER
	_job_list("ctrl_jobs").append(Time.get_unix_time_from_system() + MarData.CONTROLLER_CRAFT_SECONDS)
	_log("Bắt đầu chế tạo một bộ điều khiển.")
	save_game()
	changed.emit()


func build_assembly() -> void:
	if bool(s.get("assembly_built", false)):
		return
	if not industry_unlocked():
		_toast("Chưa mở Nhà lắp ráp: cần hoàn thành mốc 3.")
		return
	if coins() < MarData.ASSEMBLY_BUILD_COST:
		_toast("Cần %d xu để xây Nhà lắp ráp." % MarData.ASSEMBLY_BUILD_COST)
		return
	s.coins = coins() - MarData.ASSEMBLY_BUILD_COST
	s.assembly_built = true
	_log("Xây xong Nhà lắp ráp.")
	save_game()
	changed.emit()


func buy_battery() -> void:
	if not bool(s.get("assembly_built", false)):
		_toast("Nhà lắp ráp chưa xây.")
		return
	if coins() < MarData.BATTERY_PRICE:
		_toast("Không đủ xu mua pin.")
		return
	s.coins = coins() - MarData.BATTERY_PRICE
	s.batteries = int(s.get("batteries", 0)) + 1
	save_game()
	changed.emit()


## Lý do chưa ghép được bộ nguồn, hoặc "" nếu được phép.
func assembly_block_reason() -> String:
	if not bool(s.get("assembly_built", false)):
		return "Nhà lắp ráp chưa xây."
	if int(s.get("controllers", 0)) < 1:
		return "Cần một bộ điều khiển từ Xưởng điện."
	if MarRules.battery_source(s) == "":
		return "Cần một pin: mua pin tiêu chuẩn hoặc có cụm pin thu hồi."
	if _find_spare_frame() < 0:
		return "Cần một khung trong kho (làm ở Xưởng cơ khí)."
	return ""


## Ghép một bộ nguồn: tiêu hao một khung, một bộ điều khiển và một pin. Xong sau ASSEMBLY_SECONDS.
func assemble_power_unit() -> void:
	var reason := assembly_block_reason()
	if reason != "":
		_toast(reason)
		return
	var src := MarRules.battery_source(s)
	(s.warehouse as Array).remove_at(_find_spare_frame())
	s.controllers = int(s.get("controllers", 0)) - 1
	if src == "salvage":
		(s.salvage as Array).erase(MarData.SALVAGE_BATTERY)
	else:
		s.batteries = int(s.get("batteries", 0)) - 1
	_job_list("asm_jobs").append(Time.get_unix_time_from_system() + MarData.ASSEMBLY_SECONDS)
	_log("Bắt đầu ghép một bộ nguồn (pin %s)." % ("thu hồi" if src == "salvage" else "tiêu chuẩn"))
	save_game()
	changed.emit()


## Chạy thử một bộ nguồn tại cảng. Bộ nguồn vẫn còn trong kho, có thể giao sau.
func test_power_unit(uid: int) -> void:
	var idx := _find_uid(warehouse(), uid)
	if idx < 0:
		return
	var c: Dictionary = warehouse()[idx]
	if c.kind != "device" or bool(c.get("tested", false)):
		return
	c.tested = true
	s.power_tests_ok = int(s.get("power_tests_ok", 0)) + 1
	_log("Chạy thử bộ nguồn tại cảng: đạt.")
	_toast("Chạy thử bộ nguồn đạt.")
	_reward_milestones()
	save_game()
	changed.emit()


func _find_spare_frame() -> int:
	for i in warehouse().size():
		var c: Dictionary = warehouse()[i]
		if c.kind == "frame" and c.contract == "":
			return i
	return -1


func _pad_count(kind: String) -> int:
	var n := 0
	for c in pad():
		if (c as Dictionary).kind == kind:
			n += 1
	return n


func _new_power_unit() -> Dictionary:
	var d := MarRules.make_power_unit()
	d["uid"] = _next_uid()
	return d


# ---------- Kim cương, điểm danh, tăng tốc ----------

func gems() -> int:
	return int(s.get("gems", 0))


## Kim cương chỉ có từ: nạp tiền ("nap"), thưởng mốc ("moc"), sự kiện ("su_kien"). Nguồn khác bị bỏ qua.
func _grant_gems(amount: int, source: String) -> void:
	if amount <= 0 or not (source in ["nap", "moc", "su_kien"]):
		return
	s.gems = gems() + amount


## Thưởng kim cương một lần cho mỗi mốc đã đạt.
func _reward_milestones() -> void:
	var done := milestones_done()
	var got := _list("milestone_rewards")
	for i in done.size():
		if done[i] and not got.has(i + 1):
			got.append(i + 1)
			_grant_gems(MarData.MILESTONE_GEMS, "moc")
			_log("Đạt mốc %d: thưởng %d kim cương." % [i + 1, MarData.MILESTONE_GEMS])
			_toast("Đạt mốc %d: +%d kim cương." % [i + 1, MarData.MILESTONE_GEMS])


func checkin_claimed_today() -> bool:
	return String(s.get("checkin_last", "")) == Time.get_date_string_from_system()


## Ngày điểm danh (1–7) sẽ nhận, hoặc ngày vừa nhận nếu hôm nay đã điểm danh.
func checkin_next_day() -> int:
	return MarRules.checkin_streak(String(s.get("checkin_last", "")), Time.get_date_string_from_system(), int(s.get("checkin_streak", 0)))


func check_in() -> void:
	if checkin_claimed_today():
		_toast("Hôm nay đã điểm danh.")
		return
	var today := Time.get_date_string_from_system()
	var streak := checkin_next_day()
	var reward := MarRules.checkin_reward(streak)
	s.checkin_last = today
	s.checkin_streak = streak
	s.coins = coins() + reward
	_log("Điểm danh ngày %d: +%d xu." % [streak, reward])
	_toast("Điểm danh ngày %d: +%d xu." % [streak, reward])
	save_game()
	changed.emit()


func _list(key: String) -> Array:
	if not s.has(key):
		s[key] = []
	return s[key] as Array


## Số giây còn lại của một công việc trong hàng đợi (0 nếu đã xong hoặc không có).
func job_seconds_left(key: String, idx: int) -> float:
	var jobs := _list(key)
	if idx < 0 or idx >= jobs.size():
		return 0.0
	return maxf(0.0, float(jobs[idx]) - Time.get_unix_time_from_system())


## Tăng tốc một công việc bằng kim cương: hoàn thành ngay.
func speed_up(key: String, idx: int) -> void:
	var jobs := _list(key)
	if idx < 0 or idx >= jobs.size():
		return
	var cost := MarRules.speedup_cost(job_seconds_left(key, idx))
	if gems() < cost:
		_toast("Cần %d kim cương để tăng tốc." % cost)
		return
	s.gems = gems() - cost
	jobs.remove_at(idx)
	_job_done(key)
	_log("Tăng tốc: dùng %d kim cương." % cost)
	save_game()
	changed.emit()


# ---------- Nạp xu ----------

## Nạp xu một gói qua cổng thanh toán (hiện là giả lập, không thu tiền thật).
func buy_package(package_id: String) -> void:
	if MarRules.find_package(package_id).is_empty():
		_toast("Gói nạp không tồn tại.")
		return
	var res: Dictionary = PAYMENT.request(package_id)
	if not bool(res.get("ok", false)):
		_toast(String(res.get("message", "Thanh toán chưa thành công.")))
		return
	grant_purchase(String(res.get("tx_id", "")), package_id)


## Cộng xu của một giao dịch đã xác nhận. Mỗi mã giao dịch chỉ được cộng một lần.
func grant_purchase(tx_id: String, package_id: String) -> bool:
	var pkg := MarRules.find_package(package_id)
	if pkg.is_empty() or tx_id == "":
		return false
	var done := _purchase_list()
	if done.has(tx_id):
		_toast("Giao dịch này đã được cộng xu.")
		return false
	done.append(tx_id)
	if pkg.has("gems"):
		_grant_gems(int(pkg.gems), "nap")
		_log("Nạp %d kim cương (%s, giả lập)." % [int(pkg.gems), tx_id])
		_toast("Đã nạp %d kim cương (giả lập)." % int(pkg.gems))
	else:
		s.coins = coins() + int(pkg.coins)
		_log("Nạp %d xu (%s, giả lập)." % [int(pkg.coins), tx_id])
		_toast("Đã nạp %d xu (giả lập)." % int(pkg.coins))
	save_game()
	changed.emit()
	return true


func _purchase_list() -> Array:
	if not s.has("purchases"):
		s["purchases"] = []
	return s["purchases"] as Array


# ---------- Tài chính: ghi nợ và cầm cố ----------

func loans() -> Array:
	return _loan_list()


func unsecured_outstanding() -> int:
	return MarRules.unsecured_outstanding(_loan_list())


func building_pledged(key: String) -> bool:
	for l in _loan_list():
		if String((l as Dictionary).get("asset", "")) == key:
			return true
	return false


func unit_pledged(uid: int) -> bool:
	for l in _loan_list():
		var d := l as Dictionary
		if d.kind == "pledge" and int(d.get("unit_uid", -1)) == uid:
			return true
	return false


func building_built(key: String) -> bool:
	match key:
		"workshop":
			return bool(s.get("workshop_built", false))
		"electronics":
			return bool(s.get("electronics_built", false))
		"assembly":
			return bool(s.get("assembly_built", false))
	return false


## Giá trị ước tính của nhà máy để cầm cố: đúng bằng chi phí xây.
func building_value(key: String) -> int:
	match key:
		"workshop":
			return MarData.WORKSHOP_BUILD_COST
		"electronics":
			return MarData.ELECTRONICS_BUILD_COST
		"assembly":
			return MarData.ASSEMBLY_BUILD_COST
	return 0


## Lý do chưa được vay hoặc cầm cố thêm, hoặc "" nếu được phép.
func borrow_block_reason() -> String:
	for l in _loan_list():
		if bool((l as Dictionary).get("defaulted", false)):
			return "Đang có khoản vỡ nợ: trả xong mới vay hoặc cầm cố thêm."
	return ""


## Vay không thế chấp. Nhận đủ `amount` xu ngay; trả `amount` + lãi sau UNSECURED_TERM chuyến.
func borrow_unsecured(amount: int) -> void:
	var reason := borrow_block_reason()
	if reason != "":
		_toast(reason)
		return
	var cost := amount + MarRules.loan_interest(amount, MarData.UNSECURED_RATE)
	var room := MarData.UNSECURED_LIMIT - unsecured_outstanding()
	if amount <= 0 or cost > room:
		_toast("Hạn mức không thế chấp còn %d xu." % maxi(room, 0))
		return
	_loan_list().append(MarRules.make_loan(_next_uid(), "unsecured", amount, MarData.UNSECURED_RATE, MarData.UNSECURED_TERM, int(s.flights), "", -1))
	s.coins = coins() + amount
	_log("Vay %d xu không thế chấp, hạn %d chuyến." % [amount, MarData.UNSECURED_TERM])
	save_game()
	changed.emit()


## Cầm cố nhà máy đã xây. Nhà máy vẫn chạy; vỡ nợ thì bị tịch thu.
func pledge_building(key: String) -> void:
	if not building_built(key):
		_toast("%s chưa xây." % MarData.BUILDING_NAMES[key])
		return
	if building_pledged(key):
		_toast("%s đã được cầm cố." % MarData.BUILDING_NAMES[key])
		return
	_pledge(key, -1, building_value(key))


## Cầm cố một bộ nguồn trong kho. Bộ đang cầm cố không lên bệ được cho đến khi trả nợ.
func pledge_unit(uid: int) -> void:
	var idx := _find_uid(warehouse(), uid)
	if idx < 0 or (warehouse()[idx] as Dictionary).kind != "device":
		return
	if unit_pledged(uid):
		_toast("Bộ nguồn này đã được cầm cố.")
		return
	_pledge("unit", uid, MarData.UNIT_VALUE)


func _pledge(asset: String, unit_uid: int, value: int) -> void:
	var reason := borrow_block_reason()
	if reason != "":
		_toast(reason)
		return
	var amount := MarRules.pledge_loan_amount(value)
	_loan_list().append(MarRules.make_loan(_next_uid(), "pledge", amount, MarData.PLEDGE_RATE, MarData.PLEDGE_TERM, int(s.flights), asset, unit_uid))
	s.coins = coins() + amount
	var what := "bộ nguồn" if asset == "unit" else String(MarData.BUILDING_NAMES[asset])
	_log("Cầm cố %s, vay %d xu, hạn %d chuyến." % [what, amount, MarData.PLEDGE_TERM])
	save_game()
	changed.emit()


## Trả một phần hoặc toàn bộ một khoản vay. Trả đủ thì khoản vay đóng và tài sản được giải tỏa.
func repay_loan(loan_id: int, amount: int) -> void:
	var list := _loan_list()
	var idx := _find_uid(list, loan_id)
	if idx < 0:
		return
	var l: Dictionary = list[idx]
	var pay := mini(amount, mini(int(l.owed), coins()))
	if pay <= 0:
		_toast("Không đủ xu để trả.")
		return
	s.coins = coins() - pay
	l["owed"] = int(l.owed) - pay
	if int(l.owed) <= 0:
		list.remove_at(idx)
		_log("Trả hết khoản vay #%d." % loan_id)
	else:
		_log("Trả %d xu cho khoản vay #%d, còn nợ %d." % [pay, loan_id, int(l.owed)])
	save_game()
	changed.emit()


## Xử lý các khoản vay sau mỗi chuyến đã chốt: tự trả, gia hạn, hoặc vỡ nợ.
func _process_loans() -> void:
	var list := _loan_list()
	var i := 0
	while i < list.size():
		var l: Dictionary = list[i]
		var owed := int(l.owed)
		var closed := false
		if bool(l.get("defaulted", false)):
			if coins() >= owed + MarData.LAUNCH_COST:
				s.coins = coins() - owed
				_log("Tự trả khoản vay vỡ nợ #%d: %d xu." % [int(l.uid), owed])
				closed = true
		elif int(s.flights) >= int(l.due):
			match MarRules.due_action(l, coins(), MarData.LAUNCH_COST):
				"repay":
					s.coins = coins() - owed
					_log("Tự trả khoản vay #%d đến hạn: %d xu." % [int(l.uid), owed])
					closed = true
				"rollover":
					l["owed"] = MarRules.rollover_owed(owed)
					l["due"] = int(s.flights) + int(l.term)
					l["rolled"] = true
					_log("Gia hạn khoản vay #%d: còn nợ %d xu, hạn chuyến %d." % [int(l.uid), int(l.owed), int(l.due)])
				"default":
					if String(l.kind) == "pledge":
						_seize(l)
						closed = true
					else:
						l["owed"] = MarRules.penalty_owed(owed)
						l["defaulted"] = true
						_log("Vỡ nợ khoản vay #%d: đã cộng phạt, còn nợ %d xu." % [int(l.uid), int(l.owed)])
		if closed:
			list.remove_at(i)
		else:
			i += 1


## Tịch thu tài sản cầm cố. Nhà máy bị tịch thu thì mẻ đang làm trong đó bị hủy (không hoàn vật tư).
func _seize(l: Dictionary) -> void:
	var asset := String(l.asset)
	if asset == "unit":
		var idx := _find_uid(warehouse(), int(l.unit_uid))
		if idx >= 0:
			(s.warehouse as Array).remove_at(idx)
		_log("Tịch thu bộ nguồn cầm cố vì không trả được nợ.")
		_toast("Tịch thu bộ nguồn cầm cố vì nợ.")
		return
	match asset:
		"workshop":
			s.workshop_built = false
			s.craft_jobs = []
		"electronics":
			s.electronics_built = false
			s.ctrl_jobs = []
		"assembly":
			s.assembly_built = false
			s.asm_jobs = []
	_log("Tịch thu %s vì không trả được nợ cầm cố. Mẻ đang làm bị hủy." % MarData.BUILDING_NAMES[asset])
	_toast("Tịch thu %s vì nợ cầm cố." % MarData.BUILDING_NAMES[asset])


func _loan_list() -> Array:
	if not s.has("loans"):
		s["loans"] = []
	return s["loans"] as Array


# ---------- Nội bộ ----------

## Số công việc đã đến hạn trong hàng đợi `key` (theo thời gian thực); bỏ khỏi hàng đợi.
func _pop_due(key: String, now: float) -> int:
	var jobs: Array = s.get(key, [])
	var n := 0
	while not jobs.is_empty() and now >= float(jobs[0]):
		jobs.pop_front()
		n += 1
	return n


func _job_list(key: String) -> Array:
	if not s.has(key):
		s[key] = []
	return s[key] as Array


func _recover_if_broke() -> void:
	if coins() >= MarData.LAUNCH_COST or int(s.recovery_used) >= MarData.RECOVERY_MAX:
		return
	s.recovery_used = int(s.recovery_used) + 1
	s.coins = coins() + MarData.RECOVERY_FUND
	_log("Quỹ phục hồi cấp %d xu." % MarData.RECOVERY_FUND)
	_toast("Quỹ phục hồi cấp %d xu để tiếp tục." % MarData.RECOVERY_FUND)


## Sau khi đạt mốc 1, bảng đề nghị luôn có ba hợp đồng; sau khi xây xưởng, có thêm hợp đồng khung.
func _refresh_offers() -> void:
	if not (milestones_done() as Array)[0]:
		s.offers = []
		return
	var offs: Array = s.offers
	var has_frame: bool = active().get("kind", "") == "frame"
	var has_device: bool = active().get("kind", "") == "device"
	for o in offs:
		if o.kind == "frame":
			has_frame = true
		if o.kind == "device":
			has_device = true
	if bool(s.workshop_built) and not has_frame and int(s.frames_delivered) == 0:
		offs.append(MarRules.make_frame_contract(_next_seq()))
	if industry_unlocked() and not has_device:
		offs.append(MarRules.make_device_contract(_next_seq()))
	while offs.size() < 3:
		offs.append(MarRules.make_iss_contract(_next_seq(), rng))
	s.offers = offs


func _next_seq() -> int:
	s.seq = int(s.get("seq", 0)) + 1
	return int(s.seq)


func _next_uid() -> int:
	s.uid = int(s.uid) + 1
	return int(s.uid)


func _find_uid(list: Array, uid: int) -> int:
	for i in list.size():
		if int((list[i] as Dictionary).get("uid", -1)) == uid:
			return i
	return -1


func _log(msg: String) -> void:
	var log_arr: Array = s.log
	log_arr.append(msg)
	while log_arr.size() > 40:
		log_arr.pop_front()


func _toast(msg: String) -> void:
	toast.emit(msg)
