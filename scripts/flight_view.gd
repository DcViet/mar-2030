class_name FlightView
extends Control
## Cảnh bay: phần phóng lên khí quyển rồi đoạn Hohmann 200 km → 400 km (ISS) nén thời gian.
## Độ cao và tốc độ trong phần phóng là đường nội suy minh họa, không phải mô phỏng vật lý đầy đủ.
## Thời gian đoạn Hohmann lấy từ OrbitMath.to_iss() chia cho MarData.TIME_WARP (60×).

signal finished(plan: Dictionary)

## Mốc theo thời gian phóng (T+ tính bằng giây phút phóng, không phải giây thực).
const MET_EVENTS := [
	{"met": 0.0, "text": "Rời bệ: lực đẩy vượt trọng lượng"},
	{"met": 60.0, "text": "Max-Q: áp suất động cực đại"},
	{"met": 150.0, "text": "Tắt động cơ tầng 1, tách tầng"},
	{"met": 520.0, "text": "Vào quỹ đạo chờ 200 km"},
]
## Khi có sự cố, tên lửa mất kiểm soát ở tầng 2 (T+ khoảng 5 phút).
const FAIL_MET := 312.0
const FAIL_HOLD := 2.5
const PARK_KM := 200.0
const ISS_KM := 400.0
const EARTH_R_KM := 6378.137

var _plan: Dictionary = {}
var _t := 0.0
var _phase := "idle"          # idle / ascent / transfer / fail
var _transfer_real := 1.0
var _ascent_real := MarData.ASCENT_SECONDS
var _skip: Button

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_skip = Button.new()
	_skip.text = "Bỏ qua"
	_skip.position = Vector2(20, 20)
	_skip.pressed.connect(_end)
	add_child(_skip)
	visible = false
	set_process(false)


## Bắt đầu cảnh bay theo phiếu phóng. Khi xong, phát finished(plan).
func play(plan: Dictionary) -> void:
	_plan = plan
	_t = 0.0
	_transfer_real = float(OrbitMath.to_iss().time) / MarData.TIME_WARP
	_phase = "ascent"
	visible = true
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	match _phase:
		"ascent":
			if _ascent_duration() <= _t:
				_t = 0.0
				if bool(_plan.get("success", false)):
					_phase = "transfer"
				else:
					_phase = "fail"
		"transfer":
			if _transfer_real <= _t:
				_end()
				return
		"fail":
			if FAIL_HOLD <= _t:
				_end()
				return
	queue_redraw()


func _ascent_duration() -> float:
	if bool(_plan.get("success", false)):
		return _ascent_real
	return _ascent_real * FAIL_MET / (MarData.MET_SCALE * _ascent_real)


func _end() -> void:
	set_process(false)
	visible = false
	finished.emit(_plan)


func _met() -> float:
	var p := clampf(_t / _ascent_duration(), 0.0, 1.0) if _phase == "ascent" else 1.0
	if _phase == "fail":
		return FAIL_MET
	return p * _ascent_real * MarData.MET_SCALE


func _draw() -> void:
	var sz := size
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.04, 0.09))
	if _phase == "transfer":
		_draw_transfer(sz, font)
		return
	_draw_ascent(sz, font)


