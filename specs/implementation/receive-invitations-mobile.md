# Nhận lời mời trên Android và iOS

Trong **Không gian → biểu tượng phong bì**, lời mời đích danh hiện thành thẻ. Chọn **Tham gia** để nhận lời mời, hoặc **Mở liên kết mời** để dán liên kết nhận được qua email hoặc từ người mời. Màn hình cũng nhận mã tổ chức gồm 43 ký tự của các phiên bản trước. Android App Links và iOS Universal Links mở cùng màn hình khi hệ điều hành đã xác minh miền staging. Khi cần đăng nhập, app giữ lời mời mới nhất trong bộ nhớ và mở lại sau khi phiên đăng nhập sẵn sàng.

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

Luồng mở liên kết ở R12 dùng schema hiện có. Khi cập nhật Gallery, đối chiếu điểm tiếp nhận URL của auto_route, cách dựng lại phiên đăng nhập, endpoint và SDK Dart. Khi thay chứng chỉ hoặc tên gói, cập nhật liên kết miền tương ứng.

## Hộp lời mời và thông báo đẩy trên iPhone

Trong phong bì, mỗi lời mời đích danh hiển thị tên Không gian hoặc tổ chức, người mời, hạn nhận và nút **Tham gia**. Sau khi nhận lời mời Không gian, app mở Không gian đó. Với tổ chức, app báo đã tham gia và cập nhật danh sách. Kéo xuống để làm mới. Liên kết chung có thể chuyển tiếp vẫn mở qua mục **Mở liên kết mời**. Máy chủ R14 trở về trước dùng được mục này. Web và app cũ tiếp tục nhận lời mời bằng liên kết như trước.

Hộp thư dùng địa chỉ email đã được xác minh. Máy chủ ghi nhận khi đăng nhập qua nhà cung cấp có xác nhận email, hoặc khi tài khoản nhận đúng một liên kết đích danh được gửi qua email. Tài khoản cũ có thể cần đăng nhập lại hoặc mở lời mời đầu tiên từ hộp thư. Việc cấp quyền vẫn qua các kiểm tra thành viên, vai trò, gói, hạn dùng và trạng thái của lời mời hiện có.

Trên iPhone, vào **Cài đặt → Thông báo** để bật hoặc tắt riêng **Lời mời** và **Ảnh mới trong Không gian**. Mặc định cả hai tắt. Lần đầu bật, cho phép thông báo trong hộp thoại iOS. Lựa chọn áp dụng cho phiên đăng nhập trên máy này. Chạm thông báo lời mời để mở phong bì. Thông báo ảnh mở Không gian nếu có một nơi nhận ảnh mới, hoặc danh sách Không gian nếu có nhiều nơi.

Máy chủ kiểm tra lời mời khoảng mỗi phút. Mỗi máy nhận tối đa một bản tổng hợp ảnh trong mỗi chu kỳ 15 phút. Máy chủ đếm ảnh người khác thêm trực tiếp vào Không gian hoặc tải vào album hiển thị trong dòng ảnh của Không gian. Một ảnh xuất hiện qua cả hai đường chỉ được đếm một lần trong cùng Không gian. Máy chủ kiểm tra lại tư cách thành viên, ảnh đã xóa và chế độ hiển thị trước khi gửi. Sau gián đoạn, máy chủ tìm sự kiện trong tối đa 24 giờ. Nội dung trên màn hình khóa chỉ có thông báo lời mời hoặc tổng số ảnh và số Không gian.

### Cấu hình bản staging

