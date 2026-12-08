# Đăng nhập SNPhotos trên mobile

Bản Flutter Android và iOS tự kết nối `https://staging.snphotos.songngocict.com` khi mở màn hình đăng nhập. Sau khi tải cấu hình máy chủ, trang hiển thị Google trước và Apple bên dưới. Nút phương thức chỉ mở phiên xác thực hệ thống sau khi được chọn. Hủy xác thực đưa người dùng về lại màn hình đăng nhập. Nếu máy chủ không kết nối được, màn hình cho phép thử lại. Mật khẩu và passkey được hiển thị theo cấu hình máy chủ.

[Cấu hình Flutter](../../mobile/lib/gallery/snphotos_login_config.dart) đặt cặp URL mặc định cho staging. Các biến build `SNPHOTOS_SERVER_URL` và `SNPHOTOS_AUTH_ORIGIN` cấu hình URL máy chủ và origin authentik. Đặt `--dart-define=SNPHOTOS_SERVER_URL=` để dùng lại màn hình nhập địa chỉ của Gallery. Bản production cần cấu hình cặp URL và triển khai flow tương ứng trước khi build. Tài khoản có phiên hợp lệ tiếp tục dùng máy chủ của phiên đó.

[Form đăng nhập fork](../../mobile/lib/widgets/forms/login/login_form.dart) dùng các icon đã dùng trên web. [Dịch vụ OAuth fork](../../mobile/lib/services/oauth.service.dart) dùng phiên xác thực hệ thống của Android/iOS với URL authorize do Gallery cấp và giữ kiểm tra state, PKCE. Staging đã đăng ký `app.immich:///oauth-callback` trước thay đổi. [Cấu hình authentik](../../branding/scripts/configure-staging-authentik-social-start.py) giới hạn theo client OIDC staging và yêu cầu PKCE S256 cho mobile. [Proxy và quy tắc trả về](../../branding/scripts/staging-oauth-redirect.py) cùng [Caddy](../../branding/assets/authentik-staging-oauth-retry.caddy) xử lý luồng trung gian trên máy chủ, rồi trả mã về app. App dùng API hiện có để đổi mã lấy phiên. Luồng này dùng tài khoản web staging hiện có.

Để áp dụng lại trên staging, chạy script cấu hình bằng `ak shell` trong authentik, cài lại script Python tại `/usr/local/lib/snphotos/staging-oauth-redirect.py`, khởi động lại `snphotos-staging-oauth-redirect.service` và validate/reload Caddy. Không cần migration. Để hoàn tác, cài lại Caddyfile từ `/etc/caddy/Caddyfile.before-snphotos-mobile-oauth`, script từ `/usr/local/lib/snphotos/staging-oauth-redirect.py.before-mobile` và áp dụng lại bản script cấu hình authentik trước thay đổi. Khi cập nhật upstream, đối chiếu lại scheme callback trong manifest Android, phiên xác thực iOS, API mobile OAuth và giá trị callback đã đăng ký ở authentik.

Chạy Android trên môi trường Windows đã chuẩn bị bằng `./run-android.ps1` từ thư mục chứa `gallery`. Để dựng APK mà không kết nối điện thoại, dùng `./run-android.ps1 -BuildOnly`. Kiểm tra callback từ thư mục `mobile` bằng `flutter test --no-pub test/services/oauth_service_test.dart`. Build IPA dùng Xcode và cấu hình ký của dự án.

#### Bản Android debug dùng để đối chiếu với web R12

[Lệnh Windows](../../mobile/scripts/run-android.ps1) và [bước chuẩn bị nguồn](../../mobile/scripts/prepare-android-debug.sh) dùng Flutter ở `../.android-build/flutter` và bộ Rust đã chuẩn bị cho máy Windows. Trước khi dựng, sinh SDK Dart và các lớp Flutter theo `mobile/mise.toml` trong cây mã đang phát triển. Lệnh sao chép mã Flutter, thư viện native, SDK, tài nguyên và cấu hình Android sang `../.android-build/current`, áp dụng thương hiệu SNPhotos và sinh bản dịch ở đó. Quy trình dùng WSL với Bash, rsync, jq, Node và ImageMagick. Phiên bản hiển thị lấy từ tag của fork hoặc biến `FORK_VERSION`. Khi chỉ định thiết bị, dùng `./run-android.ps1 -DeviceId <id>`.

