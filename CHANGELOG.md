<!--
App hiển thị chính file này trong menu Help → What's New. Thêm bản mới lên trên cùng,
rồi tăng PVTVersion trong imageoptim/Info.plist cho khớp.
App chỉ hiểu: tiêu đề (#, ##, ###), gạch đầu dòng (- ), **đậm**, `mã`, [chữ](link).
-->

# Có gì mới trong ImagoOptim PVT

ImagoOptim PVT là bản chỉnh sửa của ImageOptim 1.9.3 do Phong Vt thực hiện. Bản mới nhất nằm trên cùng. Mã nguồn: [github.com/phongvt6/ImageOptim](https://github.com/phongvt6/ImageOptim), nhánh `chay-song-song`.

## PVT 1.2 — 10/12/2026

### Biết đã nén được bao nhiêu phần trăm

- Đầu dòng trạng thái giờ hiện tiến độ, ví dụ `1.234 of 30.000 files done (4%)`. Phần trăm làm tròn xuống, nên chỉ hiện 100% khi mọi ảnh đều xong.
- Khi app còn đang quét thư mục, tổng số ảnh có thêm dấu `+` và dòng chữ "still scanning folders", vì tổng vẫn đang tăng.
- Bấm Clear Completed giữa chừng không làm mất số liệu: ảnh đã bỏ khỏi danh sách vẫn được tính vào tiến độ và vào dung lượng đã tiết kiệm.
- Số liệu tính theo từng lượt. Thả thêm thư mục khi lượt trước còn chạy thì được cộng dồn vào lượt đó. Thả khi mọi ảnh đã xong thì lô mới được đếm lại từ đầu.
- Cửa sổ hẹp thì dòng trạng thái bị cắt bớt; di chuột lên để xem đủ.

### Không bị chậm khi cửa sổ bị che

- Trước đây, khi cửa sổ app nằm sau cửa sổ khác, macOS cho app "ngủ" (App Nap): ảnh nén chậm hẳn đi, danh sách và dòng trạng thái ngừng cập nhật. Giờ trong lúc nén, app báo cho macOS biết là đang làm việc. Thử một lần 300 ảnh với cửa sổ bị che: 7 giây trước đây, còn 2 giây.
- Trong lúc nén, Mac cũng không tự ngủ giữa chừng một lô lớn; màn hình vẫn tắt bình thường. Nén xong thì Mac lại ngủ như thường.

## PVT 1.1 — 10/12/2026

### Thả thư mục lớn vào không còn bị treo

- Sửa lỗi có từ app gốc làm app đơ khi thả thư mục có hàng nghìn ảnh. Khi bật nén giảm chất lượng, cứ mỗi ảnh app lại ghi một cài đặt, và mỗi lần ghi kéo theo 14 lần đồng bộ cài đặt ngay trên luồng giao diện: 30.000 ảnh là khoảng 420.000 lần. Giờ app chỉ ghi khi giá trị thật sự thay đổi.
- Thử với 2.000 folder, mỗi folder 15 ảnh: trước đây giao diện bận 100% suốt thời gian chạy, giờ hơn 90% thời gian là rảnh. App nén được 6.000–8.000 ảnh nhỏ mỗi phút.
- Lô nhỏ cũng nhanh hơn chút: 400 ảnh mất 13,5 giây thay vì 15 giây.

### Nén lần lượt từng folder

- App quét thư mục theo thứ tự tên như Finder (album2 trước album10): ảnh trong một folder trước, rồi tới các folder con. Với lô lớn, ảnh được nén đúng thứ tự đã quét, nên các folder xong lần lượt từng cái. Dừng giữa chừng thì các folder đầu đã xong trọn vẹn.
- Danh sách hiện kèm tên folder: `album0001/IMG_0001.jpg` thay vì chỉ `IMG_0001.jpg`.
- Ảnh nén xong được ghi ra đĩa ngay, không phải chờ app kiểm tra hết các ảnh còn lại.

### Nút xoá ảnh đã xong

- Thêm nút **Clear Completed** cạnh nút Again: bỏ các ảnh đã nén xong khỏi danh sách cho gọn, còn file ảnh thì giữ nguyên. Trước đây lệnh này bị giấu trong menu Edit, phải giữ phím Option mới thấy.

### An toàn hơn khi thoát giữa chừng

- Lúc ghi đè một ảnh, app tạm đổi tên ảnh gốc thành file ẩn `.TÊN~imageoptim` trong chớp mắt. Nếu app bị tắt đúng lúc đó, ảnh biến mất khỏi chỗ cũ (dù vẫn còn trong file ẩn). Giờ khi thoát, app chờ các ảnh đang ghi dở ghi xong. Nếu lần trước app bị tắt ngang (treo máy, mất điện), lần quét sau sẽ tự trả file ẩn về đúng tên.
- Thoát app khi danh sách có hàng chục nghìn ảnh mất 1–2 giây thay vì khoảng 9 giây.

## PVT 1.0 — 10/12/2026

### Nhanh hơn nhiều khi nén cả loạt ảnh

- Mức nén mặc định là **Normal** thay vì Extra. Nén 400 ảnh (200 PNG, 200 JPEG) trên máy 20 nhân mất **8,2 giây thay vì 81–86 giây**, ảnh ra chỉ lớn hơn 0,5%.
- Dưới mức Extra, app bỏ qua Zopfli và PNGOUT khi đã bật OxiPNG. Hai công cụ này mỗi lần chỉ dùng một nhân, chậm hơn OxiPNG 10–40 lần mà thường chỉ bớt thêm chưa tới 1%. Mức Extra và Insane vẫn chạy đủ mọi công cụ như trước.
- Bỏ phần ghi nhật ký gỡ lỗi: bản gốc ghi khoảng 470 dòng cho mỗi ảnh.
- Chỉ cảnh báo về Dropbox khi file thật sự nằm trong thư mục Dropbox.

### Công cụ nén mới hơn

- **OxiPNG** 9.0.0 → 10.2.1: nhanh hơn, file nhỏ hơn. Ảnh ra giống hệt ảnh vào từng điểm ảnh.
- **pngquant** 3.0.4 với libimagequant 4.4: bảng màu đẹp hơn khi nén giảm chất lượng.
- **jpegoptim** 1.4.4 → 1.5.7: sửa nhiều lỗi treo và lỗi bộ nhớ.
- **SVGO** 1.3 → 4.1: vẫn chạy đúng các bước tối ưu như bản cũ. SVG có CSS viết sai thì app bỏ riêng bước nén CSS, không báo lỗi cả file.
- **Gifsicle** giữ bản cũ (giflossy): bản 1.99 mới hơn cho GIF nén giảm chất lượng lớn hơn khoảng 29% và chậm gấp đôi.
- Kết quả trên 400 ảnh: mức Normal cho file nhỏ hơn 1,6% mà không chậm hơn; mức Extra nhỏ hơn 1,5% và nhanh hơn (193 → 177 giây).

### Tên riêng, không lẫn với app gốc

- Đổi tên thành **ImagoOptim PVT**. Icon có thêm nhãn đỏ "PVT".
- Có mã định danh riêng (`io.github.phongvt6.ImagoOptimPVT`): cài đặt và bộ nhớ đệm tách khỏi ImageOptim gốc, cài cả hai cùng lúc cũng không sao.
- Tắt tự cập nhật từ máy chủ của app gốc và bỏ mục "Check for Updates…", để bản gốc không ghi đè lên bản này.
- Hộp About và trang GitHub ghi rõ đây là bản chỉnh sửa.
- Thêm mục **What's New** trong menu Help để xem trang này.
