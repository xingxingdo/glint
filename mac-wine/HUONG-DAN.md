# Glint Mac 1.0.6 cho Apple Silicon

[Xem hướng dẫn thiết lập](SETUP.md) trước khi mở **Glint Mac.app**. Bản tải xuống cần Wine, Rosetta, DXVK và DWriteCore. Bản này được ký cục bộ, chưa có công chứng của Apple. Nếu đã cài 1.0.4 hoặc 1.0.5, dùng mục cập nhật trong hướng dẫn để giữ hồ sơ cũ. Chỉ mở một phiên bản mỗi lần.

## Phím tắt và cập nhật

Glint chỉ đăng ký phím tắt khi cửa sổ đang hoạt động. Nếu menu Glint ⌘ có dấu ⚠, rê chuột lên biểu tượng để xem phím nào đang bị chiếm. Có thể đổi phím trong mục **Sửa phím tắt** rồi chọn **Tải lại phím tắt**. Cấu hình cũ vẫn được giữ khi cập nhật.

Khi macOS cho phép gửi phím và xác định được cửa sổ Glint, ứng dụng chuyển trực tiếp các lệnh dùng Control như mở tab và di chuyển giữa hai khung. Trong các trường hợp khác, ứng dụng dùng trình hỗ trợ Wine. Nếu bạn chuyển sang ứng dụng khác giữa chừng, Glint có thể hủy lệnh. Hãy kiểm tra cả hai khung trước khi thử lại.

Trong phần About, kiểm tra phiên bản Mac. Cài bản cập nhật từ gói Glint Mac tương ứng. Gói Glint Windows không chứa các thành phần hỗ trợ Mac.

## Kéo tệp ra ngoài

Chọn một hoặc nhiều tệp hay thư mục trên máy. Nhấn giữ ngay trên mục đã chọn, kéo sang Finder hoặc vùng nhận tệp của ứng dụng khác rồi thả. Glint gửi đường dẫn tệp cho ứng dụng đích. Khi thả vào Finder, bản gốc được giữ lại. Nhấn Esc trước khi thả để hủy. Ứng dụng đích có thể từ chối định dạng mà nó không hỗ trợ.

Kéo giữa hai khung Glint để sao chép. Dùng **⌘M** khi muốn di chuyển sang khung bên kia. Thao tác kéo không thay đổi nội dung clipboard.

## Kéo để đổi kích thước

- Kéo ở góc dưới bên phải để thay đổi cả chiều rộng và chiều cao. Vùng này đã rộng gấp đôi bản trước.
- Để dễ nắm hơn, giữ **⌥ Option trái trước khi đưa chuột tới gần viền**, nhấn giữ chuột rồi kéo. Nhả chuột trước khi nhả Option. Cách này hữu ích nhất bên phải, nơi cần chừa chỗ cho thanh cuộn. Khi muốn cuộn hoặc bấm nút cửa sổ, hãy thả Option.
- Nếu đang phóng to, nhấp đúp vùng trống trên thanh tiêu đề để khôi phục rồi kéo. Khi phóng to, Glint chừa chỗ cho Dock và thanh menu.
- Chỉ Glint dùng Option trái làm Alt trong Wine. Nếu cần nhập ký tự đặc biệt, dùng Option phải. Hãy giữ bản sao Glint-Keys.json nếu đã chỉnh phím.
- Nếu Glint vẫn đang chạy bản trước, chờ thao tác tệp hoàn tất, nhấn ⌘Q rồi mở lại ứng dụng.

## Ảnh thu nhỏ và video

