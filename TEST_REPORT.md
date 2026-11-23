# Kết quả kiểm thử HS Locked

Kiểm thử trên MacBook Pro M1 Max, macOS 15.8.1 (24H32), ngày 23/11/2026. Bộ test chạy trên Swift 6.1.2. Phép thử giao diện dùng bản ký ad-hoc với bundle ID, mục Keychain và mật khẩu thử riêng. Không sửa tùy chọn hệ thống hay composition Arena.

## Tự động

| Kiểm tra | Kết quả |
| --- | --- |
| Build, ký và kiểm tra chữ ký | `./build.sh` hoàn thành và `codesign --verify --strict` thành công |
| Băm mật khẩu | Vector PBKDF2-SHA256, salt ngẫu nhiên, đúng/sai, so sánh đủ byte, bản ghi hỏng |
| Giới hạn số lần nhập | 30 giây sau 5 lần sai, cho nhập lại rồi áp dụng tiếp cho nhóm 5 lần |
| Màn hình | Thiếu màn hình điều khiển, một màn hình chưa cho phép, LED trùng/mơ hồ, phản chiếu, ID bị tái sử dụng và thay đổi cấu hình mô phỏng |
| Cấu hình | Đọc/lưu các tùy chọn, blur và Touch ID mặc định tắt, độ tối mặc định 85% |

Lệnh chạy là `swift test --disable-xctest`. Tổng cộng **9 test**. Trình biên dịch cảnh báo hai hàm quản lý tương tác của login Keychain là API cũ. ShowLock dùng chúng để tránh hộp thoại cấp quyền giữa thao tác khóa với bản ký ad-hoc.

## Kiểm thử giao diện và đầu ra

| Hạng mục | Quan sát được |
| --- | --- |
| Hai màn hình | Lớp phủ có đúng khung màn hình tích hợp. Cửa sổ toàn màn hình của Arena tiếp tục nằm trên đầu ra 2560 × 1600. Hai ảnh chụp liên tiếp trong lúc khóa cho thấy nội dung đầu ra thay đổi. Cửa sổ hoạt hình thử cũng tiếp tục render trên màn hình thứ hai, nhưng nằm dưới cửa sổ Arena toàn màn hình. |
| Focus và kiosk | ShowLock ở foreground, cửa sổ phủ là cửa sổ nhận focus. Giá trị kiosk đang áp dụng là `506`, với đủ bảy tùy chọn yêu cầu. Activation policy giữ nguyên `accessory` trên máy thử. Hai power assertion xuất hiện khi khóa. Yêu cầu kết thúc tiến trình thông thường bị từ chối. |
| Phím và chuột | Trước khi khóa, Output Probe nhận một phím số và một click. Dưới lớp phủ, bộ đếm giữ nguyên khi gửi phím số, Space, Enter, Delete, mũi tên, Cmd+Q, Cmd+W, Cmd+Tab, Cmd+Opt+Esc và cuộn qua Quartz. Gửi Cmd+Space trong lượt thử vẫn giữ focus và không mở cửa sổ tìm kiếm Spotlight. Click mô phỏng trên lớp phủ hiện ô nhập ShowLock. |
| Hiệu năng | Output Probe phía dưới lớp phủ vẫn báo khoảng 60 lượt vẽ/giây và `occluded=false` ở cả hai lượt. Năm mẫu CPU ShowLock cách nhau một giây nằm trong khoảng 0,0–0,1% khi blur tắt và 0,0% khi blur bật. Đây là CPU của tiến trình ShowLock, không bao gồm GPU, WindowServer hoặc phép đo FPS chính xác của Arena. Việc tổng hợp blur có thể sử dụng GPU của WindowServer. |
| Touch ID | Hộp thoại thật của macOS nằm trên lớp phủ (mức cửa sổ 1000 so với 26). Kiosk giữ nguyên khi hiện hộp thoại. Bấm **Dùng mật khẩu ShowLock** đóng hộp thoại và trả focus về ô nhập riêng của ShowLock. Đã xác nhận nút xuất hiện khi máy có Touch ID khả dụng. |
| Mật khẩu | Đặt mật khẩu trong giao diện và xác nhận mục Keychain được tạo. Sau khi ký lại bản thử, lệnh khóa báo cần cấp quyền Keychain và vẫn để máy mở khóa. Sau 5 lần sai, hộp nhập báo chờ 30 giây, từ chối mật khẩu đúng trong thời gian chờ và mở khóa khi nhập lại sau đó. Kiosk và power assertion được gỡ. |
| Phím tắt / từ chối | **⌃⌥⌘L** khóa từ foreground của Output Probe. Một màn hình chưa cho phép hiện thông báo từ chối. Xung đột với dấu LED được kiểm bằng dữ liệu màn hình mô phỏng. |
| Đổi cấu hình | Trong một lượt đang khóa, macOS xuất hiện thêm đầu ra 2560 × 1600 và lớp phủ vẫn ở màn hình tích hợp. Unit test mô phỏng cả rút màn hình, cắm màn hình mới và tái sử dụng ID. Chưa rút/cắm dây LED vật lý hoặc đo khung hình chuyển tiếp khi WindowServer đổi bố cục. |
| Buộc dừng | Gửi `SIGKILL` cho bản thử khi đang khóa. Lớp phủ, kiosk và assertion biến mất. Dock trở lại, con trỏ đổi vị trí được và Output Probe trở lại foreground. Mở ShowLock lại thấy menu bar và app ở trạng thái mở khóa. |