APK debug nằm ở `../.android-build/current/mobile/build/app/outputs/flutter-apk/app-debug.apk`. Trong lần cập nhật upstream, kiểm tra lại các đầu vào Flutter, nhóm hàm branding và phiên bản Rust trong `native/crates/native_core_ffi/rust-toolchain.toml`. Checkout cũ ở `../.android-build/src` vẫn phục vụ các thử nghiệm Xcross trước đây. Các thành phần kế thừa tiếp tục dùng giấy phép và thông báo bản quyền của repo. Khi phân phối APK, đóng gói nguồn tương ứng với bản dựng, gồm cả các thay đổi Flutter và hai script trên.

Ngày 06/12/2026, đã dựng APK `de.opennoodle.gallery.debug`, phiên bản `5.11.1-DEBUG`, mã build 1. Android Build Tools xác nhận chữ ký APK v2 và ba nhóm đường dẫn mời trong manifest. Gói có thư viện native cho arm64-v8a, armeabi-v7a và x86_64. Đã đối chiếu kernel Dart trong APK với kernel vừa biên dịch và kiểm tra có đủ bốn màn hình mới. SHA-256 của APK là `d36cf1204b98103f0715b7eec6fc5d061370096e368f442c40a59b7f6a148ba5`.

Kiểm tra trên Windows đạt 147 ca chức năng Flutter và hai ca render giao diện Chia sẻ, Hoạt động bằng tiếng Việt. Phân tích tĩnh các điểm tích hợp không phát hiện lỗi. Mười thao tác API dùng cho liên kết và nhận lời mời có cùng định nghĩa với mã nguồn web staging R12. Việc mở email trực tiếp qua hệ điều hành còn cần áp dụng [cấu hình liên kết miền staging](../../branding/assets/snphotos-staging-invitation-links.caddy) và thử trên thiết bị có cài bản ký tương ứng.

