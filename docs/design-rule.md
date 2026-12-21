# Design Rules & UI/UX Guidelines – Smart Study Mobile

Tài liệu quy chuẩn thiết kế cho ứng dụng **Smart Study** (Flutter + Material 3), được tổng hợp từ **bộ 9 màn hình thiết kế chuẩn** ([ui-design.md](./ui-design.md)) kết hợp chuẩn **UI/UX Pro Max** cho Mobile App & Flutter.

> **Mục tiêu cốt lõi**: **Đẹp gọn** (Clean Academic Material 3) · **Hiệu quả** (tối đa 1–2 chạm tới hành động học tập) · **Dễ dùng 1 tay** (vùng ngón cái, touch target tối thiểu `48×48` logical pixels).

---

## 1. Triết Lý Thiết Kế (Visual Direction)
- **Phong cách**: **Clean Academic Material 3** (nền sáng dịu, thẻ trắng nổi nhẹ bằng khoảng trắng và viền mảnh thay vì đổ bóng nặng).
- **Nguyên tắc 1 ý chính / 1 thẻ (One Key Message per Card)**: Mỗi card chỉ phục vụ 1 mục tiêu rõ ràng (tiến độ 7 ngày gần nhất, 1 môn học, 1 tài liệu, 1 câu hỏi quiz, 1 thẻ flashcard) để tránh quá tải nhận thức khi học.
- **Tập trung vào nội dung (Content-First)**: Ưu tiên độ dễ đọc cho văn bản tiếng Việt, trích dẫn nguồn trang và đoạn code trong PDF Reader.

---

## 2. Hệ Thống Design Tokens (`lib/core/designsystem`)

> **Quy tắc bắt buộc**: Mọi màu sắc, cỡ chữ, bo góc, khoảng cách phải đi qua `SmartStudyTheme` (Material 3 Tokens / `ThemeExtension`). **Cấm hardcode mã màu hex hay kích thước tùy tiện trong các màn hình `lib/features/`.**

### 2.1. Bảng Màu (Color Tokens)

| Vai trò (Token) | Light Mode | Dark Mode | Ứng dụng trên 9 màn hình |
| :--- | :---: | :---: | :--- |
| `primary` | `#0B63CE` | `#60A5FA` | Nút CTA chính, tab đang chọn, bong bóng chat user, tiến độ chính |
| `onPrimary` | `#FFFFFF` | `#082040` | Chữ/icon trên nền `primary` |
| `primaryContainer` | `#E8F1FD` | `#16325C` | Thẻ Citation trong AI Gia sư, banner AI Gia sư, đáp án Quiz đang chọn |
| `background` | `#F7F9FC` | `#0F172A` | Nền tổng thể toàn ứng dụng |
| `surface` (Card) | `#FFFFFF` | `#1E293B` | Thẻ môn học, thẻ tài liệu, thẻ flashcard, khung cài đặt |
| `textPrimary` | `#0F172A` | `#F8FAFC` | Tiêu đề, nội dung chính (tương phản `≥ 4.5:1`) |
| `textSecondary` | `#475569` | `#94A3B8` | Phụ đề, metadata trang/ngày, nhãn thống kê (tương phản `≥ 4.5:1`) |
| `outlineVariant` | `#E2E8F0` | `#334155` | Viền thẻ, đường kẻ ngăn cách trong danh sách Cài đặt |

#### Màu Ngữ Nghĩa (Trạng thái PDF & 4 mức Spaced Repetition Flashcards)
| Ngữ nghĩa | Nền (Container) | Chữ / Icon (OnContainer) | Nơi dùng |
| :--- | :---: | :---: | :--- |
| **Success / Easy** (`READY` / `Rất dễ`) | `#DCFCE7` | `#15803D` | Badge "Đã phân tích", nút Flashcard `Rất dễ` |
| **Info / Good** (`Gần nhớ`) | `#DBEAFE` | `#1D4ED8` | Nút Flashcard `Gần nhớ`, thẻ môn học chính |
| **Warning / Hard** (`PROCESSING` / `Khó`) | `#FEF3C7` | `#B45309` | Badge "Đang phân tích", timer Quiz, nút `Khó`, highlight vàng PDF |
| **Error / Again** (`FAILED` / `Chưa nhớ`) | `#FEE2E2` | `#B91C1C` | Lỗi ingest, nút Flashcard `Chưa nhớ`, nút `Đăng xuất` |
| **Accent Purple** | `#F3E8FF` | `#7E22CE` | Nhấn phụ (Flashcard progress, môn phụ, icon thông báo) |

