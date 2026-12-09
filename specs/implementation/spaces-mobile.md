# Tab Spaces trên mobile

## Yêu cầu và tích hợp

Tab Không gian hiển thị các thẻ ảnh trên điện thoại và mở trang tạo Không gian cho cá nhân hoặc tổ chức.

- Trong [trang Spaces kế thừa từ Gallery](../../mobile/lib/pages/library/spaces/spaces.page.dart), hai thẻ cùng hàng dùng chiều cao của thẻ cao nhất. Ảnh bìa vẫn vuông và phần tên, hoạt động mới, số ảnh và thành viên quyết định chiều cao hàng. Bộ đếm và nút sắp xếp có thể xuống hàng.
- Trong [nút sắp xếp dùng chung](../../mobile/lib/widgets/common/collection_sort_button.dart), nhãn nhận trực tiếp giới hạn chiều rộng của hàng chứa nó để có thể xuống dòng.
- [Thẻ Space kế thừa từ Gallery](../../mobile/lib/widgets/spaces/space_card.dart) hiển thị số ảnh mới khi API bỏ qua tên người đóng góp.
- Nút **+** và nút tạo khi danh sách trống mở cùng một trang toàn màn hình trượt từ phải sang. Trang dùng thanh điều hướng, kiểu ô nhập, màu và ô tìm kiếm hiện có của app. Nút **Tạo** nằm ở góc trên để vẫn dùng được khi bàn phím mở. [Trang tạo Không gian của SNPhotos](../../mobile/lib/gallery/spaces/create_space_page.dart)
- Bên dưới tên và mô tả là phần **Không gian thuộc về**. Mặc định là cá nhân. Người dùng có thể tìm tổ chức đang hoạt động theo tên, có hoặc không có dấu, rồi chọn. Trang đánh dấu tổ chức đã chọn và hiển thị ghi chú về quyền của chủ tổ chức.
- Nút **Tạo** yêu cầu tên có ký tự ngoài khoảng trắng và nơi sở hữu hợp lệ. Quay lại sẽ hủy. Khi xác nhận, app gửi tên, mô tả và ID tổ chức đã chọn qua API hiện có rồi tải lại danh sách. Người dùng vẫn tạo được Không gian cá nhân khi danh sách tổ chức đang tải hoặc có lỗi.

## Sử dụng và kiểm thử

Thay đổi áp dụng tự động. Mở tab **Spaces**, bấm dấu **+**, nhập tên và mô tả tùy chọn, rồi bấm **Tạo**. Không cần migration hay cấu hình.

Từ thư mục `mobile/`, chạy `flutter test test/presentation/pages/spaces_page_test.dart test/widgets/spaces/space_card_test.dart test/widgets/common/collection_sort_button_test.dart`. Dùng `flutter build apk --debug` để đóng gói APK.

Đã tái hiện lỗi tràn ở chiều rộng 320 px với cỡ chữ 130%. Sau khi sửa, cả 21 Flutter test đạt, gồm hàng hai thẻ, hàng cuối có một thẻ, hủy hộp thoại trống, tên toàn khoảng trắng và gửi tên hợp lệ qua API giả lập. Chưa kiểm thử trên thiết bị thật hoặc với máy chủ thật.

Khi cập nhật upstream, kiểm tra lại chiều cao hàng khi thẻ có tên hai dòng, cả hai nút mở trang tạo và thao tác quay lại trên iOS.

Ngày 09/12/2026, Flutter widget test đã kiểm tra hướng trượt, thứ tự các trường và nút **Tạo** trên màn hình tiếng Việt 320 × 640 dp, cỡ chữ 130%, với bàn phím chiếm 280 dp. Ca tìm tổ chức dùng hơn 40 mục, tìm “Sông Ngọc” bằng “SONG NGOC” và kiểm tra ID gửi đi. Chạy lại từ `mobile/` bằng `flutter test --no-pub test/gallery/company_space_controls_test.dart test/presentation/pages/spaces_page_test.dart`.