func _draw_ascent(sz: Vector2, font: Font) -> void:
	var met := _met()
	var p := clampf(met / (MarData.MET_SCALE * _ascent_real), 0.0, 1.0)
	var alt := PARK_KM * pow(p, 1.6)
	var speed := 7.8 * pow(p, 1.4)
	var ground_y := sz.y * 0.88
	var x := sz.x * 0.5
	# Trời: dải màu chuyển từ xanh nhạt xuống tối; sao hiện dần theo độ cao.
	var bands := 24
	for i in bands:
		var f := float(i) / float(bands)
		var c := Color(0.35, 0.6, 0.85).lerp(Color(0.02, 0.03, 0.08), clampf(f * 1.6 * (1.0 - clampf(alt / 120.0, 0.0, 1.0) * 0.5), 0.0, 1.0))
		draw_rect(Rect2(0, sz.y * f * 0.9, sz.x, sz.y * 0.9 / bands + 1), c)
	var star_a := clampf(alt / 120.0, 0.0, 1.0)
	for i in 60:
		var sx := fposmod(float(i) * 97.3, sz.x)
		var sy := fposmod(float(i) * 53.7, sz.y * 0.5)
		draw_circle(Vector2(sx, sy), 1.5, Color(1, 1, 1, star_a))
	draw_rect(Rect2(0, ground_y, sz.x, sz.y - ground_y), Color(0.32, 0.2, 0.14))
	# Bệ phóng và tháp.
	draw_rect(Rect2(x - 60, ground_y - 14, 120, 14), Color(0.42, 0.42, 0.45))
	draw_line(Vector2(x + 50, ground_y - 14), Vector2(x + 50, ground_y - 170), Color(0.6, 0.6, 0.65), 4.0)
	var rise := sz.y * 0.6 * pow(clampf(alt / PARK_KM, 0.0, 1.0), 0.6)
	var base_y := ground_y - 14 - rise
	var stage2_only := met >= 150.0
	var body_w := 34.0 if not stage2_only else 26.0
	var body_h := 150.0 if not stage2_only else 110.0
	var rocket_rect := Rect2(x - body_w * 0.5, base_y - body_h, body_w, body_h)
	if _phase == "ascent":
		var ramp := smoothstep(0.0, 0.1, p)
		var flame_len := 60.0 * ramp if _phase == "ascent" else 0.0
		if flame_len > 0.0 and _phase == "ascent":
			var fl := flame_len * (1.0 + 0.1 * sin(_t * 30.0))
			draw_colored_polygon(PackedVector2Array([Vector2(x - 10, base_y), Vector2(x + 10, base_y), Vector2(x, base_y + fl)]), Color(1.0, 0.6, 0.2))
	draw_rect(rocket_rect, Color(0.93, 0.93, 0.95))
	draw_colored_polygon(PackedVector2Array([
		Vector2(rocket_rect.position.x, rocket_rect.position.y),
		Vector2(rocket_rect.end.x, rocket_rect.position.y),
		Vector2(x, rocket_rect.position.y - body_w * 1.2),
	]), Color(0.85, 0.2, 0.2))
	if not stage2_only:
		draw_rect(Rect2(x - body_w * 0.5, base_y - 40, body_w, 40), Color(0.75, 0.78, 0.85))
	if _phase == "fail":
		var r := 30.0 + _t * 80.0
		draw_circle(Vector2(x, base_y - body_h * 0.5), r, Color(1.0, 0.45, 0.1, 0.8))
	# Bảng số liệu.
	draw_string(font, Vector2(20, 60), "%s · %s" % [MarData.ROCKET.name, _plan.get("contract", "")], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.9, 0.9, 0.95))
	draw_string(font, Vector2(20, 90), "T+ %s" % _mmss(met), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1))
	draw_string(font, Vector2(20, 116), "Độ cao: %d km" % roundi(alt), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.85, 0.9, 1))
	draw_string(font, Vector2(20, 140), "Tốc độ: %s km/s" % _num(speed), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.85, 0.9, 1))
	draw_string(font, Vector2(20, 164), "Tải: %s t · tối đa %s t" % [_num(float(_plan.get("payload_t", 0.0))), _num(float(_plan.get("max_t", 0.0)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.75, 0.8, 0.9))
	var y := 200.0
	for ev in MET_EVENTS:
		if float(ev.met) <= met + 0.01:
			draw_string(font, Vector2(20, y), "T+ %s  %s" % [_mmss(float(ev.met)), ev.text], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.85, 0.5))
			y += 22.0
	if _phase == "fail":
		draw_string(font, Vector2(20, y + 10), "SỰ CỐ Ở TẦNG 2. Kiện sẽ được đưa về kho.", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.5, 0.4))
	else:
		draw_string(font, Vector2(20, sz.y - 20), "Phóng nhanh: T+ 1 giây thực = %d giây phóng. Đoạn sau nén 60×." % roundi(MarData.MET_SCALE), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.6, 0.65, 0.75))


func _draw_transfer(sz: Vector2, font: Font) -> void:
	var h := OrbitMath.to_iss()
	var q := clampf(_t / _transfer_real, 0.0, 1.0)
	var center := Vector2(sz.x * 0.5, sz.y * 0.5 + 120.0)
	var k := 120.0 / EARTH_R_KM
	draw_circle(center, EARTH_R_KM * k, Color(0.18, 0.4, 0.7))
	draw_arc(center, (EARTH_R_KM + PARK_KM) * k, 0.0, TAU, 128, Color(0.5, 0.7, 0.9, 0.5), 1.5)
	draw_arc(center, (EARTH_R_KM + ISS_KM) * k, 0.0, TAU, 128, Color(0.9, 0.8, 0.4, 0.5), 1.5)
	# Đường chuyển Hohmann: nửa elip từ cận điểm 200 km (góc 0) tới viễn điểm 400 km (góc π).
	var r1 := EARTH_R_KM + PARK_KM
	var r2 := EARTH_R_KM + ISS_KM
	var e := (r2 - r1) / (r2 + r1)
	var a := (r1 + r2) * 0.5
	var pts := PackedVector2Array()
	for i in 65:
		var th := PI * float(i) / 64.0
		var r := a * (1.0 - e * e) / (1.0 + e * cos(th))
		pts.append(center + Vector2(cos(th), -sin(th)) * r * k)
	draw_polyline(pts, Color(0.95, 0.85, 0.5, 0.6), 1.5)
	var th_ship := PI * q
	var r_ship := a * (1.0 - e * e) / (1.0 + e * cos(th_ship))
	draw_circle(center + Vector2(cos(th_ship), -sin(th_ship)) * r_ship * k, 5.0, Color(1, 1, 1))
	draw_circle(center + Vector2(-1, 0) * r2 * k, 4.0, Color(0.95, 0.8, 0.3))
	draw_string(font, Vector2(20, 60), "Hohmann 200 → 400 km (ISS)", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1))
	draw_string(font, Vector2(20, 90), "Đốt 1: %d m/s · Đốt 2: %d m/s" % [roundi(float(h.dv1) * 1000.0), roundi(float(h.dv2) * 1000.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.9, 1))
	draw_string(font, Vector2(20, 114), "Thời gian bay thật: %s · nén 60×, còn %d giây" % [_mmss(float(h.time)), ceili(_transfer_real - _t)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.9, 1))
	draw_string(font, Vector2(20, sz.y - 20), "Tàu đang tới ISS. Kiện sẽ được thả vào cổng tiếp nhận khi đến nơi.", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.6, 0.65, 0.75))


func _mmss(sec: float) -> String:
	var t := roundi(sec)
	return "%d:%02d" % [t / 60, t % 60]


func _num(v: float, digits: int = 2) -> String:
	return ("%.*f" % [digits, v]).replace(".", ",")