> **Chống lệ thuộc màu sắc (Accessibility)**: Không bao giờ chỉ dùng màu để báo trạng thái — luôn đi kèm **nhãn chữ** (`Đã phân tích`, `Đang phân tích`) hoặc **icon** rõ ràng.

### 2.2. Typography (Chuẩn Tiếng Việt)
- **Font chính (Heading & Body)**: **`Plus Jakarta Sans`** hoặc **`Inter`** (hỗ trợ dấu tiếng Việt sắc nét, không bị lệch mũ/dấu ở cỡ nhỏ).
- **Font Code (PDF Reader / Ví dụ lập trình)**: **`JetBrains Mono`** (hoặc `monospace`).

| Token | Weight | Size / LineHeight | Dùng cho |
| :--- | :---: | :---: | :--- |
| `headlineMedium` | Bold (`700`) | `24 / 32` | Tiêu đề Onboarding, câu hỏi Flashcard |
| `titleLarge` | Bold (`700`) | `20 / 28` | TopBar (`Xin chào, Minh`, `Thư viện của tôi`, `Tiến độ học tập`) |
| `titleMedium` | SemiBold (`600`) | `16 / 24` | Tên section (`Tiếp tục học`), tiêu đề câu hỏi Quiz, tên môn |
| `bodyMedium` | Regular (`400`) | `14 / 20` | Nội dung trả lời AI Gia sư, đoạn văn PDF, phương án Quiz |
| `labelLarge` | SemiBold (`600`) | `14 / 20` | Chữ trên nút CTA, nút đánh giá Flashcard |
| `labelSmall` | Medium (`500`) | `12 / 16` | Badge trạng thái, ngày/số trang, nhãn Bottom Navigation |

### 2.3. Spacing, Bo Góc & Độ Nổi (4/8 Rhythm)
- **Hệ lưới khoảng cách**: `4` (micro), `8` (khoảng cách tối thiểu giữa các nút chạm), `12` (gap giữa các card trong list), `16` (padding ngang chuẩn của màn hình và bên trong card), `24` (khoảng cách giữa các section lớn).
- **Bo góc (Corner Radius)**:
  - Card tiêu chuẩn: `16`
  - Flashcard chính / BottomSheet: `24`
  - Button chính / Ô tìm kiếm / Ô nhập chat: `12` – `14` (hoặc pill `999` cho chip lọc & FAB)
  - Badge trạng thái nhỏ: `8`
- **Elevation**: Card dùng `elevation = 0` kết hợp `BorderSide(width: 1, color: outlineVariant)` hoặc bóng cực nhẹ (`1–2`) để giữ giao diện sạch, mượt ở 60/120fps.

---

## 3. Quy Tắc Thao Tác Gọn & Ergonomics Mobile (One-Handed UX)

1. **Vùng chạm tối thiểu (Mobile Touch Target)**:
   - Mọi phần tử bấm được (nút icon, chip, radio, tab, dòng cài đặt) phải đạt tối thiểu **`48×48`** logical pixels. Nếu icon hiển thị `20–24`, bắt buộc mở rộng vùng chạm bằng `minimumSize` / `Padding`.
   - Khoảng cách giữa 2 nút nằm cạnh nhau **tối thiểu `8`** (đặc biệt là 4 nút `Chưa nhớ / Khó / Gần nhớ / Rất dễ` ở màn hình Flashcards).
2. **Đặt hành động chính trong vùng ngón cái (Thumb Zone)**:
   - CTA chính (`Bắt đầu học`, `Câu tiếp theo`, `Nộp bài`, ô nhập chat, thanh thao tác nhanh PDF Reader, 4 nút Flashcard, FAB `+ Thêm tài liệu`) luôn nằm ở **1/3 dưới màn hình**.
   - Thanh điều hướng chính (`NavigationBar` Material 3) cố định **5 tab**: `Home` · `Thư viện` · `Luyện tập` · `Tiến độ` · `Cá nhân`.
