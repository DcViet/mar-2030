extends Control
## Giao diện MAR 2030, dựng bằng code. Không có luật chơi ở đây: mọi thao tác gọi vào Game, và vẽ lại khi Game báo `changed`.

const TAB_TITLES := ["Đài chỉ huy", "Bệ phóng", "Xưởng & kho"]
const TOAST_SECONDS := 4.0

var _top: Label
var _tabs: TabContainer
var _pages: Array[VBoxContainer] = []
var _toast_label: Label
var _toast_left := 0.0
var _flight: FlightView


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	Game.changed.connect(_refresh)
	Game.toast.connect(_show_toast)
	_refresh()


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast_label.text = ""


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.08, 0.13)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_right = -16
	root.offset_top = 12
	root.offset_bottom = -12
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	_top = Label.new()
	_top.add_theme_font_size_override("font_size", 20)
	root.add_child(_top)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)
	for title in TAB_TITLES:
		var scroll := ScrollContainer.new()
		scroll.name = "Tab%d" % _pages.size()
		_tabs.add_child(scroll)
		_tabs.set_tab_title(_pages.size(), title)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 6)
		scroll.add_child(box)
		_pages.append(box)

	_toast_label = Label.new()
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	root.add_child(_toast_label)

	_flight = FlightView.new()
	add_child(_flight)
	_flight.finished.connect(_on_flight_finished)


func _refresh() -> void:
	var ms := Game.milestone()
	var goal := "Đã xong mọi mốc của bản này. %s" % MarData.NEXT_LOCKED if ms > MarData.MILESTONES.size() else "Mốc %d: %s — %s" % [ms, MarData.MILESTONES[ms - 1].title, MarData.MILESTONES[ms - 1].goal]
	_top.text = "MAR 2030 · Xu: %d · %s" % [Game.coins(), goal]
	_clear(_pages[0])
	_build_command(_pages[0])
	_clear(_pages[1])
	_build_launch(_pages[1])
	_clear(_pages[2])
	_build_workshop(_pages[2])


func _clear(box: VBoxContainer) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


# ---------- Tab 1: Đài chỉ huy ----------

func _build_command(box: VBoxContainer) -> void:
	var act := Game.active()
	if act.is_empty():
		box.add_child(_label("Chưa có hợp đồng đang nhận. Chọn một hợp đồng bên dưới.", 16))
	else:
		var left := Game.warehouse().filter(func(c): return c.contract == act.get("id", "")).size()
		var on_pad := Game.pad().filter(func(c): return c.contract == act.get("id", "")).size()
		var txt := "Đang nhận: %s · còn trong kho %d kiện · trên bệ %d kiện" % [act.title, left, on_pad]
		if act.kind == "frame":
			txt = "Đang nhận: %s · cần một khung trong kho hoặc trên bệ" % act.title
		elif act.kind == "device":
			txt = "Đang nhận: %s · đã giao %d/%d bộ · trên bệ %d bộ" % [act.title, int(act.get("delivered", 0)), int(act.get("units", 0)), Game.pad().filter(func(c): return c.kind == "device").size()]
		box.add_child(_label(txt, 17))
	if not (Game.milestones_done() as Array)[0]:
		box.add_child(_label("Hoàn thành mốc 1 để mở bảng hợp đồng thường xuyên.", 14))
	for i in Game.offers().size():
		var o: Dictionary = Game.offers()[i]
		var row := HBoxContainer.new()
		var detail := "Cước %d xu mỗi kiện, %d kiện" % [o.fare, o.crates.size()]
		if o.kind == "frame":
			detail = "Cước %d xu cho một khung đạt yêu cầu" % o.fare
		elif o.kind == "device":
			detail = "Cước %d xu mỗi bộ nguồn đã chạy thử, cần %d bộ" % [o.fare, o.units]
			if not bool(Game.s.get("assembly_built", false)):
				detail += " · cần xây Nhà lắp ráp trước"
		row.add_child(_label("%s · %s" % [o.title, detail], 15))
		var btn := Button.new()
		btn.text = "Nhận"
		btn.disabled = not act.is_empty()
		btn.pressed.connect(Game.accept_offer.bind(i))
		row.add_child(btn)
		box.add_child(row)
	box.add_child(HSeparator.new())
	box.add_child(_label("Mốc chiến dịch", 17))
	var done := Game.milestones_done()
	var cur := Game.milestone()
	for i in MarData.MILESTONES.size():
		var m: Dictionary = MarData.MILESTONES[i]
		var state := "Đạt" if done[i] else ("Đang làm" if i + 1 == cur else "Chưa")
		box.add_child(_label("%d. %s — %s · %s" % [m.id, m.title, state, m.goal], 14))
	box.add_child(HSeparator.new())
	_build_finance(box)
	_build_checkin(box)
	_build_topup(box)
	box.add_child(_label("Nhật ký", 17))
	var log_arr: Array = Game.s.log
	for i in range(maxi(0, log_arr.size() - 8), log_arr.size()):
		box.add_child(_label("· " + String(log_arr[i]), 13))