Không ghi nhận phím hay thao tác mô phỏng nào lọt vào Output Probe trong lượt đo. Mục dưới đây ghi các thao tác vật lý và phím hệ thống chưa xác minh.

## Thử tay trước show

Dùng composition thử và đúng dây, bộ chuyển đổi, bộ xử lý LED sẽ dùng. Với phép thử gián đoạn phiên, lưu công việc trước.

1. **Đầu ra LED.** Đánh dấu LED, cho Arena xuất hoạt hình, khóa ShowLock. Đứng tại LED để xem có nháy, đứng, hiện lớp phủ hoặc mất khung hình không. Thử cả blur tắt và bật. Nếu chỉ muốn thử cửa sổ hoạt hình, biên dịch bằng `xcrun swiftc -O Support/OutputProbe.swift -o /tmp/ShowLockOutputProbe`, rồi chạy `/tmp/ShowLockOutputProbe 1` từ Terminal. Chọn chỉ số màn hình trong danh sách mà chương trình in. Dừng Arena hoặc dùng màn hình thử riêng nếu cửa sổ đầu ra Arena nằm trên cửa sổ probe.
2. **Thiết bị thật.** Lặp lại phím số, Space, Enter, Delete, các phím Cmd, click và cuộn. Thử thêm Ctrl+Cmd+Q, phím media, trackpad nhiều ngón, Mission Control, đổi Space và Hot Corners. Các phím hệ thống và cử chỉ vật lý này chưa được bấm trên máy thử. Nếu thao tác bật được giao diện macOS hoặc tác động đến show, ghi rõ thao tác và tắt phím tắt/cử chỉ tương ứng trong System Settings trước khi dùng ShowLock.
3. **Touch ID.** Dùng ngón đã đăng ký để xác nhận mở khóa thành công. Kiểm tra **Dùng mật khẩu ShowLock** và một tình huống Touch ID không khả dụng trên thiết bị của bạn. Xác thực vân tay thật và cảm biến bị khóa/gập nắp chưa được thử trực tiếp.
4. **Rút/cắm.** Thử trên hệ thống LED ngoài giờ diễn. Rút/cắm LED, rồi thử riêng tình huống mất màn hình điều khiển. Cửa sổ còn lại chỉ thuộc các màn hình điều khiển an toàn. Đi qua mọi Space bạn dùng để xác nhận lớp phủ ở đúng màn hình.
5. **Tải GPU và đầu ra.** Dùng Instruments hoặc công cụ đo GPU/WindowServer và bộ đếm FPS của Arena để so sánh lúc mở khóa, khóa tắt blur và khóa bật blur. Môi trường Command Line Tools chưa có Instruments để đo riêng phần GPU. Thử một lệnh MIDI và một lệnh OSC hợp lệ của composition để xác nhận hoạt động trên cấu hình sân khấu.
6. **Khôi phục.** Buộc dừng ShowLock trên một composition thử và xác nhận trực quan Dock, con trỏ, phím và chuột trở lại ngay. Phép thử tự động đã kiểm tra việc con trỏ đổi vị trí, chưa quan sát chuyển động của chuột vật lý sau khi dừng.

## Cập nhật 1.1.0

Bộ test có **11 test**. Hai test bổ sung kiểm tra PIN từ 4 chữ số ASCII, giữ số 0 đầu mã và đọc bản ghi mật khẩu cũ để xác thực khi chuyển sang PIN. Trong bản thử ký riêng, giao diện từ chối 3 chữ số, chấp nhận 4 chữ số và mở khóa bằng mã đã đặt. Bấm trái biểu tượng thanh menu vào kiosk, bấm phải mở menu và chọn **Cài đặt** thành công.

## Cập nhật HS Locked 1.2.0

**13 test** đạt, gồm đọc cấu hình cũ, lưu kiểu trình bày mới và tính cỡ ảnh dọc theo cạnh dài. Đã đặt hai dòng chữ qua giao diện, thấy cả hai dòng, ô PIN và logo mặc định trên lớp phủ. Đã chọn tệp ảnh qua hộp thoại macOS, lưu với cỡ Lớn (360 pt) và xác nhận bản sao ảnh được lưu cục bộ.

Khi bật Touch ID và màn hình điều khiển là màn hình chính, hộp thoại tự xuất hiện ngay sau khi bấm khóa và vẫn hiện sau 32 giây. Kiosk vẫn có giá trị 506. Chọn **Dùng mã PIN HS Locked** trả tiêu điểm về ô PIN và PIN thử mở khóa thành công. Chạm ngón thật vẫn cần thử trực tiếp.

## Cập nhật HS Locked 1.2.1

Trên macOS 15.8.1, **13 test** đạt. Vùng Touch ID của Apple tự hiện ở bên phải lớp phủ và hai dòng chữ vẫn hiển thị. Không có cửa sổ xác thực nổi giữa màn hình trong lượt thử. Đã xác nhận có thể mở khóa bằng PIN khi Touch ID đang chờ, hoặc chọn **Dùng PIN** trước rồi nhập. Xác thực bằng ngón tay thật vẫn cần thử trực tiếp.

## Cập nhật HS Locked 1.2.2

**13 test** đạt. Kiểm tra giao diện trên màn hình rộng 2056 pt xác nhận cả hai dòng chữ, ô PIN và logo cùng ở tọa độ x = 1028 pt khi vùng Touch ID hiện và khi chuyển sang PIN. Vùng Touch ID giữ vị trí bên phải ở x = 1942 pt. Đã mở khóa thành công bằng PIN trong bản thử riêng.