- Mở thư mục ở chế độ Grid. JPEG, PNG, GIF, HEIC, TIFF và WebP được đọc bằng macOS. Ảnh động dùng một khung hình. Video dùng một khung hình từ FFmpeg. Khi không đọc được nội dung, Glint có thể hiện biểu tượng tệp.
- ZIP có ảnh phù hợp sẽ có ảnh bìa gắn nhãn ZIP. ZIP chỉ chứa tài liệu hiện số tệp. Dấu ? báo không đọc được, dấu … báo đã chạm giới hạn duyệt. Bộ đọc thử tối đa 6 ảnh với tổng dung lượng giải nén 16 MiB trong tối đa 4.096 mục. Tệp mã hóa có thể không có ảnh bìa. Không giải nén ảnh ra thư mục của bạn.
- Chọn một video cục bộ rồi nhấn **Space**. MP4 và MOV tương thích sẽ tự phát trong cửa sổ macOS. Nhấn **Space** hoặc **Esc** để đóng. Có thể dùng điều khiển phát, tua và chỉnh âm lượng trên cửa sổ đó.
- Với MKV, AVI và các định dạng phải dùng **ffplay**, nhấn **Space** để tạm dừng hoặc tiếp tục, nhấn **Esc** hoặc **Q** để đóng. Cửa sổ sẽ đóng khi phát hết. Để dùng ffplay, cài FFmpeg qua Homebrew trên Mac. Cài thêm FFmpeg bên trong Glint cho Windows không thay đổi bộ phát của Mac.
- Nên tải tệp đám mây về máy trước khi xem. Video còn nằm bên trong ZIP và video có mã hóa chưa được kiểm chứng. Trong **Settings → Preview**, bật **Preview pane** và chọn **In the sidebar** hoặc **Beside the files**. Chọn tệp để hiện khung hình đầu rồi bấm **Play**. Khi đổi tệp, trình phát cũ sẽ dừng. Định dạng macOS không đọc được có thể cần tạo bản tạm bằng FFmpeg, tối đa 16 giây xử lý và 128 MiB đầu ra. Nếu vượt giới hạn, hãy dùng Space hoặc ⌘O. Bản gốc được giữ nguyên.

## Điều hướng

Quick access trỏ vào thư mục cá nhân, Desktop, Documents, Downloads, Pictures, Music, Movies, Applications và Volumes. Volumes là nơi macOS gắn ổ đĩa và ảnh đĩa. Tên tài khoản ở cả phần tab và Quick access có nghĩa là tab đang mở trùng với thư mục được ghim.

**This Mac** hiển thị thư mục chuẩn, những mục yêu thích Finder mà macOS trả về dưới dạng thư mục và các vị trí đám mây có sẵn. Các mục ảo như AirDrop và tìm kiếm đã lưu không được sao chép. Mở lại ứng dụng sau khi đổi mục yêu thích. Quick access vẫn dùng danh sách ghim của Glint.

**Locations** dùng tên và dung lượng của ổ Mac và các ổ ngoài đang gắn. Glint bỏ qua ảnh đĩa cài đặt nhận diện được. Chúng vẫn có thể xuất hiện khi mở trực tiếp /Volumes. Glint không tháo ổ đĩa nào.

⌘L cho phép nhập đường dẫn như /Applications hoặc ~/Downloads. Glint vẫn dùng giao diện GPUI gốc qua Wine và Rosetta. Một số lệnh, hộp thoại và nhãn phím gốc có thể còn dùng quy ước Windows.

| Phím | Thao tác |
|---|---|
| ⌘⇧G | Chọn thư mục bằng hộp thoại macOS |
| ⌘⇧H | Mở thư mục cá nhân |
| ⌘⇧D | Bật hoặc tắt hai khung |
| ⌘T và ⌘W | Mở tab mới và đóng tab đang dùng |
| F7 hoặc Fn + F7 | Gom những mục đã chọn vào thư mục mới. Cần chọn mục trong danh sách trước |
| F6 hoặc Tab trong danh sách | Chuyển khung |
| ⌘⌥C | Sao chép sang khung đối diện, giữ nguyên bản gốc |
| ⌘M | Chuyển ngay tệp đã chọn sang khung đối diện |
| Ctrl+M | Chuyển tệp và hỏi trước khi làm |
| Ctrl+Shift+M | So sánh tệp |
| ⌘C và ⌘V | Sao chép và dán tệp qua clipboard Mac |
| ⌘X rồi ⌘V | Cắt rồi dán trong Glint trên cùng ổ |
| ⌘⌫ | Đưa vào Thùng rác macOS |
| ⌘Z và ⌘⇧Z | Hoàn tác và làm lại thao tác được Glint ghi nhận |
| ⌘⇧N | Tạo thư mục trống |
| ⌘⌥R | Đổi tên |
| ⌘⌥P | Bật hoặc tắt khung xem trước |
| ⌘⌥T | Sửa tag chữ trong Glint |
| ⌘⌥1 đến ⌘⌥7 | Gán màu theo thứ tự từ trái sang phải |
| ⌘⌥0 | Gỡ nhãn màu Glint |
| ⌘⇧C | Sao chép đường dẫn Mac |
| ⌘O | Mở một tệp bằng ứng dụng mặc định |
| ⌘⇧R | Hiện mục đã chọn trong Finder |
| ⌘R | Làm mới |
| ⌘Q | Yêu cầu đóng Glint |