# ---------- Tab 2: Bệ phóng ----------

func _build_launch(box: VBoxContainer) -> void:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	box.add_child(cols)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	left.add_child(_label("Kho", 17))
	for c in Game.warehouse():
		var row := HBoxContainer.new()
		row.add_child(_label(_crate_text(c), 14))
		var btn := Button.new()
		btn.text = "→ Bệ"
		btn.pressed.connect(Game.move_to_pad.bind(int(c.uid)))
		row.add_child(btn)
		left.add_child(row)
	if Game.warehouse().is_empty():
		left.add_child(_label("Kho trống.", 14))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(_label("Bệ phóng", 17))
	for c in Game.pad():
		var row := HBoxContainer.new()
		row.add_child(_label(_crate_text(c), 14))
		var btn := Button.new()
		btn.text = "← Kho"
		btn.pressed.connect(Game.move_to_warehouse.bind(int(c.uid)))
		row.add_child(btn)
		right.add_child(row)
	if Game.pad().is_empty():
		right.add_child(_label("Chưa có kiện trên bệ.", 14))

	box.add_child(HSeparator.new())
	var payload_t := Game.pad_mass_kg() / 1000.0
	var max_t := MarRules.max_payload_t()
	box.add_child(_label("Tải trên bệ: %s kg · tối đa %s kg (sức nâng của %s)" % [Game.pad_mass_kg(), Game.max_payload_kg(), MarData.ROCKET.name], 15))
	box.add_child(_label("Δv tên lửa: %s m/s · tới ISS cần: %s m/s" % [_int(MarRules.dv_budget(payload_t)), _int(MarRules.required_dv())], 15))
	box.add_child(_label("Rủi ro sự cố: %d %% · nhiên liệu: %d xu" % [roundi(MarRules.fail_chance(payload_t, max_t) * 100.0), MarData.LAUNCH_COST], 15))
	var btn_launch := Button.new()
	btn_launch.text = "PHÓNG"
	var reason := Game.launch_block_reason()
	btn_launch.disabled = reason != ""
	btn_launch.pressed.connect(_on_launch)
	box.add_child(btn_launch)
	if reason != "":
		box.add_child(_label(reason, 14))


func _crate_text(c: Dictionary) -> String:
	var where := ""
	match String(c.kind):
		"frame":
			where = "kho khung"
		"device":
			where = "bộ nguồn đã chạy thử" if bool(c.get("tested", false)) else "bộ nguồn chưa chạy thử"
			if Game.unit_pledged(int(c.get("uid", -1))):
				where += ", đang cầm cố"
		_:
			where = "hợp đồng %s" % c.contract
	return "%s · %d kg · %s" % [c.name, int(c.mass), where]


func _on_launch() -> void:
	var p := Game.start_launch()
	if p.is_empty():
		return
	_flight.play(p)


func _on_flight_finished(p: Dictionary) -> void:
	Game.finish_launch(p)


# ---------- Tab 3: Xưởng & kho ----------

