class_name MarData
extends RefCounted
## Dữ liệu tĩnh của MAR 2030. Không có trạng thái ở đây.
## Đơn vị: tấn (t) cho khối lượng tên lửa, kg cho kiện hàng, m/s cho Δv, giây cho thời gian thực, xu cho tiền.
## Số liệu tên lửa "Chim Sẻ" là thông số cân bằng cho gameplay (không phải số liệu của tên lửa có thật).
## Số liệu quỹ đạo lấy từ OrbitMath (hằng số μ Trái Đất, bán kính 200 km và 400 km).

const G0 := 9.80665                  # m/s², gia tốc trọng trường chuẩn (dùng trong công thức Tsiolkovsky)
const SAVE_PATH := "user://mar2030_save.json"
const SAVE_VERSION := 1

const START_COINS := 300
const LAUNCH_COST := 150             # xu nhiên liệu cho mỗi lần phóng, trả cả khi phóng hỏng
const STEEL_PRICE := 40              # xu mỗi đơn vị thép
const STEEL_PER_FRAME := 2
const FRAME_MASS_KG := 420
const FRAME_CRAFT_SECONDS := 10.0    # thời gian thực một mẻ chế tạo
const WORKSHOP_BUILD_COST := 300
const FRAME_FARE := 800              # cước khung đặt làm, trả khi giao thành công
const RECOVERY_FUND := 150           # quỹ phục hồi khi cạn xu và không còn việc
const RECOVERY_MAX := 3

## Mốc 4 (số liệu đã được người dùng chốt): Xưởng điện, Nhà lắp ráp và bộ nguồn.
const ELECTRONICS_BUILD_COST := 400   # xu xây Xưởng điện
const ASSEMBLY_BUILD_COST := 500      # xu xây Nhà lắp ráp
const PART_PRICE := 60                # xu mỗi linh kiện điện tử mua từ Trái Đất
const PARTS_PER_CONTROLLER := 2       # linh kiện cho một bộ điều khiển
const CONTROLLER_CRAFT_SECONDS := 12.0
const BATTERY_PRICE := 200            # xu mua một pin tiêu chuẩn từ Trái Đất
const ASSEMBLY_SECONDS := 15.0        # thời gian thực để ghép một bộ nguồn
const POWER_UNIT_MASS_KG := 380
const POWER_UNITS_ORDER := 2          # số bộ nguồn trong một đơn thiết bị (giao được qua nhiều chuyến)
const DEVICE_FARE := 1000             # cước mỗi bộ nguồn đã chạy thử, trả khi giao thành công

## Δv lý tưởng từ mặt đất lên quỹ đạo chờ 200 km ≈ 7,79 km/s; cộng tổn thất trọng lực và lực cản ≈ 1,5 km/s.
const LEO_LOSS_DV := 9300.0          # m/s
const SALVAGE_CHANCE := 0.3          # xác suất rơi hồi vận từ chuyến thứ hai trở đi
const FAIL_BASE := 0.05              # xác suất sự cố khi phóng
const FAIL_NEAR_LIMIT := 0.04        # cộng thêm khi tải vượt 90 % sức nâng tối đa
const TIME_WARP := 60.0              # nén thời gian bay quỹ đạo, khớp với cơ chế đã chốt trong bản cũ
const ASCENT_SECONDS := 20.0         # thời gian thực cho phần lên khí quyển
const MET_SCALE := 26.0              # T+ hiển thị = thời gian thực × hệ số này (20 s thực ≈ 8,7 phút phóng)

## Hai tầng: tầng 1 đốt rồi tách; tầng 2 đưa tải vào quỹ đạo chờ.
const ROCKET := {
	"id": "chim_se",
	"name": "Chim Sẻ",
	"stage1": {"dry": 5.0, "prop": 60.0, "isp": 300.0},
	"stage2": {"dry": 1.5, "prop": 12.0, "isp": 340.0},
}