Trong menu **Glint ⌘** trên thanh menu Mac, chọn **Sửa phím tắt…**, lưu JSON rồi chọn **Tải lại phím tắt**. Ví dụ, đổi khóa `"cmd+m"` thành `"cmd+shift+j"` và giữ giá trị `"move-other"`. Các nhãn phím trong giao diện Windows gốc không tự đổi theo JSON. ⌘M thay phím thu nhỏ khi Glint đang được chọn.

## Màu và tag

Chọn một hoặc nhiều mục trong danh sách rồi bấm chấm màu ở thanh bên. Bấm lại màu đang dùng để gỡ. Khi không chọn mục nào, bấm màu để tìm kiếm. Giữ Shift khi bấm để tìm ngay cả khi đang chọn tệp.

Glint có một nhãn màu chính cho mỗi mục. Theo thứ tự mặc định, 1 đến 7 là đỏ, cam, vàng, xanh lá, xanh dương, tím và xám. Bảy vị trí này dùng bảng màu của Finder. Glint giữ lại các tag Finder khác. Khi gỡ nhãn Glint, một màu khác có sẵn trong Finder có thể hiện lại. Tag chữ và ghi chú của Glint được lưu riêng. Nếu thay đổi tag trong Finder, làm mới bằng ⌘R hoặc mở lại thư mục.

## Giới hạn khi dùng tệp thật

- Kiểm tra khung đích trước khi dùng **⌘M**. Phím này chỉ chuyển các tệp thường trong thư mục đang mở, không hỏi trước. Khi đổi khung hoặc chọn thư mục, lệnh sẽ dừng. Ctrl+M và tổ hợp khác gán cho move-other vẫn hỏi trước, chỉ chuyển tệp thường và không có hoàn tác trong Glint.
- Khi trùng tên giữa hai thư mục, Glint dừng để tránh ghi đè. Khi sao chép vào chính thư mục nguồn, tên bản mới có thêm “copy”. Nếu gặp lỗi giữa chừng, các mục đã hoàn tất vẫn ở đích. Sau lỗi, hãy kiểm tra cả hai thư mục trước khi thử lại.
- Chỉ di chuyển trên cùng ổ. Nếu đổi ứng dụng ngay lúc nhấn phím hoặc vẫn giữ phím bổ trợ quá lâu, một lệnh có thể bị từ chối. Chọn lại khung và kiểm tra nội dung trước khi thử lại. Với ổ khác, hãy sao chép rồi kiểm tra bản sao. Tránh chế độ hàng đợi Windows và lệnh xóa vĩnh viễn. Nếu macOS từ chối đưa vào Thùng rác, Glint sẽ báo lỗi. Có thể dùng Finder để kiểm tra Thùng rác.
- Chưa kiểm chứng toàn bộ thao tác trên ổ mạng, dữ liệu đám mây chưa tải, tệp trong kho nén hoặc ổ không hỗ trợ thuộc tính mở rộng. Những nơi này có thể không lưu được màu.
- Khởi động có thể chậm. Bảng lệnh Ctrl+K và lúc đóng cửa sổ từng có hiện tượng không phản hồi. Menu Thoát Glint dùng yêu cầu đóng chuẩn. Các tính năng Windows như Jump List, cử chỉ đa điểm, trình xem trước Windows và tự cập nhật không được bảo đảm.