3. **Quy tắc ≤ 2 chạm tới tác vụ lõi**:
   - Từ **Home**: 1 chạm mở ngay `AI Gia sư`, `Quiz nhanh`, `Flashcards đến hạn`, hoặc môn đang học dở.
   - Từ **PDF Reader**: 1 chạm vào thanh nổi dưới cùng để `Hỏi AI`, `Tóm tắt`, hoặc `Tạo Quiz` ngay tại trang đang đọc.
   - Từ **AI Gia sư**: 1 chạm vào thẻ Citation (`Giáo trình Java.pdf • Trang 42`) để mở ngay đoạn trích gốc hoặc nhảy tới đúng trang PDF.
4. **Safe Area & Không che khuất nội dung**:
   - Mọi màn hình phải dùng `Scaffold` kết hợp `SafeArea`, `resizeToAvoidBottomInset: true` và `MediaQuery.viewInsetsOf(context)` (bắt buộc ở màn hình Chat & Auth để bàn phím không che ô nhập).
   - Mọi `ListView` có FAB hoặc Bottom Bar phía dưới phải thêm `padding: const EdgeInsets.only(bottom: 88)` để thẻ cuối không bị che bởi FAB/Bottom Bar.

---

## 4. Quy Tắc Icon, Trạng Thái & Chuyển Động

- **Không dùng Emoji làm icon hệ thống**: Các icon điều hướng, cài đặt, trạng thái, streak, nút gửi bắt buộc dùng **Material Icons Rounded** (`Icons.*_rounded`) hoặc SVG tùy chỉnh qua `flutter_svg`, đồng nhất kích thước token (`iconSm = 18`, `iconMd = 24`, `iconLg = 32`) và đồng nhất nét (filled cho trạng thái đang chọn, outlined cho trạng thái thường).
- **Phản hồi chạm tức thì (80–150ms)**: Mọi card/nút bấm được phải dùng `InkWell` / button Material 3 có Ripple chuẩn và **không dịch chuyển layout (zero layout shift)** khi nhấn.
- **4 trạng thái bắt buộc cho mọi màn hình dữ liệu**:
  1. `Loading`: Shimmer/skeleton đồng bộ với hình dáng card (tránh xoay tròn trống trơn gây cảm giác chậm).
  2. `Empty`: Minh họa nhẹ + 1 dòng giải thích + 1 nút CTA hành động ngay (VD: *"Chưa có tài liệu nào → + Thêm PDF đầu tiên"*).
  3. `Error / Fallback`: Thông báo dễ hiểu bằng tiếng Việt + nút **Thử lại** (riêng AI Gia sư vẫn hiển thị các đoạn trích liên quan khi LLM mất kết nối).
  4. `Success`: Nội dung chính.
- **Animation có chủ đích**: Lật thẻ Flashcard dùng `AnimationController` + `Transform` (`Matrix4.rotationY`, `300ms`, `Curves.fastOutSlowIn`), thanh tiến độ dùng tween mượt; tôn trọng thiết lập giảm chuyển động của hệ điều hành (`MediaQuery.disableAnimationsOf(context)`).

---

## 5. Quy Tắc UX Riêng Cho Từng Luồng Chức Năng

