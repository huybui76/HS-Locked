# HS Locked

HS Locked là app menu bar tiếng Việt để răn đe và chống bấm nhầm khi bạn rời bàn điều khiển trong lúc chạy show. App đặt một lớp tối bán trong suốt lên màn hình điều khiển, giữ focus và dùng kiosk của AppKit. Resolume vẫn chạy. HS Locked chỉ xử lý bàn phím và chuột qua AppKit, giữ con trỏ bằng Quartz và để MIDI, OSC đi theo đường riêng của Resolume.

**Đây là khóa chống thao tác nhầm.** Người có quyền truy cập vật lý, nút nguồn hoặc quyền hệ thống vẫn có thể can thiệp. HS Locked **hở khi crash**. Nếu tiến trình chết, hệ thống gỡ lớp phủ và kiosk. Không dùng HS Locked để bảo vệ dữ liệu mật hoặc thay cho khóa phiên macOS.

## Cài từ GitHub Releases

1. Mở [mục Releases](https://github.com/huybui76/HS-Locked/releases) và tải tệp `.dmg` của phiên bản cần cài. Đăng nhập tài khoản GitHub có quyền truy cập repo.
2. Mở tệp `.dmg`, kéo **HS Locked** vào **Applications**, rồi mở app từ **Applications**.
3. Bản phát hành này ký ad-hoc. Nếu macOS chặn ở lần mở đầu, vào **System Settings → Privacy & Security → Open Anyway** sau khi bạn xác nhận đã tải đúng bản từ repo. [Hướng dẫn của Apple](https://support.apple.com/en-us/102445)

Trên máy mới, bấm phải vào biểu tượng HS Locked trên thanh menu để mở **Cài đặt**, đặt PIN và chọn lại màn hình điều khiển cùng đầu ra LED của máy đó.

## Build và mở

Cần macOS 13 trở lên và Xcode hoặc Command Line Tools 16 trở lên để build và chạy bộ test. Gói chạy theo kiến trúc của máy build.

```bash
./build.sh
open "./dist/HS Locked.app" --args --settings
swift test --disable-xctest
```

Script ký ad-hoc mặc định. Để ký bằng chứng chỉ có sẵn, chạy `SHOWLOCK_SIGN_IDENTITY="Developer ID Application: tên chứng chỉ" ./build.sh`. Chạy bản build cục bộ hoặc kéo app vào Applications. Nếu Gatekeeper yêu cầu xác nhận, xem hướng dẫn trong **Privacy & Security**. Ứng dụng chạy ngoài sandbox, không cần quyền Trợ năng, Giám sát đầu vào hay Ghi màn hình. Touch ID dùng vân tay đã đăng ký ở **System Settings → Touch ID & Password**.

Khi nâng cấp từ ShowLock, thoát bản cũ rồi mở **HS Locked.app**. Mã PIN và cấu hình dùng chung ID cũ của app.

Sau khi ký lại bản ad-hoc, Keychain có thể yêu cầu xác nhận quyền đọc mục mật khẩu. Bấm phải vào biểu tượng HS Locked rồi mở **Cài đặt** trước show để xử lý yêu cầu của macOS. Nếu Keychain vẫn không cấp quyền, làm theo phần đặt lại mật khẩu dưới đây. Yêu cầu Keychain xảy ra khi app đang mở khóa.

## Thiết lập và sử dụng

1. Kết nối màn hình LED và chọn chế độ **mở rộng** trong **System Settings → Displays**. Mở **Cài đặt → Màn hình**. Đặt màn hình bàn điều khiển thành **Điều khiển** và mọi đầu ra cần giữ nguyên thành **LED · Không bao giờ phủ**. Kiểm tra ID, tên và kích thước trước khi lưu. HS Locked từ chối nếu nhận diện mơ hồ, chạm màn hình LED hoặc phát hiện phản chiếu.
2. Chỉ đánh dấu **Cho phép phủ khi chỉ có một màn hình** khi màn hình duy nhất là màn hình điều khiển của bạn. Khi rút/cắm màn hình trong lúc khóa, HS Locked giữ các lớp phủ còn hợp lệ. Nếu không còn màn hình điều khiển an toàn, app thoát khóa và báo lý do ở menu bar.
3. Trong **Mã PIN và vân tay**, đặt mã PIN từ 4 chữ số trở lên, nhập lại rồi bấm **Lưu mã PIN**. Chỉ dùng các số từ 0 đến 9. Khi nâng cấp từ bản dùng mật khẩu, nhập mật khẩu hiện tại để chuyển sang PIN trước lần khóa tiếp theo. Khi đổi PIN, nhập PIN hiện tại. Để dùng Touch ID, chọn **Mở bằng vân tay** rồi bấm **Lưu cài đặt**.
4. Trong **Lớp phủ**, nhập chữ vào **Dòng 1** và **Dòng 2**, rồi chọn cỡ chữ ở bên phải mỗi dòng. Dòng 2 có thể để trống. Hình bo góc dưới ô PIN mặc định là logo HS. Bấm **Chọn ảnh…** để dùng ảnh khác, chọn **Nhỏ**, **Vừa**, **Lớn** hoặc **Rất lớn** để chỉnh kích thước. Chọn **Logo HS** để quay lại mặc định hoặc **Ẩn ảnh**. Nền mặc định tối khoảng 85%, blur tắt. Phím tắt mặc định là **⌃⌥⌘L**. Bấm **Lưu cài đặt**.
5. Bấm trái một lần vào biểu tượng HS Locked trên thanh menu để khóa ngay, hoặc nhấn phím tắt. Bấm phải hay giữ Control khi bấm để mở menu **Cài đặt** và **Thoát**. Ô PIN hiện ngay trên màn hình khóa. Gõ mã PIN HS Locked rồi nhấn **Enter**. Cứ 5 lần sai, app khóa ô nhập trong 30 giây. HS Locked giữ số lần thử trong bộ nhớ và không ghi nhật ký.
6. Nếu đã bật **Mở bằng vân tay**, vùng Touch ID ở bên phải tự chờ khi khóa. Chạm ngón đã đăng ký lên cảm biến hoặc gõ PIN ngay trong ô nhập. **Dùng PIN** hoặc **Esc** dừng chờ vân tay và giữ máy ở trạng thái khóa. Nếu cần khởi động lại phiên Touch ID, chọn **Dùng vân tay** bằng **Tab → Space**.

Dữ liệu lưu cục bộ. Keychain lưu salt ngẫu nhiên và kết quả PBKDF2-HMAC-SHA256 với 600.000 vòng, không lưu mã PIN gốc. HS Locked không có tiến trình nền, tự khóa khi mở app, event tap hoặc kết nối mạng.

## Trước show

- Thử ngay với màn hình ngoài, composition, độ phân giải và cách xuất hình sẽ dùng. Để blur tắt nếu chưa đo tải GPU hoặc độ ổn định khung hình. Kiểm tra cả phím tắt và hai cách mở khóa mà bạn định dùng. Kết quả đã đo và các bước còn lại nằm trong [TEST_REPORT.md](TEST_REPORT.md).
- Cử chỉ trackpad nhiều ngón, Hot Corners, một số phím media và phím hệ thống do macOS xử lý có thể đi ngoài luồng đầu vào của app. Tắt cử chỉ **Mission Control**, **App Exposé** và **Swipe between full-screen applications** nếu không dùng tại **System Settings → Trackpad → More Gestures**. Đặt bốn góc thành dấu **–** ở **Desktop & Dock → Hot Corners**. HS Locked không tự sửa các tùy chọn này. [Cài đặt Desktop & Dock](https://support.apple.com/en-gb/guide/mac-help/mchlp1119/mac) · [Hot Corners](https://support.apple.com/en-afri/guide/mac-help/mchlp3000/mac)
- Để giảm nguy cơ sao chép, giữ trên máy diễn chỉ các composition và media cần dùng. Trong **Privacy & Security → Accessories**, chọn **Ask for New Accessories** và bật **FileVault** để bảo vệ ổ đĩa khi máy tắt. Trong Finder → **AirDrop**, đặt người có thể tìm thấy máy thành **No One**. Trong **System Settings → General → Sharing**, tắt **File Sharing** nếu không cần. [Phụ kiện USB và Thunderbolt](https://support.apple.com/en-gw/102282) · [FileVault](https://support.apple.com/en-bw/guide/mac-help/mchl211c911f/mac) · [AirDrop](https://support.apple.com/en-euro/guide/personal-safety/ips7d84d2cdc/web) · [File Sharing](https://support.apple.com/en-euro/guide/mac-help/mh17131/mac)

## Khôi phục khi quên mã PIN

Nếu Touch ID có sẵn, dùng vân tay để tiếp tục vận hành show. Nếu mắc kẹt, khởi động lại máy khi việc đó an toàn cho show. Nút nguồn và khởi động lại cưỡng bức vẫn hoạt động và sẽ ngắt trình diễn. HS Locked luôn khởi chạy ở trạng thái mở khóa.

Để đặt lại mã PIN khi đã mở khóa, bấm phải vào biểu tượng HS Locked rồi chọn **Thoát**, mở **Keychain Access**, tìm mục **`vn.showlock.ShowLock.password`** với account **`unlock-password`** trong keychain **login**. Xóa đúng mục này rồi mở HS Locked và đặt mã PIN mới. Thao tác xóa có thể cần xác nhận của macOS. Các mục Keychain khác không cần thay đổi.