1. Trong Apple Developer, bật **Push Notifications** cho App ID `staging.com.songngocict.snphotos`. Tạo lại profile Ad Hoc của Runner với capability mới và iPhone thử, rồi cập nhật profile trong **Codemagic → Team settings → Code signing identities**. Workflow `ios-staging-codemagic` kiểm tra entitlement `aps-environment=production` của Runner sau khi xuất IPA. [Đăng ký app với APNs](https://developer.apple.com/documentation/usernotifications/registering-your-app-with-apns)
2. Tạo hoặc dùng khóa APNs được phép gửi cho App ID này. Gắn tệp `.p8` chỉ đọc vào container dịch vụ, rồi đặt các biến dưới đây cho cả API và microservices. Bản Ad Hoc và TestFlight dùng môi trường production của APNs. [Xác thực máy chủ với APNs](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns)

   ```dotenv
   SNPHOTOS_APNS_KEY_FILE=/run/secrets/snphotos-apns.p8
   SNPHOTOS_APNS_KEY_ID=<Apple Key ID>
   SNPHOTOS_APNS_TEAM_ID=<Apple Team ID>
   SNPHOTOS_APNS_TOPIC=staging.com.songngocict.snphotos
   SNPHOTOS_APNS_SANDBOX=false
   ```

3. Tải mã nguồn R14 và kiểm tra SHA-256 của **tệp nén** là `db6552ecc431095ce4acb0fb1105c0f85abeea61c5e8bc46c71d90d23da3f33c`. Giải nén, vào thư mục gốc của R14 và áp dụng bản vá máy chủ từ nhánh iOS. Mã nguồn máy chủ của staging được phát hành theo từng gói R14. Nhánh iOS mang bản vá để build đúng phiên bản đang chạy. [Mã nguồn R14](https://staging.snphotos.songngocict.com/source/snphotos-stage-snmark-20261209-r14.tar.gz) · [Bản vá máy chủ](../../deployment/staging/ios-notifications-r14.patch)

   ```sh
   git apply --check /path/to/ios-notifications-r14.patch
   git apply /path/to/ios-notifications-r14.patch
   cd server
   pnpm exec nest build
   node bin/sync-gallery-migrations.mjs
   ```

4. Đóng gói và triển khai API cùng microservices từ đầu ra mới, bao gồm migration `1802900000000-InvitationInboxIdentity`. Sử dụng quy trình triển khai của staging và giữ gói mã nguồn tương ứng với image mới. Máy chủ cần kết nối HTTPS ra APNs. Chạy workflow Codemagic từ nhánh iOS và cài IPA Ad Hoc lên thiết bị đã đăng ký.
5. Trên iPhone của người nhận, đăng nhập, bật hai công tắc và khóa máy. Dùng tài khoản khác gửi lời mời đích danh. Chạm thông báo, mở phong bì và chọn **Tham gia**. Sau đó thêm một nhóm ảnh vào Không gian, đợi một chu kỳ tổng hợp và thử lại sau khi tắt **Ảnh mới trong Không gian**.

### Mã nguồn và kiểm chứng

Phần Flutter nằm trong `mobile/lib/gallery/invitations/`. Trang Không gian, khung điều hướng và trang cài đặt thông báo là các điểm tích hợp với Gallery. Trong iOS, `Runner/AppDelegate.swift` chuyển token và thao tác chạm sang Flutter, còn Runner giữ entitlement APNs. Các đường dẫn mới là `GET /api/invitation-inbox`, hai thao tác nhận lời mời và `GET/PUT /api/ios-push`. Định nghĩa OpenAPI đi cùng nhánh để Codemagic sinh đúng SDK Dart.

Migration tạo bảng chứng thực email, bảng đăng ký push gắn với phiên và chỉ mục theo thời điểm thêm ảnh. Khi xóa phiên đăng nhập, bản ghi thiết bị được xóa theo. Khi hạ migration, dữ liệu được lưu để khôi phục các phiên và địa chỉ còn hợp lệ khi nâng cấp lại. Script chuyển về Immich xóa dữ liệu riêng của fork. Khi cập nhật upstream, đối chiếu callback OAuth, luồng ghi ảnh vào Không gian, cách hủy phiên và chữ ký delegate iOS.

Đã build Nest từ mã nguồn R14 sau khi áp dụng bản vá. Ba bộ kiểm thử PostgreSQL chạy 13 ca, gồm tổng hợp ảnh trong album và Không gian, tính một lần cho ảnh trùng, thành viên đã rời, thiết bị mất hiệu lực, đổi tài khoản, gửi lại và tắt thông báo. Bốn bộ Flutter chạy 31 ca. Phân tích tĩnh Dart và kiểm tra cú pháp Swift đều đạt. Bộ kiểm tra mở rộng trên Windows còn ba ca ảnh đại diện OAuth so sánh đường dẫn POSIX với đường dẫn Windows. Việc ký IPA và nhận thông báo qua APNs trên iPhone cần thực hiện khi triển khai staging.
