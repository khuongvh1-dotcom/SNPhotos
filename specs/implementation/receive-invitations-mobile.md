# Nhận lời mời trên Android và iOS

Trong **Không gian → Mở lời mời**, dán liên kết nhận được qua email hoặc từ người mời. Màn hình cũng nhận mã tổ chức gồm 43 ký tự của các phiên bản trước. Android App Links và iOS Universal Links mở cùng màn hình khi hệ điều hành đã xác minh miền staging. Khi cần đăng nhập, app giữ lời mời mới nhất trong bộ nhớ và mở lại sau khi phiên đăng nhập sẵn sàng.

| Đường dẫn web | Hành vi trong app |
| --- | --- |
| `/companies/join/{code}` | Hiển thị tổ chức, tài khoản đang đăng nhập và hạn nhận. Người nhận chọn **Xác nhận tham gia**. App cập nhật danh sách tổ chức và Không gian. Đường dẫn `/companies/join` cho phép điền mã. |
| `/spaces/invitation/{spaceId}/{code}` | Máy chủ kiểm tra email rồi cấp vai trò trong lời mời. App mở Không gian sau khi nhận thành công. |
| `/spaces/join/{spaceId}/{code}` | Ghi lượt mở khi máy chủ và phiên đã sẵn sàng. Liên kết công khai mở Không gian cho thành viên, liên kết hạn chế hiển thị trạng thái chờ, bị từ chối hoặc không đủ điều kiện. Có thể làm mới trạng thái đang chờ. |

Mã nhận lời mời, kiểm tra địa chỉ máy chủ và giao diện nằm trong [thư mục Flutter invitations](../../mobile/lib/gallery/invitations/). Máy chủ, giao thức, cổng và tiền tố đường dẫn phải tương ứng với endpoint đang sử dụng. Mỗi yêu cầu giữ cố định đích gửi. Khi dùng tên miền công khai của một máy chủ tự lưu trữ, kết nối app qua cùng địa chỉ để mở lời mời của máy chủ đó. Mã dùng trực tiếp được gắn với máy chủ của phiên hiện tại.

[Điểm nhận liên kết](../../mobile/lib/main.dart), [điều hướng](../../mobile/lib/gallery/routing/gallery_routes.dart), [màn hình đăng nhập](../../mobile/lib/widgets/forms/login/login_form.dart), [khung điều hướng sau đăng nhập](../../mobile/lib/presentation/pages/common/gallery_tab_shell.page.dart) và [trang Không gian](../../mobile/lib/pages/library/spaces/spaces.page.dart) là các điểm tích hợp với mã Gallery. App dùng API và quy tắc quyền của máy chủ R12. Khi máy chủ cũ trả trạng thái `ready` cho liên kết chung, app gửi yêu cầu tham gia qua API có sẵn. Các nhãn mới dùng bản dịch chung của fork.

## Xác minh miền staging

[Manifest Android](../../mobile/android/app/src/main/AndroidManifest.xml) giới hạn App Links ở ba đường dẫn nhận lời mời. [Runner](../../mobile/ios/Runner/Runner.entitlements) và [Runner Profile](../../mobile/ios/Runner/RunnerProfile.entitlements) khai báo miền staging cho Universal Links. Caddy phải trả JSON cho hai tài nguyên dưới `/.well-known/`. [Cấu hình Caddy của dự án](../../branding/assets/snphotos-staging-invitation-links.caddy) chứa App ID iOS staging và dùng tên gói cùng SHA-256 của chứng chỉ ký Android. Cần triển khai theo đúng bản ký phân phối và phát hành app mới để mở liên kết trực tiếp từ email. Điểm nhập trong **Không gian** hoạt động trên bản app mới ngay cả khi trình duyệt vẫn xử lý liên kết.

Kiểm tra HTTPS ngày 06/12/2026 cho thấy staging đang trả trang HTML của web cho cả `assetlinks.json` và `apple-app-site-association`. Lần triển khai mã này chưa cập nhật máy chủ hoặc cài bản ký lên điện thoại.

## Kiểm thử và cập nhật fork

Từ `mobile/`, chạy `flutter test --no-pub test/gallery/receive_invitation_test.dart test/presentation/pages/common/gallery_tab_shell_test.dart test/presentation/pages/spaces_page_test.dart test/routing/router_test.dart`. Bộ kiểm thử cấp dữ liệu giả cho API và bao phủ dán liên kết, máy chủ khác, khách mở liên kết, quay về lời mời sau đăng nhập, duyệt trước khi nhận lời mời tổ chức, quyền của người nhận và trạng thái yêu cầu. Chạy `node i18n/gallery/merge.mjs` từ gốc repo rồi sinh loader và khóa dịch Flutter theo tác vụ i18n trong `mobile/mise.toml` trước khi build.

Đã chạy đạt 39/39 ca trong bốn bộ Flutter trên Windows, gồm bảy ca mới dành riêng cho lời mời. Phân tích tĩnh các tệp Flutter liên quan và kiểm tra khóa bản dịch đều đạt.

Thay đổi không có migration. Khi cập nhật Gallery, đối chiếu điểm tiếp nhận URL của auto_route, cách dựng lại phiên đăng nhập, endpoint và SDK Dart. Khi thay chứng chỉ hoặc tên gói, cập nhật liên kết miền tương ứng.
