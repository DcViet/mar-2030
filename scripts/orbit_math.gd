class_name OrbitMath
extends RefCounted
## Cơ học quỹ đạo dùng cho các con số hiện trong trò chơi (docs/specs/ngay-phong.md mục 12, NP-R30…R35).
## Mô hình hai vật, quỹ đạo tròn đồng phẳng, đốt tức thời. Đơn vị: km, giây, km/s; góc tính bằng radian.
## Công thức: vận tốc tròn v = √(μ/r); vis-viva v² = μ(2/r − 1/a); chu kỳ T = 2π√(a³/μ);
## chuyển Hohmann giữa r1 và r2: a = (r1 + r2)/2, Δv1 = |v_cận hoặc viễn điểm − v tròn r1|, Δv2 tương tự ở r2, thời gian = T/2.

const MU_EARTH := 398600.4418        # km³/s²
const MU_SUN := 1.32712440018e11     # km³/s²
const R_EARTH := 6378.137            # km, bán kính xích đạo
const AU_KM := 149597870.7           # km
const PARK_ALT := 200.0              # km: quỹ đạo chờ sau khi phóng
const ISS_ALT := 400.0               # km: quỹ đạo của trạm ISS (làm tròn)
const MOON_R := 384400.0             # km: bán kính quỹ đạo Mặt Trăng
## Bán kính quỹ đạo quanh Mặt Trời (đơn vị thiên văn).
const AU := {"mercury": 0.387, "venus": 0.723, "mars": 1.524, "jupiter": 5.203}


static func v_circ(r: float, mu: float = MU_EARTH) -> float:
	return sqrt(mu / r)


static func period(a: float, mu: float = MU_EARTH) -> float:
	return TAU * sqrt(a * a * a / mu)


## Vận tốc tại bán kính r trên quỹ đạo có bán trục lớn a (vis-viva).
static func v_at(r: float, a: float, mu: float = MU_EARTH) -> float:
	return sqrt(mu * (2.0 / r - 1.0 / a))


## Chuyển Hohmann giữa hai quỹ đạo tròn bán kính r1, r2 quanh vật có hằng số hấp dẫn mu.
##   dv1, dv2: hai lần đốt (km/s). time: thời gian bay (giây).
##   phase: góc mà mục tiêu trên quỹ đạo r2 phải đi trước (dương) tàu lúc đốt lần một để hai bên gặp nhau (rad).
static func hohmann(r1: float, r2: float, mu: float = MU_EARTH) -> Dictionary:
	var a := (r1 + r2) * 0.5
	var time := period(a, mu) * 0.5
	return {
		"a": a,
		"dv1": absf(v_at(r1, a, mu) - v_circ(r1, mu)),
		"dv2": absf(v_circ(r2, mu) - v_at(r2, a, mu)),
		"time": time,
		"phase": PI - TAU * time / period(r2, mu),
	}


## Lần đốt ở quỹ đạo chờ (bán kính rp quanh Trái Đất) để rời Trái Đất với vận tốc dư v_inf (km/s).
static func escape_burn(v_inf: float, rp: float) -> float:
	return sqrt(v_inf * v_inf + 2.0 * MU_EARTH / rp) - v_circ(rp)


## Từ quỹ đạo chờ 200 km lên quỹ đạo trạm ISS 400 km.
static func to_iss() -> Dictionary:
	return hohmann(R_EARTH + PARK_ALT, R_EARTH + ISS_ALT)


## Từ quỹ đạo chờ tới quỹ đạo Mặt Trăng (bỏ qua sức hút của Mặt Trăng).
static func to_moon() -> Dictionary:
	return hohmann(R_EARTH + PARK_ALT, MOON_R)


## Tới một hành tinh: chuyển Hohmann quanh Mặt Trời, rồi quy lần đốt đầu về quỹ đạo chờ quanh Trái Đất.
##   v_inf: vận tốc dư khi rời Trái Đất (km/s). burn: lần đốt ở quỹ đạo chờ (km/s). time: giây. phase: góc hành tinh phải đi trước Trái Đất (rad).
static func to_planet(id: String) -> Dictionary:
	var h := hohmann(AU_KM, float(AU[id]) * AU_KM, MU_SUN)
	h["v_inf"] = float(h.dv1)
	h["burn"] = escape_burn(float(h.dv1), R_EARTH + PARK_ALT)
	return h


static func _num(v: float, digits: int = 2) -> String:
	return ("%.*f" % [digits, v]).replace(".", ",")


## Hai ba dòng tính toán của tuyến tới `dest`, để hiện trong thẻ Bệ phóng.
static func summary(dest: String) -> Array:
	var park := R_EARTH + PARK_ALT
	var lines: Array = ["Quỹ đạo chờ %d km: %s km/s, một vòng %s phút" % [int(PARK_ALT), _num(v_circ(park)), _num(period(park) / 60.0, 1)]]
	match dest:
		"leo":
			var h := to_iss()
			lines.append("Hohmann lên %d km: đốt %d m/s rồi %d m/s, bay %s phút" % [int(ISS_ALT), roundi(float(h.dv1) * 1000.0), roundi(float(h.dv2) * 1000.0), _num(float(h.time) / 60.0, 1)])
			lines.append("Lúc đốt, trạm phải đi trước tàu %s°" % _num(rad_to_deg(float(h.phase)), 1))
		"moon":
			var h := to_moon()
			lines.append("Đốt rời quỹ đạo chờ %s km/s, bay %s ngày theo Hohmann" % [_num(float(h.dv1)), _num(float(h.time) / 86400.0, 1)])
			lines.append("Lúc đốt, Mặt Trăng phải đi trước tàu %d°" % roundi(rad_to_deg(float(h.phase))))
		_:
			if AU.has(dest):
				var h := to_planet(dest)
				lines.append("Đốt rời quỹ đạo chờ %s km/s (vận tốc dư %s km/s), bay %d ngày" % [_num(float(h.burn)), _num(float(h.v_inf)), roundi(float(h.time) / 86400.0)])
				var deg := rad_to_deg(float(h.phase))
				lines.append("Cửa sổ phóng: hành tinh %s Trái Đất %d°" % ["đi trước" if deg >= 0.0 else "ở sau", roundi(absf(deg))])
	return lines