Hai nút có mức hiển thị tương đương. Google dùng phiên xác thực hệ thống. Trước khi phát hành, xác minh đăng nhập thật trên Android và iOS, chuẩn bị tài khoản cho App Review và kiểm tra đường dẫn xóa tài khoản trong ứng dụng cùng trang yêu cầu xóa trên web nếu bật đăng ký tài khoản trên Google Play. [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) [Google OAuth policies](https://developers.google.com/identity/protocols/oauth2/policies) [Yêu cầu xóa tài khoản của Google Play](https://support.google.com/googleplay/android-developer/answer/13327111)
Đã kiểm tra Dart không có lỗi và chạy qua 10 bài kiểm thử callback của mobile. Kiểm thử HTTPS staging xác nhận cả hai nút mở đúng nhà cung cấp, Google giữ lựa chọn tài khoản, Apple giữ callback POST và hủy trả về ứng dụng. Mô phỏng xác thực thành công từ mỗi nguồn trên tài khoản tạm đã đi qua callback PKCE và truy cập được API bằng phiên mobile. Kiểm thử đăng xuất web cũng tiếp tục qua. Chưa xác nhận UI và luồng trình duyệt hệ thống trên thiết bị Android hoặc iOS.
Đã build thành công APK debug Android ở `.android-build/src/mobile/build/app/outputs/flutter-apk/app-debug.apk` trong thư mục làm việc. Chưa build iOS.
### Bản debug iPhone qua Xcross

Bản staging iOS dùng Bundle ID `staging.com.songngocict.snphotos`. [Cấu hình ký của Runner](../../mobile/ios/Signing.xcconfig) và [Xcode project](../../mobile/ios/Runner.xcodeproj/project.pbxproj) cho phép override riêng Bundle ID và App Group của Debug, gồm Widget và Share Extension. File `mobile/ios/Signing.local.xcconfig` bị Git bỏ qua và chứa override ở máy phát triển. App Group dự kiến là `group.staging.com.songngocict.snphotos` và cần đối chiếu với Apple Developer khi ký.

Xcross 2.1.3 không phân giải được biến Bundle ID của Runner từ cấu hình này. Trong checkout build có dependencies đã sinh, đặt giá trị Bundle ID cụ thể vào `ios/Runner/Info.plist` rồi dùng `XCROSS_BUNDLE_ID=original` khi chạy Xcross để giữ đúng App ID. Chạy `xcross flutter doctor` để kiểm tra SDK và cấu hình xác thực, sau đó `xcross flutter build --no-pub --debug` để kiểm tra build trên Windows. Việc cài và chạy thiết bị cần tunnel qua PowerShell Administrator và iPhone đã bật Developer Mode. [Tài liệu Xcross](https://xcross.sh/docs/quick-start/)
Xcross nhận đúng Bundle ID staging và đã biên dịch Dart cùng native assets. Trong bước đóng gói, Xcross báo bỏ qua các plugin chỉ có CocoaPods, gồm `flutter_secure_storage`, `cupertino_http` và `share_handler_ios`. Cần xác minh hoặc xử lý các phụ thuộc này trước khi dùng bản Xcross để kiểm thử đăng nhập iOS. [Giới hạn plugin của Xcross](https://xcross.sh/docs/faq/)
Build Xcross debug đã hoàn tất. Kiểm tra `Info.plist` trong `.android-build/src/mobile/build/xcross-ios/immich_mobile.app` xác nhận đúng Bundle ID và có executable.

Đã dùng `xcross flutter run --no-pub --debug --usb` để ký, cài và mở app trên iPhone. Tên hiển thị `SNPhotos Staging` được đặt trong checkout build để dễ nhận ra bản thử nghiệm. Danh sách app trên iPhone xác nhận đúng Bundle ID và phiên bản 5.11.1. Xcross báo debugger đã kết nối và Flutter main isolate đang chạy. Chưa kiểm thử đăng nhập Google hoặc Apple trên iPhone. Provisioning hiện tại chưa có App Group nên Widget và Share Extension chưa chia sẻ được dữ liệu với app.
#### Lỗi phát hiện khi chạy trên iPhone

Ảnh chụp của bản Xcross cho thấy Flutter dừng ở `NetworkRepository.init` vì kênh Pigeon `NetworkApi.getClientPointer` chưa được đăng ký. `AppDelegate.swift` của SNPhotos đăng ký kênh này trong `registerPlugins`. Xcross dùng Runner riêng và bỏ qua `AppDelegate.swift` của dự án, đồng thời bỏ các plugin CocoaPods cần cho app. Bản kiểm thử đầy đủ cần build Runner thật bằng Xcode và CocoaPods. [Tài liệu Runner của Xcross](https://github.com/arxdeus/xcross#flutter-plugins)

Icon màn hình chính có ba vạch đen trên bản Xcross. PNG 120×120 trong catalog nguồn và PNG rời trong gói Xcross trùng từng pixel và có alpha 255 toàn ảnh. Cần so sánh icon từ catalog đóng gói bằng Xcode trên iPhone để xác nhận lỗi hiển thị. Repo đã có workflow macOS cục bộ, còn repository GitHub của dự án chưa có workflow chạy được hoặc môi trường ký `mobile-build` tại thời điểm kiểm tra.
#### Kiểm thử riêng đăng nhập bằng Xcross

[Entrypoint debug](../../mobile/lib/xcross_sign_in.dart) dùng API HTTPS trực tiếp tới staging và cùng [dịch vụ OAuth](../../mobile/lib/services/oauth.service.dart) với app đầy đủ. Cách này bỏ qua bước bootstrap cần kênh mạng iOS của Runner thật. Sau Google hoặc Apple, màn hình gọi API hồ sơ để xác nhận phiên. Token chỉ giữ trong bộ nhớ. Nút đăng xuất thu hồi phiên SNPhotos qua API. Bản kiểm thử này không thực hiện đồng bộ ảnh, backup, Widget hoặc Share Extension.

Đồng bộ hai tệp Dart vào checkout build Xcross đã chuẩn bị. Dùng `xcross flutter run --no-pub --debug --usb -t lib/xcross_sign_in.dart` nếu cần hot reload. Để mở lại từ màn hình chính iPhone, dùng `xcross flutter run --no-pub --release --usb -t lib/xcross_sign_in.dart -D SNPHOTOS_XCROSS_STANDALONE=true`. Entrypoint luôn giới hạn ở staging và yêu cầu cờ trên cho bản ngoài debug. Dùng lại `lib/main.dart` để build app đầy đủ khi có Xcode và CocoaPods. Không cần migration.
Đã phân tích Dart và cài lại trên iPhone qua USB. Debugger kết nối và xác nhận tiến trình Flutter chạy đúng entrypoint kiểm thử. Chưa đăng nhập Google hoặc Apple bằng tài khoản người dùng trên thiết bị.
Đã ký và cài bản staging AOT lên cùng iPhone. Sau khi kết thúc phiên Xcross, đã đóng tiến trình cũ và mở lại app qua dịch vụ thiết bị mà không gắn debugger. App vẫn chạy và màn hình Google/Apple hiển thị. Công cụ Swift hiện không tạo được dSYM cho bản thử nghiệm, nhưng bước cài đặt và kiểm tra khởi động đã hoàn tất.
#### Icon màn hình chính của bản Xcross

SpringBoard trả về đúng ba vạch đen cho bản staging cũ, dù PNG gốc sạch. [Script chuẩn bị icon](../../branding/scripts/prepare-xcross-ios-icons.py) giữ nguyên ảnh thương hiệu và chỉ đổi cách đóng gói của checkout Xcross. Script thêm PNG rời vào Resources của Runner, dùng `CFBundleIconFiles` và dời riêng bộ AppIcon gốc ra ngoài catalog để Xcross không tạo ảnh icon từ bộ đó.

Từ gốc repo, chạy `python branding/scripts/prepare-xcross-ios-icons.py ../.android-build/src/mobile` trước khi chạy lệnh Xcross release ở trên. Nếu cần hoàn tác, khôi phục checkout iOS từ mã gốc và áp dụng lại cấu hình staging. Không đổi Bundle ID, dữ liệu app hay catalog Xcode trong repo. Đã kiểm tra script chạy lại, nội dung gói AOT, cài cập nhật và khởi chạy lại trên iPhone. Icon do SpringBoard trả về sau cập nhật không còn vạch đen.
#### Thư viện sau đăng nhập trên bản Xcross

[Màn hình thư viện Xcross](../../mobile/lib/gallery/xcross_photo_library.dart) mở ngay khi API xác nhận hồ sơ sau OAuth. Màn hình lấy từng trang ảnh dòng thời gian thuộc tài khoản hiện tại qua API tìm kiếm metadata của Gallery. Ảnh thu nhỏ và bản xem trước dùng API media có xác thực, hỗ trợ xem phóng to, tải lại và đăng xuất. Giao diện có trạng thái thư viện trống hoặc tải lỗi. App đầy đủ vẫn dùng quy trình khởi tạo và các tính năng iOS native của Runner.

Khi chuẩn bị checkout Xcross, đồng bộ thêm `lib/gallery/xcross_photo_library.dart` rồi chạy lệnh AOT staging ở trên. Không cần migration. Chỉ tải ảnh từ máy chủ hiện tại bằng phiên trong bộ nhớ. Bản này dùng để xem ảnh và kiểm thử OAuth, chưa hỗ trợ tải ảnh lên, album hoặc đồng bộ.
Đã chạy Dart analyzer và kiểm thử widget với API giả lập cho danh sách ảnh, ảnh thu nhỏ, xem trước, phân trang và nút đăng xuất. Đã ký, cài cập nhật và khởi động lại bản AOT trên iPhone mà không gắn debugger. Chưa kiểm tra ảnh của tài khoản thật sau đăng nhập trên thiết bị.
#### Cân kích thước biểu tượng đăng nhập

[Widget icon dùng chung](../../mobile/lib/gallery/snphotos_social_icon.dart) đặt hai biểu tượng trong khung 18×18. Nội dung logo Apple trong ảnh gốc có viền đen rộng nên phóng phần ảnh lên 40×40 rồi cắt trong khung, dịch tâm dọc theo logo. Áp dụng cho Android, iOS và màn hình Xcross. [CSS web](../../web/static/snphotos-social.css) và [CSS authentik](../../branding/assets/authentik-staging-social.css) dùng cùng khung và cách căn. Dùng lại ảnh gốc và màu nút hiện có.
Đã triển khai CSS trên web staging và cấu hình Brand authentik. Tệp CSS trả qua HTTPS khớp với nguồn. Đã kiểm tra Dart và cài bản AOT trên iPhone, nơi hai logo render với chiều cao gần bằng nhau. Android dùng cùng widget qua `run-android.ps1`, chưa kiểm tra trực tiếp trên thiết bị. VPS giữ bản Compose ở `docker-compose.override.yml.before-social-icons` và bản CSS authentik ở `/data/snphotos-social-icons-before.css` để hoàn tác.
#### Đăng nhập bằng mật khẩu trên bản Xcross

[Entrypoint Xcross](../../mobile/lib/xcross_sign_in.dart) lấy `passwordLogin` và `oauth` từ API tính năng của Gallery khi mở màn hình, khi app quay lại foreground và khi quay về màn hình đăng nhập sau đăng xuất. Email và mật khẩu xuất hiện khi admin bật mật khẩu. Hai nút xã hội xuất hiện khi bật OAuth. Nếu không lấy được cấu hình, màn hình hiển thị nút thử tải lại.

Form gửi thông tin qua API đăng nhập HTTPS hiện có. Sau thành công, app tải hồ sơ bằng phiên mới rồi mở thư viện ảnh như luồng OAuth. Tài khoản cần đổi mật khẩu được hướng dẫn đổi trên web. Không cần đổi cấu hình máy chủ hay migration. Đồng bộ entrypoint đã sửa vào checkout Xcross và build AOT theo lệnh ở trên.
Đã xác nhận API staging đang bật cả `passwordLogin` và `oauth`, Dart analyzer qua, bản AOT cài cập nhật thành công và iPhone hiển thị Email, Mật khẩu, Google và Apple sau khi mở lại app. Chưa thử gửi mật khẩu của người dùng trên iPhone.
#### Dùng chung giao diện đăng nhập của fork

Chuyển nguyên phần Email, Mật khẩu và nút Đăng nhập từ `LoginForm` sang [widget dùng chung](../../mobile/lib/widgets/forms/login/password_login_form.dart). Hai bản dùng chung `ImmichForm`, `ImmichEmailInput`, `ImmichPasswordInput`, nhãn dịch, kiểm tra email và điều hướng bàn phím. [Nút đăng nhập xã hội](../../mobile/lib/gallery/snphotos_social_login_button.dart) cũng được dùng chung. Bản Xcross khởi tạo theme, bản dịch, logo và tiêu đề hiện có của fork, rồi gọi API trực tiếp theo cơ chế Xcross. Bản đầy đủ vẫn dùng `LoginForm` và luồng native của nó.

Đồng bộ các widget mới theo `run-android.ps1` hoặc copy chúng vào checkout build Xcross cùng entrypoint. Không có thay đổi API hay migration.
Đã cài bản AOT lên iPhone và kiểm tra màn hình dùng theme tối của fork, gồm hai trường viền bo góc, nút hiện mật khẩu và các nút đăng nhập. Không gửi mật khẩu trong lượt kiểm tra giao diện.
#### Ký thử App Group và extension trên Xcross

Bản staging AOT được ký với App Group `group.staging.com.songngocict.snphotos`. Checkout Xcross dùng Bundle ID cụ thể của hai extension để trình đọc dự án của Xcross nhận ra. Trong checkout thử nghiệm, Share Extension biên dịch hai file Swift có sẵn từ gói `share_handler_ios` thay cho mô-đun CocoaPods, với import Foundation bổ sung. Widget chỉ bỏ biên dịch các khối `#Preview` khi build AOT trên Windows. Các điều chỉnh này nằm ở checkout build, giữ các target nguồn của Xcode.

Đặt `XCROSS_APP_GROUP` bằng App Group staging và dùng lệnh release ở trên. Đã lưu bản dự phòng của profile staging cũ thiếu quyền để Xcross làm mới. Đã xác nhận gói có đủ hai `.appex`, ba provisioning profile và entitlement chữ ký đều chứa App Group đúng. Thiết bị đã nhận bản cài. Xcross bỏ qua storyboard của Share Extension theo cơ chế principal class và catalog ảnh riêng của Widget. Chưa kiểm tra dùng Widget hoặc chia sẻ ảnh thực tế.

#### Build iOS từ entrypoint gốc của fork trên Xcross

`mobile/lib/main.dart` khởi tạo hệ thống native trước khi vào màn hình đăng nhập. Xcross dùng Runner do công cụ tạo. Trong dự án Xcode, [AppDelegate.swift](../../mobile/ios/Runner/AppDelegate.swift) đăng ký kênh Pigeon và tác vụ nền. Bản staging thử trước đây dừng tại `NetworkApi.getClientPointer` vì Runner của Xcross chưa đăng ký kênh này.

Thử nghiệm dùng checkout cục bộ `../.android-build/src/mobile`. Plugin SwiftPM tạm `xcross_runner_probe` đăng ký kênh mạng qua `FlutterPluginRegistrar`, dùng bản sao của `Network.g.swift`, `NetworkApiImpl.swift`, `URLSessionManager.swift` và kiểu lỗi Pigeon từ fork. Plugin tạm bỏ phần kết nối với `VideoProxyServer` để kiểm tra việc đóng gói kênh mạng độc lập. Thay đổi nằm trong checkout build. Pipeline Xcode dùng mã iOS gốc.

Trong checkout đã chuẩn bị, chạy `flutter pub get --offline` với toolchain đã cài sẵn rồi chạy `xcross flutter build --no-pub --release -t lib/main.dart`. Khôi phục `pubspec.before-xcross-runner-probe.yaml.bak` thành `pubspec.yaml` trong checkout rồi chạy lại `flutter pub get --offline` để bỏ thử nghiệm.

Để chạy app đầy đủ, cần đưa các kênh còn lại và vòng đời tác vụ nền vào Runner mà Xcross sử dụng. Log hiện ghi nhận bảy plugin bị bỏ qua vì chỉ có CocoaPods gồm `bonsoir_darwin`, `cupertino_http`, `flutter_local_notifications`, `flutter_secure_storage`, `fluttertoast`, `native_video_player` và `share_handler_ios`. Cần đóng gói các phụ thuộc này qua SwiftPM. Khi cập nhật upstream, đối chiếu phần đăng ký trong AppDelegate, mã Pigeon và phiên bản package native. Việc ký App Group và đóng gói hai extension đã được kiểm tra trên bản staging thử nghiệm riêng. Cần xác nhận lại khi bản đầy đủ chạy được trên iPhone.

Kết quả kiểm tra trên Windows với Xcross 2.1.3. Build release kết thúc với mã 0 và tạo `build/xcross-ios/immich_mobile.app`. Gói có Bundle ID `staging.com.songngocict.snphotos`, lớp đăng ký plugin, tên kênh `NetworkApi.getClientPointer` trong framework và cả hai `.appex`. Xcross báo thiếu dSYM của Dart do lỗi công cụ tạo symbol, bỏ qua storyboard của Share Extension và catalog ảnh riêng của Widget. Đây là kiểm tra nội dung gói. Chưa ký bản thử nghiệm này bằng profile Apple hoặc cài lên iPhone để xác nhận khởi động và các tính năng native.

#### Build iOS staging đầy đủ trên Codemagic

[Workflow Codemagic](../../codemagic.yaml) build release từ `mobile/lib/main.dart` trên Xcode 26.2. Workflow dùng bộ sinh OpenAPI, Dart, Pigeon và Rust của fork, Podfile gốc cho plugin Flutter, và các target Runner, Share Extension, Widget gốc. Script branding hiện có áp dụng icon và nhận diện trong checkout CI, sau đó đồng bộ số build của ba target. App kết nối máy chủ và OAuth staging bằng Dart defines. Luồng sau đăng nhập vẫn do ứng dụng fork xử lý.

Commit mã mobile, branding và `codemagic.yaml` lên cùng nhánh thử nghiệm. Trong Codemagic, thêm repo GitHub rồi vào **Team settings → Code signing identities** và thêm chứng chỉ Apple Distribution cùng ba profile Ad Hoc. Dùng cùng chứng chỉ và chọn iPhone thử trong các profile của `staging.com.songngocict.snphotos`, `staging.com.songngocict.snphotos.ShareExtension` và `staging.com.songngocict.snphotos.Widget`. Bật App Group `group.staging.com.songngocict.snphotos` cho cả ba App ID. Runner khai báo quyền Associated Domains và Access WiFi Information. Giữ tệp Apple và các tệp cấu hình máy chủ chứa bí mật ngoài Git.

Chọn nhánh đã push rồi chạy **SNPhotos iOS Staging (Ad Hoc)**. Workflow xuất IPA từ `mobile/build/ios/ipa/` và kiểm tra chữ ký cùng quyền App Group của cả ba bundle. Dùng mã QR của artifact để cài lên thiết bị đã đăng ký. Sau khi cài, kiểm tra mở lại từ màn hình chính, đăng nhập, giao diện thư viện gốc, Share Extension và Widget.

Đã đối chiếu schema chính thức Codemagic và cú pháp Bash trên Windows. Chưa chạy build trên Codemagic hoặc kiểm chứng IPA trên iPhone. Không cần migration. Khi cập nhật upstream, đối chiếu phiên bản Flutter/Xcode, tác vụ mise và cấu hình entitlement của các target. Để bỏ cấu hình CI, gỡ workflow `snphotos-ios-staging`.

Bộ ký Ad Hoc đã được tạo qua App Store Connect API cho iPhone 16 Pro Max đã đăng ký. Đã đối chiếu mã nhóm Apple, Bundle ID, App Group, chứng chỉ và thiết bị trong cả ba profile. Runner có thêm quyền Associated Domains và Access WiFi Information. Tệp `.p12`, mật khẩu và các profile nằm trong thư mục quyền truy cập giới hạn dưới `%LOCALAPPDATA%\SNPhotos\ios-staging-signing`. Chưa đưa bộ ký vào Codemagic.

Lượt build đầu trên Codemagic cài xong 32 pod rồi dừng ở `cargo: command not found` trong tác vụ sinh mã Rust. Workflow đã được sửa để lấy đường dẫn `cargo` của toolchain qua `rustup which`, lưu đường dẫn qua `CM_ENV` và đưa vào PATH của cả bước codegen lẫn bước build IPA. Schema Codemagic và cú pháp Bash đã qua kiểm tra. Chưa xác nhận kết quả chạy lại trên macOS.

Người dùng xác nhận đã cài được bản Codemagic lên iPhone. Màn hình đăng nhập báo lệch phiên bản vì IPA mang số Immich nền `3.4.2` từ pubspec, còn staging trả Gallery `5.11.1` khi có header `x-gallery-app`. Workflow dùng `SNPHOTOS_IOS_VERSION` cho Flutter và đồng bộ phiên bản Runner, Share Extension, Widget. Giữ cơ chế kiểm tra tương thích hiện có. Đã đối chiếu phiên bản từ API staging và chạy thử đoạn cập nhật trên bản sao của ba plist. Cần xác nhận màn hình đăng nhập trên IPA build lại. Khi cập nhật staging từ upstream, đối chiếu số bản fork trong workflow với bản staging tương ứng.

#### Chính sách đăng nhập và phiên bản của IPA staging

[Màn hình đăng nhập](../../mobile/lib/widgets/forms/login/login_form.dart) chỉ bật từng phương thức sau khi đọc thành công `GET /api/server/features` cho máy chủ đang kết nối. Khi yêu cầu lỗi, bản staging hiển thị **Thử lại** và ẩn các phương thức đăng nhập. Màn hình tải lại chính sách sau khi người dùng quay về từ nền. Khi máy chủ trả `oauth=true` và `passwordLogin=false`, các nút **Tiếp tục với Google** và **Tiếp tục với Apple** xuất hiện, còn trường email và mật khẩu được ẩn. Thông tin phiên bản và nhãn OAuth được tải riêng để chính sách vẫn có hiệu lực khi một API phụ gặp lỗi.

Trong luồng cũ, [provider thông tin máy chủ](../../mobile/lib/providers/server_info.provider.dart) có thể giữ giá trị mặc định hoặc dữ liệu từ lần đọc trước khi yêu cầu thất bại. Form đã dùng các giá trị đó làm chính sách và so sánh cả phiên bản khởi tạo `0.0.0`. Form hiện dùng kết quả của lần đọc đang hoạt động. [Dịch vụ API](../../mobile/lib/services/api.service.dart) lưu đúng địa chỉ đã kiểm tra bằng `/server/ping` ngay cả khi `/.well-known/immich` bị lỗi và gắn header nhận diện Gallery trước khi gửi yêu cầu. Cảnh báo tương thích chỉ xuất hiện sau khi đã có phiên bản máy chủ và app để so sánh.

[Workflow Codemagic](../../codemagic.yaml) dùng `SNPHOTOS_IOS_VERSION` và `BUILD_NUMBER` của workflow cho Flutter và cả ba target Xcode. Bước cuối đọc lại hai giá trị trong chính Runner, Share Extension và Widget của IPA đã xuất trước khi lưu artifact `SNPhotos-Staging-<version>-<build>.ipa`. Chân trang đăng nhập hiển thị cùng phiên bản và số build để đối chiếu với tệp đã cài. Bản staging này dùng phiên bản Gallery `5.11.1`.

Kiểm tra ngày 06/12/2026 bằng SDK Dart trên Windows đã đọc được đúng cấu hình OAuth và phiên bản của staging, đồng thời tạo được URL đăng nhập Google và Apple có state và PKCE. Chạy `flutter test --no-pub test/gallery/staging_login_test.dart test/gallery/gallery_app_header_test.dart` từ thư mục `mobile` để tái kiểm tra trường hợp mất kết nối, thử lại, tải lại sau khi về từ nền và cảnh báo lệch phiên bản thật. Đã kiểm tra script Codemagic với hai số build liên tiếp trên bản sao của dự án Xcode. Việc ký IPA và đăng nhập bằng tài khoản thật trên iPhone cần được xác nhận trên lượt build mới. Thay đổi không cần migration hoặc chỉnh cấu hình quản trị.

#### Cập nhật iOS production qua App Store

**Trạng thái chờ triển khai trước khi phát hành iOS production.** Nút **Cập nhật** của bản production phải mở trang **SNPhotos** trên App Store. Lấy URL và Apple ID dạng số từ hồ sơ SNPhotos trong App Store Connect, rồi cấu hình URL cho bản production. Hiện [hằng số link iOS](../../mobile/lib/constants/constants.dart) vẫn trỏ tới App Store của Noodle Gallery và được dùng ở [thông báo cập nhật sau đăng nhập](../../mobile/lib/widgets/common/app_bar_dialog/server_update_notification.dart).

Thông báo có bản iOS mới phải dựa trên bản SNPhotos đã phát hành cho người dùng production. Xử lý riêng cảnh báo app và máy chủ không tương thích đang hiện ở màn hình đăng nhập. Khi cập nhật từ upstream, rà lại nguồn báo phiên bản và link mở từ nút **Cập nhật**.

Trước khi phát hành, kiểm thử với một bản production cũ hơn bản đã có trên App Store. Xác nhận nút **Cập nhật** mở đúng trang SNPhotos với Apple ID của hồ sơ production, và phiên bản đã mới nhất không hiện thông báo cập nhật. [Cách cập nhật ứng dụng qua App Store](https://support.apple.com/en-us/102629)

## Cài đặt và thông tin tài khoản trên mobile

Trong **Cài đặt**, hai mục **Nâng cao** và **Kết nối mạng** chỉ hiển thị cho quản trị viên máy chủ đã đăng nhập. Danh sách trên điện thoại, khung nội dung trên máy tính bảng và trang cài đặt con đều dùng cùng điều kiện hiển thị. Khi cập nhật mã Gallery, đối chiếu cả ba điểm này. [Trang cài đặt Flutter](../../mobile/lib/pages/common/settings.page.dart)

Bảng tài khoản hiển thị phiên bản ứng dụng, số build và thông báo cập nhật khi có. Bảng ẩn địa chỉ, phiên bản hiện tại và phiên bản phát hành mới nhất của máy chủ cho mọi tài khoản. Thay đổi áp dụng khi cài bản ứng dụng mới. [Widget thông tin tài khoản](../../mobile/lib/widgets/common/app_bar_dialog/app_bar_server_info.dart)

Kiểm chứng ngày 08/12/2026 bằng Flutter widget test cho tài khoản thường, quản trị viên, bố cục máy tính bảng và bảng tài khoản tiếng Việt. Chạy từ `mobile/` bằng `flutter test --no-pub test/gallery/settings_visibility_test.dart test/gallery/server_update_notification_test.dart test/widgets/settings/networking_settings_test.dart`.
