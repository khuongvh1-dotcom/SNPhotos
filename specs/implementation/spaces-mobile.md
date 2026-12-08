# Tab Spaces trên mobile

## Yêu cầu và tích hợp

Sửa lỗi tràn dưới của thẻ Space trên màn hình hẹp và lỗi khi đóng hộp thoại tạo Space mà chưa nhập gì.

- Trong [trang Spaces kế thừa từ Gallery](../../mobile/lib/pages/library/spaces/spaces.page.dart), hai thẻ cùng hàng dùng chiều cao của thẻ cao nhất. Ảnh bìa vẫn vuông và phần tên, hoạt động mới, số ảnh và thành viên quyết định chiều cao hàng. Bộ đếm và nút sắp xếp có thể xuống hàng.
- Trong [nút sắp xếp dùng chung](../../mobile/lib/widgets/common/collection_sort_button.dart), nhãn nhận trực tiếp giới hạn chiều rộng của hàng chứa nó để có thể xuống dòng.
- [Thẻ Space kế thừa từ Gallery](../../mobile/lib/widgets/spaces/space_card.dart) hiển thị số ảnh mới khi API bỏ qua tên người đóng góp.
- Từ nút **+** của tab **Không gian**, hộp thoại dành lề ngang 20 dp trên điện thoại và giới hạn chiều rộng ở 440 dp. Ô tên, nơi sở hữu và mô tả cách nhau 16 dp. Khi chọn tổ chức, ghi chú quyền xem và chia sẻ nằm ngay dưới ô chọn. Nội dung cuộn phía trên hàng nút **Hủy** và **Tạo** khi bàn phím mở. [CreateSpaceDialog của SNPhotos](../../mobile/lib/gallery/spaces/create_space_dialog.dart)
- Nút **Tạo** yêu cầu tên có ký tự ngoài khoảng trắng và nơi sở hữu hợp lệ. **Hủy**, nút quay lại hoặc chạm ngoài hộp thoại đóng form mà không gọi API. Form hợp lệ gọi API tạo Space hiện có và tải lại danh sách.

## Sử dụng và kiểm thử

Thay đổi áp dụng tự động. Mở tab **Spaces**, bấm dấu **+**, nhập tên và mô tả tùy chọn, rồi bấm **Tạo**. Không cần migration hay cấu hình.

Từ thư mục `mobile/`, chạy `flutter test test/presentation/pages/spaces_page_test.dart test/widgets/spaces/space_card_test.dart test/widgets/common/collection_sort_button_test.dart`. Dùng `flutter build apk --debug` để đóng gói APK.

Đã tái hiện lỗi tràn ở chiều rộng 320 px với cỡ chữ 130%. Sau khi sửa, cả 21 Flutter test đạt, gồm hàng hai thẻ, hàng cuối có một thẻ, hủy hộp thoại trống, tên toàn khoảng trắng và gửi tên hợp lệ qua API giả lập. Chưa kiểm thử trên thiết bị thật hoặc với máy chủ thật.

Khi cập nhật upstream, kiểm tra lại chiều cao hàng khi thẻ có tên hai dòng và hoạt động mới. Giữ vòng đời của trạng thái form trong hộp thoại và xác minh việc hủy vẫn không gọi API.

Ngày 08/12/2026, widget test tiếng Việt đã kiểm tra khoảng cách giữa cả ba trường trên màn hình 320 × 640 dp, cỡ chữ 130%, với bàn phím chiếm 280 dp. Test cuộn đến ô mô tả và xác nhận nút **Tạo** vẫn bấm được phía trên bàn phím. Để chạy lại từ `mobile/`, dùng `flutter test --no-pub test/gallery/company_space_controls_test.dart test/presentation/pages/spaces_page_test.dart`.