func _build_workshop(box: VBoxContainer) -> void:
	box.add_child(_label("Xưởng cơ khí", 17))
	if not Game.workshop_unlocked():
		box.add_child(_label("Xưởng mở khi đạt mốc 2 (hai hợp đồng và một món hồi vận).", 15))
	elif not bool(Game.s.workshop_built):
		box.add_child(_label("Chưa xây. Chi phí %d xu." % MarData.WORKSHOP_BUILD_COST, 15))
		var b := Button.new()
		b.text = "Xây xưởng (%d xu)" % MarData.WORKSHOP_BUILD_COST
		b.pressed.connect(Game.build_workshop)
		box.add_child(b)
	else:
		var jobs: Array = Game.s.craft_jobs
		box.add_child(_label("Đã xây. Thép: %d · mẻ đang làm: %d · khung đã giao: %d" % [int(Game.s.steel), jobs.size(), int(Game.s.frames_delivered)], 15))
		var row := HBoxContainer.new()
		var buy := Button.new()
		buy.text = "Mua 1 thép (%d xu)" % MarData.STEEL_PRICE
		buy.pressed.connect(Game.buy_steel.bind(1))
		row.add_child(buy)
		var craft := Button.new()
		craft.text = "Chế tạo khung (%d thép, %d giây)" % [MarData.STEEL_PER_FRAME, roundi(MarData.FRAME_CRAFT_SECONDS)]
		craft.pressed.connect(Game.craft_frame)
		row.add_child(craft)
		box.add_child(row)
	_build_electronics(box)
	_build_assembly(box)
	_build_queue(box)
	box.add_child(HSeparator.new())
	box.add_child(_label("Hồi vận", 17))
	if Game.salvage().is_empty():
		box.add_child(_label("Chưa có món hồi vận nào.", 14))
	for id in Game.salvage():
		box.add_child(_label("· %s" % MarData.SALVAGE_NAMES[id], 14))


func _build_electronics(box: VBoxContainer) -> void:
	box.add_child(HSeparator.new())
	box.add_child(_label("Xưởng điện", 17))
	if not Game.industry_unlocked():
		box.add_child(_label("Mở khi đạt mốc 3 (giao khung lên ISS).", 15))
		return
	if not bool(Game.s.get("electronics_built", false)):
		box.add_child(_label("Chưa xây. Chi phí %d xu." % MarData.ELECTRONICS_BUILD_COST, 15))
		var b := Button.new()
		b.text = "Xây Xưởng điện (%d xu)" % MarData.ELECTRONICS_BUILD_COST
		b.pressed.connect(Game.build_electronics)
		box.add_child(b)
		return
	box.add_child(_label("Linh kiện: %d · bộ điều khiển: %d · mẻ đang làm: %d" % [int(Game.s.get("parts", 0)), int(Game.s.get("controllers", 0)), (Game.s.get("ctrl_jobs", []) as Array).size()], 15))
	var row := HBoxContainer.new()
	var buy := Button.new()
	buy.text = "Mua 1 linh kiện (%d xu)" % MarData.PART_PRICE
	buy.pressed.connect(Game.buy_part.bind(1))
	row.add_child(buy)
	var craft := Button.new()
	craft.text = "Chế tạo bộ điều khiển (%d linh kiện, %d giây)" % [MarData.PARTS_PER_CONTROLLER, roundi(MarData.CONTROLLER_CRAFT_SECONDS)]
	craft.pressed.connect(Game.craft_controller)
	row.add_child(craft)
	box.add_child(row)


