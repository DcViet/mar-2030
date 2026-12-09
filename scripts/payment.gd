extends RefCounted
## Cổng thanh toán nạp xu. Bản hiện tại là GIẢ LẬP: không thu tiền thật, luôn thành công.
## Khi làm thật: thay thân hàm `request` bằng cổng thanh toán của nền tảng. Máy chủ phải xác minh
## giao dịch trước khi cộng xu; cộng xu chỉ nhận mã giao dịch từ cổng, không tự tạo.


## Gửi yêu cầu thanh toán một gói. Trả về {ok, tx_id, message}.
static func request(package_id: String) -> Dictionary:
	var tx := "sim-%s-%d-%d" % [package_id, Time.get_ticks_usec(), randi()]
	return {"ok": true, "tx_id": tx, "message": ""}
