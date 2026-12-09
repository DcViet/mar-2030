# MAR 2030

Trò chơi quản lý cảng vũ trụ trên Trái Đất (Godot 4.7). Người chơi bắt đầu bằng việc chở hàng lên ISS, dùng cước xây xưởng, tự chế tạo khung, và sau này đưa thiết bị tới các thế giới khác.

Thiết kế đầy đủ: [docs/gameplay-mar-2030.md](docs/gameplay-mar-2030.md).

## Chạy

```powershell
godot --path E:\dcv-game\mar-2030
```

Kiểm thử luật và luồng kinh tế (không cần cửa sổ):

```powershell
godot --headless --path E:\dcv-game\mar-2030 --script res://tools/test_mar.gd
```

## Đã làm (lát cắt chơi được, mốc 1–3)

| Mốc | Trạng thái |
|---|---|
| 1 · Chuyến hàng đầu tiên | Có: hai kiện khởi đầu, chuyển lên bệ, phóng, giao lên ISS |
| 2 · Sống bằng vận tải | Có: bảng hợp đồng thường xuyên, hồi vận (khoang hướng dẫn chuyến đầu, sau đó ngẫu nhiên) |
| 3 · Kiện hàng của chính mình | Có: xây xưởng cơ khí, mua thép, chế tạo khung, giao khung lên ISS |
| 4 · Cảng công nghiệp Trái Đất | Có: Xưởng điện (linh kiện → bộ điều khiển), Nhà lắp ráp (khung + bộ điều khiển + pin → bộ nguồn), chạy thử tại cảng. Đơn thiết bị hai bộ, giao được qua nhiều chuyến |
| 5–13 | Chưa làm (mới ghi trong tài liệu) |

Vòng chơi: nhận hợp đồng ở **Đài chỉ huy** → kiện vào **kho** → kéo lên **bệ** (không vượt sức nâng) → **PHÓNG** → cảnh bay → kết quả chốt trên Đài chỉ huy. Sự cố thì kiện về kho, chỉ mất nhiên liệu. Cạn xu và không còn việc thì có quỹ phục hồi (tối đa 3 lần).

## Cơ chế và số liệu

- **Sức nâng** tính từ Δv của tên lửa hai tầng "Chim Sẻ" (Tsiolkovsky), so với Δv cần tới ISS. Hiện khoảng 2,47 t. Mọi con số hiện trên bệ đều tính từ công thức, không gõ tay.
- **Quỹ đạo** dùng `scripts/orbit_math.gd` (copy từ bản Bệ Phóng cũ): Hohmann 200 km → 400 km, khoảng 45 phút, nén 60× còn khoảng 45 giây thực.
- **Rủi ro sự cố** 5 %, cộng thêm 4 % khi tải vượt 90 % sức nâng.
- **Kim cương** (giả lập nạp): ba gói 60 / 320 / 1000 kim cương (đã chốt). Chỉ có từ nạp tiền, thưởng 20 kim cương mỗi mốc đạt (coi như lên cấp), và sự kiện (chưa có). Không có cách tự kiếm trong chơi.
- **Tăng tốc**: dùng kim cương hoàn thành ngay mẻ đang chạy ở tab Xưởng & kho: 1 kim cương mỗi 30 giây còn lại, làm tròn lên. Chỉ áp dụng cho hàng đợi chế tạo, không áp dụng cho chuyến bay hay hạn vay.
- **Điểm danh**: 7 ngày, lặp lại; ngày 1–7 nhận 50, 50, 80, 80, 100, 100, 200 xu (đã chốt). Bỏ một ngày thì về ngày 1. Chỉ nhận xu, không có kim cương.
- **Nạp xu** (giả lập): ba gói 500 / 1200 / 3000 xu ở tab Đài chỉ huy, không thu tiền thật. Cổng thanh toán nằm ở `scripts/payment.gd`; mỗi giao dịch chỉ cộng một lần (lưu mã giao dịch). Khi làm thật phải xác minh giao dịch phía máy chủ, không tin file lưu trên máy.
- **Tài chính** (số liệu đã chốt): vay không thế chấp 200 xu, lãi 10 % một lần, hạn 3 chuyến, hạn mức 400 xu. Cầm cố nhà máy hoặc bộ nguồn được vay 50 % giá trị, lãi 8 %, hạn 4 chuyến; nhà máy vẫn chạy được. Đến hạn: đủ tiền dư 150 xu thì tự trả; thiếu thì gia hạn một lần (+5 %); gia hạn vẫn không trả nổi thì vỡ nợ. Vay không thế chấp vỡ nợ bị phạt 10 % và khóa vay thêm đến khi trả xong. Cầm cố vỡ nợ thì tài sản bị tịch thu (mẻ đang làm trong nhà máy bị hủy). Trả nợ một phần hoặc hết ở tab Đài chỉ huy.
- **Số liệu tên lửa** (khối lượng, lực đẩy, Isp) là thông số cân bằng, không phải số liệu tên lửa có thật.

## Cấu trúc

```text
project.godot              cấu hình, autoload Game
scenes/main.tscn           scene chính
scripts/data.gd            MarData: hằng số, tên lửa, mốc chiến dịch
scripts/rules.gd           MarRules: Δv, sức nâng, sự cố, hồi vận, hợp đồng (thuần, kiểm thử được)
scripts/game.gd            Game (autoload): trạng thái, thao tác, lưu file
scripts/main.gd            giao diện: ba tab, dựng bằng code
scripts/flight_view.gd     cảnh bay: phóng + Hohmann nén thời gian
scripts/orbit_math.gd      cơ học quỹ đạo (copy từ bản cũ)
tools/test_mar.gd          kiểm thử headless
```

File lưu: `%APPDATA%\Godot\app_userdata\MAR 2030\mar2030_save.json` (Windows).

## Việc chưa làm

- Mốc 5 trở đi (Mặt Trăng, Sao Hỏa, các hành tinh): chỉ có trong tài liệu.
- Số liệu mốc 4 (giá xưởng 400/500 xu, linh kiện 60 xu, pin 200 xu, cước bộ nguồn 1000 xu, đơn 2 bộ, chạy thử không có rủi ro) đã được người dùng chốt. Chạy thử hiện luôn đạt.
- Hình ảnh: hiện vẽ bằng hình khối; chưa có asset.
- Âm thanh, cân bằng kinh tế sau mốc 3 chưa kiểm chứng với người chơi thật.
- Cảnh bay là minh họa: độ cao và tốc độ trong phần phóng là đường nội suy, không phải mô phỏng khí động học.