func _build_assembly(box: VBoxContainer) -> void:
	box.add_child(HSeparator.new())
	box.add_child(_label("Nhà lắp ráp", 17))
	if not Game.industry_unlocked():
		box.add_child(_label("Mở khi đạt mốc 3 (giao khung lên ISS).", 15))
		return
	if not bool(Game.s.get("assembly_built", false)):
		box.add_child(_label("Chưa xây. Chi phí %d xu." % MarData.ASSEMBLY_BUILD_COST, 15))
		var b := Button.new()
		b.text = "Xây Nhà lắp ráp (%d xu)" % MarData.ASSEMBLY_BUILD_COST
		b.pressed.connect(Game.build_assembly)
		box.add_child(b)
		return
	var salvage_batteries := Game.salvage().filter(func(id): return id == MarData.SALVAGE_BATTERY).size()
	box.add_child(_label("Bộ điều khiển: %d · pin tiêu chuẩn: %d · cụm pin thu hồi: %d · đang ghép: %d" % [int(Game.s.get("controllers", 0)), int(Game.s.get("batteries", 0)), salvage_batteries, (Game.s.get("asm_jobs", []) as Array).size()], 15))
	var row := HBoxContainer.new()
	var buy_bat := Button.new()
	buy_bat.text = "Mua pin tiêu chuẩn (%d xu)" % MarData.BATTERY_PRICE
	buy_bat.pressed.connect(Game.buy_battery)
	row.add_child(buy_bat)
	var asm := Button.new()
	asm.text = "Ghép bộ nguồn (1 khung, 1 bộ điều khiển, 1 pin; %d giây)" % roundi(MarData.ASSEMBLY_SECONDS)
	var reason := Game.assembly_block_reason()
	asm.disabled = reason != ""
	asm.pressed.connect(Game.assemble_power_unit)
	row.add_child(asm)
	box.add_child(row)
	if reason != "":
		box.add_child(_label(reason, 14))
	for c in Game.warehouse():
		if c.kind == "device" and not bool(c.get("tested", false)):
			var urow := HBoxContainer.new()
			urow.add_child(_label(_crate_text(c), 14))
			var tb := Button.new()
			tb.text = "Chạy thử tại cảng"
			tb.pressed.connect(Game.test_power_unit.bind(int(c.uid)))
			urow.add_child(tb)
			box.add_child(urow)


func _build_finance(box: VBoxContainer) -> void:
	box.add_child(HSeparator.new())
	box.add_child(_label("Tài chính", 17))
	var unsec := Game.unsecured_outstanding()
	box.add_child(_label("Nợ không thế chấp: %d / %d xu · khoản vay đang mở: %d · xu: %d" % [unsec, MarData.UNSECURED_LIMIT, Game.loans().size(), Game.coins()], 14))
	for l in Game.loans():
		var d: Dictionary = l
		var what := "không thế chấp" if d.kind == "unsecured" else "cầm cố " + _asset_text(d)
		var state := "VỠ NỢ" if bool(d.get("defaulted", false)) else "đến hạn chuyến %d" % int(d.due)
		var row := HBoxContainer.new()
		row.add_child(_label("#%d %s · còn nợ %d xu · %s" % [int(d.uid), what, int(d.owed), state], 14))
		var part := Button.new()
		part.text = "Trả 100 xu"
		part.disabled = Game.coins() <= 0
		part.pressed.connect(Game.repay_loan.bind(int(d.uid), 100))
		row.add_child(part)
		var all := Button.new()
		all.text = "Trả hết (%d xu)" % int(d.owed)
		all.disabled = Game.coins() < int(d.owed)
		all.pressed.connect(Game.repay_loan.bind(int(d.uid), int(d.owed)))
		row.add_child(all)
		box.add_child(row)
	var block := Game.borrow_block_reason()
	if block != "":
		box.add_child(_label(block, 14))
	var step := MarData.UNSECURED_LOAN_STEP
	var step_cost := step + MarRules.loan_interest(step, MarData.UNSECURED_RATE)
	var borrow := Button.new()
	borrow.text = "Vay %d xu không thế chấp (trả %d xu sau %d chuyến)" % [step, step_cost, MarData.UNSECURED_TERM]
	borrow.disabled = block != "" or unsec + step_cost > MarData.UNSECURED_LIMIT
	borrow.pressed.connect(Game.borrow_unsecured.bind(step))
	box.add_child(borrow)
	for key in ["workshop", "electronics", "assembly"]:
		if Game.building_built(key) and not Game.building_pledged(key):
			var pb := Button.new()
			pb.text = "Cầm cố %s (vay %d xu, hạn %d chuyến)" % [MarData.BUILDING_NAMES[key], MarRules.pledge_loan_amount(Game.building_value(key)), MarData.PLEDGE_TERM]
			pb.disabled = block != ""
			pb.pressed.connect(Game.pledge_building.bind(key))
			box.add_child(pb)
	for c in Game.warehouse():
		if c.kind == "device" and not Game.unit_pledged(int(c.uid)):
			var ub := Button.new()
			ub.text = "Cầm cố %s (vay %d xu, hạn %d chuyến)" % [_crate_text(c), MarRules.pledge_loan_amount(MarData.UNIT_VALUE), MarData.PLEDGE_TERM]
			ub.disabled = block != ""
			ub.pressed.connect(Game.pledge_unit.bind(int(c.uid)))
			box.add_child(ub)
	box.add_child(HSeparator.new())


