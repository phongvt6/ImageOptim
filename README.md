# ImagoOptim PVT

**ImagoOptim PVT** là bản chỉnh sửa của [ImageOptim](https://github.com/ImageOptim/ImageOptim) do Phong Vt thực hiện. So với bản gốc: chạy nhanh hơn nhiều với lô ảnh lớn (mặc định mức Normal), dùng các công cụ nén mới hơn, có tên và mã định danh riêng để không lẫn với app gốc, và không tự cập nhật từ máy chủ của app gốc. Code mới nằm ở nhánh `chay-song-song`. Chi tiết từng thay đổi: [CHANGELOG.md](CHANGELOG.md), trong app thì xem ở menu Help → What’s New.

*ImagoOptim PVT is a modified version of ImageOptim by Phong Vt. It is not made or supported by the original author.*

---

# ImageOptim

[ImageOptim](https://imageoptim.com) is a GUI for lossless image optimization tools: Zopfli, PNGOUT, [OxiPNG](https://lib.rs/crates/oxipng), AdvPNG, PNGCrush, [JPEGOptim](https://github.com/tjko/jpegoptim), Jpegtran, [Guetzli](https://github.com/google/guetzli), [Gifsicle](https://kornel.ski/lossygif), [SVGO](https://github.com/svg/svgo), [svgcleaner](https://github.com/RazrFalcon/svgcleaner) and [MozJPEG](https://github.com/mozilla/mozjpeg).

## Building

Requires:

* Xcode
* [Rust](https://rust-lang.org/) installed via [rustup](https://www.rustup.rs/) (not Homebrew).

```sh
git clone --recursive https://imageoptim.com ImageOptim
cd ImageOptim
```

To get started, open `imageoptim/ImageOptim.xcodeproj`. It will automatically download and build all subprojects when run in Xcode.

In case of build errors, these sometimes help:

```sh
git submodule update --init
```

```sh
cd gifsicle # or pngquant
make clean
make
```
