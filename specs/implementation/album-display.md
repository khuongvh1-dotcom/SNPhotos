# Hiển thị album trong Thư viện

Chọn **Thư viện → Album → Sắp xếp và nhóm**. Cùng một danh sách chứa sáu cách sắp xếp và ba cách nhóm. Dấu kiểm đánh dấu lựa chọn ở từng mục. Chọn lại dòng đang áp dụng để đảo chiều. Nhóm theo năm vẫn bị khóa khi sắp theo ngày tạo hoặc ngày chỉnh sửa. Lựa chọn được lưu theo trình duyệt bằng thiết lập Gallery `album-view-settings`.

Trang Gallery `web/src/routes/(user)/albums/AlbumsControls.svelte` dùng thành phần mới `AlbumSortGroupSelect.svelte` và các quy tắc sẵn có ở `web/src/lib/utils/album-utils.ts`. Thành phần dùng Select của bits-ui. Mở bằng Enter hoặc phím mũi tên, di chuyển giữa các mục bằng phím mũi tên, chọn bằng Enter và đóng bằng Escape. Trên màn hình hẹp, nút dùng biểu tượng có nhãn trợ năng và danh sách tự đặt lại vị trí theo mép màn hình.

Từ thư mục `web`, chạy `pnpm exec vitest run AlbumsControls.spec.ts` và `pnpm exec playwright test album.spec.ts -g 'narrow screen and retain'` sau khi build web. Ba kiểm thử thành phần Chromium đạt. Kiểm thử trang ở 320 × 640 xác nhận danh sách nằm trong màn hình và giữ cả hai lựa chọn sau khi tải lại. Thay đổi không cần migration.

## Album trong ứng dụng Android và iOS

Trong **Thư viện → Album**, chạm **Sắp xếp và nhóm** để chọn một trong sáu thứ tự album và nhóm theo năm, chủ sở hữu hoặc bỏ nhóm. Chạm lại mục đang chọn để đảo chiều riêng cho mục đó. Cả dạng danh sách và dạng lưới áp dụng các lựa chọn sau khi tìm kiếm và lọc. Chạm vào tiêu đề để thu gọn từng nhóm hoặc dùng **Mở rộng tất cả** và **Thu gọn tất cả** trong bảng lựa chọn.

Nhóm năm dùng năm của ảnh mới nhất, hoặc của ảnh cũ nhất khi sắp theo ảnh cũ nhất. Album trống hay thiếu ngày nằm cuối danh sách năm. Sắp theo ngày tạo hoặc sửa album tạm ẩn nhóm năm, rồi khôi phục lựa chọn khi quay về kiểu sắp phù hợp. Khi nhóm theo chủ sở hữu, **Album của tôi** đứng đầu theo chiều tăng và cuối theo chiều giảm. Các nhóm cùng tên vẫn tách theo tài khoản.

Trang kế thừa `mobile/lib/presentation/pages/album.page.dart` bật bảng `mobile/lib/gallery/album_display_sheet.dart` cho màn hình duyệt thư viện. Quy tắc nhóm nằm ở `mobile/lib/gallery/album_grouping.dart`. Bảng chọn album để thêm ảnh vẫn dùng luồng chọn hiện có. `RemoteAlbumRepository` tính ngày đầu và cuối trong lượt đọc SQLite cùng bộ đếm ảnh, bỏ qua ảnh trong thùng rác. `RemoteAlbum` cũng nhận hai ngày tùy chọn từ phản hồi API khi album vừa tạo hoặc cập nhật.

Các khóa `albumGroupBy`, `albumGroupDescending` và `albumCollapsedGroups` lưu trên thiết bị. Mặc định nhóm theo năm giảm dần. Ứng dụng tiếp tục đọc thứ tự album và chế độ xem đã lưu từ bản cũ. Việc thêm khóa cấu hình và trường model không đổi lược đồ SQLite hoặc API máy chủ. Khi cập nhật upstream, kiểm tra lại điểm tích hợp ở bộ chọn album và truy vấn album có quyền xem của người dùng.

Từ `mobile/`, sinh lại mã với `dart run build_runner build`, rồi chạy `flutter test --no-pub test/gallery/album_grouping_test.dart test/presentation/widgets/collection/collection_picker_test.dart test/medium/repositories/remote_album_repository_test.dart`.

Ngày 06/12/2026, 46 ca Flutter của ba bộ kiểm thử trên đều đạt trên Windows, gồm sáu ca mới kiểm tra quy tắc nhóm, lưu cấu hình, truy vấn SQLite và thao tác trong giao diện thư viện. Phân tích tĩnh 12 tệp Dart liên quan không báo lỗi hoặc cảnh báo. Lần kiểm tra này dùng Flutter widget test và SQLite trong bộ nhớ.