func _asset_text(d: Dictionary) -> String:
	if String(d.asset) == "unit":
		return "bộ nguồn #%d" % int(d.unit_uid)
	return String(MarData.BUILDING_NAMES[d.asset])


func _build_topup(box: VBoxContainer) -> void:
	box.add_child(HSeparator.new())
	box.add_child(_label("Nạp xu (giả lập, không trừ tiền thật)", 17))
	box.add_child(_label("Kim cương: %d · chỉ có từ nạp, thưởng mốc và sự kiện" % Game.gems(), 15))
	for p in MarData.TOPUP_PACKAGES + MarData.GEM_PACKS:
		var b := Button.new()
		var amount := "+%d xu" % int(p.coins) if p.has("coins") else "+%d kim cương" % int(p.gems)
		b.text = "%s · %s" % [p.name, amount]
		b.pressed.connect(Game.buy_package.bind(String(p.id)))
		box.add_child(b)
	box.add_child(_label("Khi có cổng thanh toán thật, nút này sẽ gọi thanh toán thật. Hiện chỉ cộng xu thử nghiệm.", 13))


func _build_checkin(box: VBoxContainer) -> void:
	box.add_child(HSeparator.new())
	box.add_child(_label("Điểm danh hằng ngày", 17))
	var day := Game.checkin_next_day()
	if Game.checkin_claimed_today():
		box.add_child(_label("Hôm nay đã điểm danh (ngày %d/7). Mai nhận ngày %d." % [day, day % 7 + 1], 14))
	else:
		box.add_child(_label("Ngày %d/7 · phần thưởng hôm nay: %d xu. Bỏ một ngày sẽ bắt đầu lại từ ngày 1." % [day, MarRules.checkin_reward(day)], 14))
	var b := Button.new()
	b.text = "Điểm danh (%d xu)" % MarRules.checkin_reward(day)
	b.disabled = Game.checkin_claimed_today()
	b.pressed.connect(Game.check_in)
	box.add_child(b)


func _build_queue(box: VBoxContainer) -> void:
	box.add_child(_label("Hàng đợi đang chạy", 17))
	var kinds := [["craft_jobs", "Khung cơ khí"], ["ctrl_jobs", "Bộ điều khiển"], ["asm_jobs", "Bộ nguồn"]]
	var any := false
	for k in kinds:
		var key: String = k[0]
		var jobs: Array = Game.s.get(key, [])
		for i in jobs.size():
			any = true
			var secs := Game.job_seconds_left(key, i)
			var row := HBoxContainer.new()
			row.add_child(_label("%s · còn %d giây" % [k[1], ceili(secs)], 14))
			var b := Button.new()
			b.text = "Tăng tốc (%d kim cương)" % MarRules.speedup_cost(secs)
			b.pressed.connect(Game.speed_up.bind(key, i))
			row.add_child(b)
			box.add_child(row)
	if not any:
		box.add_child(_label("Không có mẻ nào đang chạy.", 14))


# ---------- Tiện ích ----------

func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _int(v: float) -> String:
	return str(roundi(v))


func _show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_left = TOAST_SECONDS