| Màn hình | Quy tắc UX bắt buộc |
| :--- | :--- |
| **01. Onboarding & Auth** | Tối đa 2–3 bước giới thiệu kèm nút **Bỏ qua**; form Đăng nhập/Đăng ký hỗ trợ Autofill (`AutofillGroup`) / Paste mật khẩu và báo lỗi ngay dưới từng ô (`inline validation`). |
| **02. Home / Dashboard** | Hiển thị tối đa 3 khối ưu tiên: *Tiến độ 7 ngày gần nhất* → *Banner AI Gia sư* → *Tiếp tục học & Ôn tập hôm nay*. Không nhồi quá 3 môn ở mục Tiếp tục học (dùng nút `Xem tất cả`). |
| **03. Thư viện & Upload PDF** | Hiển thị rõ badge `UPLOADED / PROCESSING / READY / FAILED`. Chỉ cho phép chọn tài liệu đã `READY` khi hỏi AI/tạo Quiz. Xóa tài liệu bắt buộc có hộp thoại xác nhận (`AlertDialog`). |
| **04. AI Gia sư (RAG Tutor)** | Bong bóng AI luôn tách riêng khối **Citation** (tên file + số trang từ metadata backend), cho phép bấm mở `showModalBottomSheet` xem `excerpt`, có nút 👍/👎 phản hồi và dòng lưu ý ngắn về độ chính xác AI. |
| **05. PDF Reader** | Giữ vùng đọc thoáng (`padding: 16`), highlight đoạn trích bằng màu dịu (vàng nhạt/xanh nhạt), thanh thao tác nhanh gọn ở đáy không che nội dung văn bản. |
| **06. Luyện tập (Quiz)** | **1 câu hỏi / 1 màn hình**, radio card bấm được toàn bộ chiều ngang (`double.infinity`), tô nổi rõ đáp án đang chọn; màn hình kết quả hiển thị giải thích + badge nguồn trang cho từng câu. |
| **07. Flashcards** | Thẻ lật ở giữa màn hình có chỉ dẫn chạm rõ ràng; chỉ mở khóa/làm nổi bật 4 nút `Chưa nhớ / Khó / Gần nhớ / Rất dễ` sau khi người dùng đã lật xem mặt sau (tránh bấm nhầm). |
| **08. Tiến độ & 09. Cá nhân** | Biểu đồ 7 ngày gần nhất tính cả hôm nay, nhãn thứ theo ngày thực tế đọc hiểu trong 2 giây; mục **Kiến thức cần cải thiện** phải có nút **Ôn tập** bấm nhảy thẳng sang Quiz/Tutor của chủ đề yếu đó. |

---

## 6. Quy Tắc Kỹ Thuật Flutter (`smart-study-flutter/`)

1. **State bất biến & `const` widgets**: Mọi class `*UiState` là immutable (dùng `final` fields + `copyWith`), ưu tiên `const` constructor cho widget tĩnh để giảm rebuild thừa.
2. **Ổn định danh sách (`ListView.builder` / `GridView.builder`)**: Luôn truyền `key: ValueKey(item.id)` cho item trong danh sách môn học, tài liệu, tin nhắn chat, câu hỏi.
3. **Giữ trạng thái khi chuyển tab / rebuild**: Dùng `IndexedStack` (hoặc stateful shell route tương đương) và `PageStorageKey` cho vị trí cuộn, từ khóa tìm kiếm, chip lọc, tab đang chọn.
4. **Điều hướng & sự kiện một lần (One-shot Events)**: ViewModel/Controller phát sự kiện điều hướng/`SnackBar` qua stream/listener riêng — **không lưu trong state bền vững** để tránh lặp lại khi widget rebuild.
5. **Typed / Structured Routes**: Gom route theo từng feature tại `lib/features/<tên>/navigation/`, tránh hardcode chuỗi path rải rác trong widget.
6. **Widget dùng chung đặt trong `lib/core/designsystem/`**: `SmartStudyTopBar`, `SmartStudyCard`, `PrimaryButton`, `StatusBadge`, `CitationCard`, `LoadingSkeleton`, `EmptyStateView`, `ErrorRetryView`.

---

## 7. Pre-Delivery Checklist (Kiểm Duyệt Trước Khi Merge PR UI)

- [ ] Không có mã màu hex hardcode rải rác trong `lib/features/` (dùng 100% `SmartStudyTheme`).
- [ ] Không dùng emoji thay cho icon điều hướng/cài đặt (dùng Vector/Material Icon đồng bộ nét & kích thước).
- [ ] Tất cả vùng chạm `≥ 48×48` logical pixels và khoảng cách giữa các nút liền kề `≥ 8`.
- [ ] Tương phản chữ bình thường `≥ 4.5:1` ở cả Light Mode và Dark Mode.
- [ ] Đã kiểm tra `SafeArea` và `MediaQuery.viewInsetsOf(context)` — không bị bàn phím, FAB hay Bottom Bar che nội dung.
- [ ] Mọi `ListView`/`GridView` động đều có `ValueKey(item.id)` và đủ 4 trạng thái `Loading / Empty / Error / Success`.
- [ ] Mọi luồng chính đều thao tác gọn bằng 1 tay và đã kiểm tra trên màn hình nhỏ (`360` width) lẫn cỡ chữ lớn (`textScaler = 1.3`).