const SALVAGE_NAMES := {
	"pin_thu_hoi": "Cụm pin thu hồi",
	"dau_noi_kin": "Đầu nối kín khí",
}
## Món hồi vận đầu tiên luôn là khoang hướng dẫn: đảm bảo mọi người chơi đều thấy cơ chế.
const SALVAGE_GUIDED := "pin_thu_hoi"
## Cụm pin thu hồi: dùng thay pin mua khi ghép bộ nguồn (mốc 4), không tốn xu.
const SALVAGE_BATTERY := "pin_thu_hoi"

## Các mốc chiến dịch (mục "Các level" trong tài liệu gameplay).
const MILESTONES := [
	{"id": 1, "title": "Chuyến hàng đầu tiên", "goal": "Giao được một kiện lên ISS."},
	{"id": 2, "title": "Sống bằng vận tải", "goal": "Hoàn thành 2 hợp đồng và nhập kho một món hồi vận."},
	{"id": 3, "title": "Kiện hàng của chính mình", "goal": "Xây Xưởng cơ khí, chế tạo một khung và giao lên ISS."},
	{"id": 4, "title": "Cảng công nghiệp Trái Đất", "goal": "Làm bộ điều khiển ở Xưởng điện, ghép bộ nguồn ở Nhà lắp ráp và chạy thử thành công tại cảng."},
]
const NEXT_LOCKED := "Mốc 5 (Công trình đầu tiên ngoài Trái Đất) sẽ có trong bản sau."

## Gói kim cương (tiền chỉ nạp). Chỉ có từ nạp tiền, thưởng mốc và sự kiện; không tự kiếm trong chơi.
const GEM_PACKS := [
	{"id": "kc_nho", "name": "Kim cương nhỏ", "gems": 60},
	{"id": "kc_vua", "name": "Kim cương vừa", "gems": 320},
	{"id": "kc_lon", "name": "Kim cương lớn", "gems": 1000},
]
## Thưởng kim cương mỗi lần đạt một mốc (coi như lên cấp).
const MILESTONE_GEMS := 20
## Tăng tốc: 1 kim cương cho mỗi số giây còn lại (làm tròn lên).
const SPEEDUP_SECONDS_PER_GEM := 30.0
## Điểm danh 7 ngày, lặp lại. Chỉ nhận xu; không có kim cương.
const CHECKIN_REWARDS := [50, 50, 80, 80, 100, 100, 200]

## Gói nạp xu. Bản hiện tại là GIẢ LẬP: không thu tiền thật. Số xu đã được người dùng chốt.
const TOPUP_PACKAGES := [
	{"id": "goi_nho", "name": "Gói nhỏ", "coins": 500},
	{"id": "goi_vua", "name": "Gói vừa", "coins": 1200},
	{"id": "goi_lon", "name": "Gói lớn", "coins": 3000},
]

## Tài chính: ghi nợ và cầm cố (số liệu đã được người dùng chốt).
## Lãi tính một lần khi vay; hạn tính theo số chuyến bay đã chốt; đến hạn đủ tiền dư thì tự trả,
## thiếu thì gia hạn một lần; gia hạn vẫn không trả nổi thì vỡ nợ.
const UNSECURED_LIMIT := 400          # xu, tổng nợ không thế chấp tối đa (tính cả lãi)
const UNSECURED_LOAN_STEP := 200      # xu mỗi lần vay không thế chấp
const UNSECURED_RATE := 0.10          # lãi một lần khi vay
const UNSECURED_TERM := 3             # số chuyến tới hạn
const PLEDGE_RATIO := 0.5             # vay tối đa 50 % giá trị tài sản cầm cố
const PLEDGE_RATE := 0.08             # lãi một lần của khoản cầm cố
const PLEDGE_TERM := 4                # số chuyến tới hạn của khoản cầm cố
const UNIT_VALUE := 400               # xu, giá trị ước tính một bộ nguồn để cầm cố
const ROLLOVER_RATE := 0.05           # lãi cộng thêm khi gia hạn (một lần)
const DEFAULT_PENALTY := 0.10         # phạt một lần khi vỡ nợ không thế chấp
const BUILDING_NAMES := {
	"workshop": "Xưởng cơ khí",
	"electronics": "Xưởng điện",
	"assembly": "Nhà lắp ráp",
}
