# Chia sẻ và duyệt thành viên Không gian trên mobile

Mở một Không gian rồi nhấn **⋮ → Chia sẻ**. Chủ sở hữu, quản trị viên Không gian và người được máy chủ cấp quyền chia sẻ có thể tạo liên kết, chọn **Hạn chế** hoặc **Công khai**, sao chép, xem trước, tạm khóa, mở lại hoặc thay liên kết. Tạm khóa và thay liên kết đều yêu cầu xác nhận. Liên kết sử dụng địa chỉ web bên ngoài đã cấu hình trên máy chủ, hoặc địa chỉ máy chủ của phiên hiện tại. Việc mời một địa chỉ email cụ thể vẫn nằm trong **Thành viên**.

Trong **⋮ → Hoạt động**, thành viên đọc lịch sử theo ngày, mở từng sự kiện để xem chi tiết và tải thêm từng trang 20 sự kiện. Máy chủ quyết định các trường thông tin mà người xem được đọc. Người có quyền duyệt có thể lọc lượt mở liên kết, chọn vai trò **Xem**, **Thêm** hoặc **Chỉnh sửa** rồi duyệt hoặc từ chối yêu cầu. Biểu tượng thông tin cạnh bộ chọn vai trò mở hướng dẫn quyền. Menu hiển thị số yêu cầu đang chờ và đánh dấu lượt mở liên kết mới. Ứng dụng lưu mã lượt mở đã đọc theo tài khoản và Không gian.

## Tích hợp

Màn hình mới nằm trong [space_sharing_page.dart](../../mobile/lib/gallery/spaces/space_sharing_page.dart), [space_activity_page.dart](../../mobile/lib/gallery/spaces/space_activity_page.dart) và [space_activity_tile.dart](../../mobile/lib/gallery/spaces/space_activity_tile.dart). Điểm vào nằm trong [trang Không gian](../../mobile/lib/pages/library/spaces/space_detail.page.dart) và [menu chi tiết](../../mobile/lib/presentation/widgets/spaces/space_detail_kebab.widget.dart). [Kho API](../../mobile/lib/repositories/shared_space_api.repository.dart) dùng SDK Dart sinh từ cùng hợp đồng OpenAPI với web. Khi cập nhật upstream, đối chiếu các thao tác liên kết, kiểu sự kiện và tham số lọc với trang Chia sẻ và Hoạt động của web.

Khi API quản lý liên kết trả 403 hoặc 404, ứng dụng ẩn các thao tác quản lý và vẫn cho thành viên mở lịch sử. Máy chủ chưa quảng bá bộ lọc hoạt động chỉ nhận truy vấn lịch sử chung. Với liên kết trên máy chủ cũ, ứng dụng chỉ gửi trường chế độ khi máy chủ hỗ trợ. Không gian trên máy chủ Gallery R12 dùng ngay các API hiện tại. Bản app cũ tiếp tục dùng API như trước. Máy chủ stock Immich dùng cơ chế phát hiện Không gian sẵn có. Dấu đã đọc dùng khóa cục bộ mới `spaceActivitySeenVisits` (90011) trong [StoreKey](../../mobile/lib/domain/models/store.model.dart). Bản cập nhật không cần migration máy chủ.

## Kiểm thử

Từ thư mục `mobile`, chạy `flutter test --no-pub test/gallery/space_admission_mobile_test.dart test/presentation/widgets/spaces/space_detail_kebab_test.dart test/gallery/space_storage_settings_test.dart`. Các ca dành riêng cho phần mới kiểm tra quyền theo vai trò, API cũ, vòng đời liên kết, lỗi đổi chế độ, duyệt và từ chối, dấu lượt mở đã đọc, lọc, phân trang, chi tiết sự kiện và bố cục tiếng Việt ở chiều rộng 320 dp với cỡ chữ 130%. Các ca Flutter này dùng dịch vụ giả lập trên máy phát triển. Việc sao chép vào bộ nhớ tạm hệ thống và mở trang xem trước trên thiết bị Android/iOS cần được xác nhận trên thiết bị.

Ngày 06/12/2026, cả 30 ca trong ba tệp đạt, gồm chín ca mới của [bộ kiểm thử Chia sẻ và Hoạt động](../../mobile/test/gallery/space_admission_mobile_test.dart).
