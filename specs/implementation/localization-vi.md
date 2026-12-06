# Tiếng Việt trên SNPhotos

Bản đang phát triển dùng 4.214 khóa giao diện. Bản staging r6 kế thừa Gallery v5.11.1 và dùng 4.183 khóa. Cả hai có đủ bản dịch tiếng Việt cho mọi khóa tiếng Anh. Đợt rà soát bổ sung 1.291 khóa từng thiếu, chuẩn hóa thuật ngữ và chuyển các nhãn viết trực tiếp trong mã sang bộ bản dịch.

## Vị trí và cách kiểm tra

- Bản dịch dùng chung nằm trong `i18n/gallery/vi.json`. Các khóa ghi đè của fork được đăng ký trong `i18n/gallery/overrides.txt`. Bản dịch thương hiệu ở `branding/i18n/overrides-vi.json`. Giữ giá trị tiếng Anh và tham số ICU khi đồng bộ upstream. Nếu tiếng Anh gốc đổi, kiểm tra lại nội dung rồi cập nhật dấu kiểm trong danh sách ghi đè.
- Web dùng bộ bản dịch đã hợp nhất cho không gian, chia sẻ, tìm kiếm, bộ lọc, bản đồ, ngày giờ, trợ năng và quản trị. Thư thử SMTP lấy ngôn ngữ của giao diện quản trị. Thư mời và thư báo duyệt của không gian dùng tiếng Việt. Thư chào mừng tài khoản và thông báo album dùng mẫu thư hiện có của máy chủ. Máy chủ chưa lưu ngôn ngữ riêng của người nhận cho hai loại thư này.
- Flutter dùng cùng bộ khóa giao diện. Android dùng thêm tài nguyên tiếng Việt cho thông báo và tiện ích. iOS dùng danh mục chuỗi cho tiện ích và mô tả quyền truy cập. Bản phát hành lên VPS gồm web và máy chủ. Cần phát hành gói ứng dụng để cập nhật phần giao diện gốc trên điện thoại.
- Từ gốc repository chạy `node i18n/gallery/merge.mjs --check`, `node i18n/gallery/merge.mjs` và `node --test i18n/gallery/merge.test.mjs`. Từ `web/` chạy `pnpm exec vitest run src/lib/i18n-vi.gallery.spec.ts`. Khi thêm chuỗi có tham số, kiểm tra cách định dạng ICU và tên tham số ở cả hai ngôn ngữ.

## Kiểm chứng staging ngày 04/12/2026

Bản `snphotos-stage-vi-20261204-r6` hoạt động từ 20 giờ 37 phút giờ Việt Nam. Mã phiên bản lấy tại [điểm kiểm tra phiên bản](https://staging.snphotos.songngocict.com/_app/version.json). Mã nguồn tương ứng và hướng dẫn dựng lại nằm trong [gói mã nguồn r6](https://staging.snphotos.songngocict.com/source/snphotos-stage-vi-20261204-r6.tar.gz).

- Kiểm tra được cú pháp ICU và tham số của toàn bộ khóa tiếng Việt ở cả hai bản. Bản staging biên dịch thành công, Svelte và TypeScript không báo lỗi. 704 kiểm thử máy chủ, 9 kiểm thử tích hợp PostgreSQL và 2 kịch bản trình duyệt của luồng liên kết và duyệt đạt trên mã dùng để đóng gói.
- Trước khi chuyển phiên bản, đã sao lưu PostgreSQL trên VPS và thử khôi phục sang cơ sở dữ liệu tạm. Đã chạy hai migration về loại liên kết và lời mời qua email, thử cả quy trình chấp nhận lời mời và hoàn tác trên bản sao. Sau triển khai, máy chủ báo khỏe, sổ migration có 95 mục Gallery và 104 mục upstream. Nội dung gói mã nguồn tải từ dịch vụ khớp SHA-256 của bản đóng gói.
- 25 kiểm thử về bản dịch và danh sách hoạt động đã đạt trên mã staging. Đã dùng hai tài khoản thử qua HTTPS để kiểm tra nhãn tiếng Việt, xác nhận tạm khóa, số yêu cầu trên tab, duyệt tại từng dòng và lọc lượt mở liên kết. Chi tiết gỡ thành viên hiện đúng tên và email. Người mở liên kết công khai đã đăng nhập được cấp ngay quyền Thêm. Đã dọn không gian và hai tài khoản thử sau khi kiểm tra.
- Có thể thử chia sẻ và duyệt ở [Không gian](https://staging.snphotos.songngocict.com/spaces). Để thử gửi thư thật, quản trị viên cần bật SMTP, đặt địa chỉ máy chủ công khai và bật **Mời thành viên không gian qua email** cho luồng mời đích danh.
- Bản sao cơ sở dữ liệu và cấu hình Compose trước cập nhật nằm trong thư mục phát hành riêng trên VPS. Khi cần quay lại ứng dụng r5 với hai migration tương thích, dùng `bash /srv/snphotos/staging/releases/snphotos-stage-vi-20261204-r6/rollback.sh`.
