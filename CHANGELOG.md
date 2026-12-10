<!--
App hiển thị chính file này trong menu Help → What's New. Thêm bản mới lên trên cùng,
rồi tăng PVTVersion trong imageoptim/Info.plist cho khớp.
App chỉ hiểu: tiêu đề (#, ##, ###), gạch đầu dòng (- ), **đậm**, `mã`, [chữ](link).
-->

# Có gì mới trong ImagoOptim PVT

ImagoOptim PVT là bản chỉnh sửa của ImageOptim 1.9.3 do Phong Vt thực hiện. Bản mới nhất nằm trên cùng. Mã nguồn: [github.com/phongvt6/ImageOptim](https://github.com/phongvt6/ImageOptim), nhánh `chay-song-song`.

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
