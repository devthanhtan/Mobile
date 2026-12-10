# Sinh Viên HUIT Đánh Quái Deadline (HUIT Survival 2D — Deadline Hunter)

Game hành động sinh tồn góc nhìn từ trên xuống (*top-down 2D pixel action roguelite* phong cách *Soul Knight*) xây dựng bằng **Flutter** và **Flame Engine**, hướng đến **60 FPS**. Hiệu năng thực tế cần được đo bằng bản Profile trên điện thoại thật.

- **Repository**: `https://github.com/devthanhtan/Mobile.git`
- **Tên package Dart (`pubspec.yaml`)**: `huit_deadline`
- **Hướng màn hình**: Màn hình ngang (*Landscape* — `landscapeLeft` / `landscapeRight`)
- **Hệ thống thiết kế & Art Style Guide**:
  - [design-system/deadline-hunter/MASTER.md](design-system/deadline-hunter/MASTER.md)
  - [docs/art/style_guide.md](docs/art/style_guide.md)
  - Bộ skill thiết kế game 2D pixel art cho Antigravity tại `.agents/skills/` (`pixel-art-direction`, `pixel-sprite-animation`, `pixel-game-hud-ui`, `pixel-game-vfx-feel`).

---

## 1. Yêu cầu hệ thống & Môi trường bắt buộc

| Thành phần | Phiên bản / Yêu cầu | Ghi chú |
| --- | --- | --- |
| **Git** | Phiên bản mới bất kỳ | Dùng để clone source (~40 MB, không cần Git LFS) |
| **Flutter SDK** | **`>= 3.47.5`** (hỗ trợ tốt `3.50.0` channel `stable`) | Kiểm tra bằng `flutter doctor -v` |
| **Dart SDK** | **`>= 3.13.4 < 4.0.0`** | Khai báo `sdk: ^3.13.4` trong `pubspec.yaml` |
| **Android Studio** | Phiên bản mới có **Plugin Flutter & Dart** | Khuyên dùng bản mới nhất hỗ trợ AGP `9.1.1+` |
| **JDK (Java)** | **JDK 17+** (hoặc JBR đi kèm Android Studio) | Dự án dùng `JavaVersion.VERSION_17` |
| **Android Gradle Plugin / Gradle** | AGP **`9.1.1`**, Kotlin **`2.4.0`**, Gradle **`9.3.1`** | Cần **Internet lần đầu** để tự tải Gradle & thư viện |
| **Windows Developer Mode** | **Bật** (`start ms-settings:developers`) | Cần thiết trên Windows để hỗ trợ symlink khi build plugin |
| **Python + Pillow** *(tùy chọn)* | Python `3.9+` + `pip install pillow` | Dùng khi muốn chạy lại script `tools/generate_sprites.py` |

---

## 2. Hướng dẫn cài đặt & Chạy dự án (Dòng lệnh & Android Studio)

### Bước 1: Kiểm tra môi trường & Bật Developer Mode (Windows)
Mở PowerShell / Terminal:
```powershell
# Mở cài đặt Windows để bật Developer Mode (nếu chưa bật)
start ms-settings:developers

# Kiểm tra môi trường Flutter
flutter doctor -v
```

### Bước 2: Tải dependencies & sinh file cấu hình local
Tại thư mục gốc dự án (`D:\Project\Mobile`):
```powershell
flutter pub get
```
Lệnh này tải các thư viện (`flame`, `flame_audio`, `shared_preferences`, ...) và tự sinh file `android/local.properties`.

### Bước 3: Chạy game bằng dòng lệnh (CLI)
Khởi động trước một **Android Emulator** (hoặc cắm điện thoại Android thật đã bật **USB Debugging**):
```powershell
# Xem danh sách thiết bị đang kết nối
flutter devices

# Chạy chế độ Debug (phát triển)
flutter run

# Chạy chế độ Profile trên điện thoại thật để đo hiệu năng
flutter run --profile
```

### Bước 4: Mở và chạy bằng Android Studio
1. Mở **Android Studio** -> chọn **Open** -> trỏ tới thư mục **`D:\Project\Mobile`**.
2. Kiểm tra đường dẫn SDK nếu nút `main.dart` hiện dấu `X` đỏ hoặc nút **Run (`▶`)** bị mờ:
   - Vào **File -> Settings -> Languages & Frameworks -> Flutter**: đặt **Flutter SDK path** (ví dụ `C:\Users\<User>\flutter`) -> **Apply**.
   - Vào **File -> Settings -> Languages & Frameworks -> Dart**: tích **Enable Dart support for the project 'Mobile'**, kiểm tra **Dart SDK path** là `C:\Users\<User>\flutter\bin\cache\dart-sdk` -> **Apply -> OK**.
3. Khởi động **Android Emulator** trong **Device Manager** (hoặc chọn điện thoại thật), chọn target **`main.dart`**, rồi nhấn **Run (`▶`)** (hoặc **Run -> Flutter Run 'main.dart' in Profile Mode** để trải nghiệm mượt nhất).
4. **Lưu ý khi cập nhật code / asset mới**: Khi có thay đổi ở `onLoad()` hoặc thêm file ảnh mới trong `assets/images/`, hãy nhấn **Stop (`■`) rồi bấm Run (`▶`) lại** (hoặc **Hot Restart `Ctrl+Shift+\`**) thay vì chỉ *Hot Reload* để APK đóng gói đầy đủ asset mới và khởi tạo lại camera.

---

## 3. Tính năng Gameplay, 3 Lớp Nhân vật & 5 Vũ khí riêng

### 3 Lớp Nhân vật Sinh viên HUIT (Sprite Chibi `64x64`, hoạt ảnh `idle` 4f / `walk` 4f / `hit` 1f / `death` 4f)
1. **Sinh Viên IT** (*Kính cận cyan* — Sát thương `+20%`):
   - Slot 1: **Bút Bi Thần Tốc**
   - Slot 2: **Laptop Laser Code**
2. **Sinh Viên Thực Phẩm** (*Kính bảo hộ Lab* — Máu tối đa `140 HP`):
   - Slot 1: **Trà Sữa Trân Châu**
   - Slot 2: **Giáo Trình Đại Cương**
3. **Sinh Viên Kinh Tế** (*Mũ vàng năng động* — Tốc độ chạy `+20%`):
   - Slot 1: **USB Phi Tiêu**
   - Slot 2: **Giáo Trình Đại Cương**

### 5 Loại Vũ khí riêng (`lib/models/weapon_config.dart` — Data + Strategy Pattern)
| Vũ khí | Cơ chế & Tính năng riêng | Hoạt ảnh & Hiệu ứng (Pooled VFX) |
| --- | --- | --- |
| **1. Bút Bi Thần Tốc** | Bắn nhanh (`5.0 phát/s`), sát thương ổn định, chính xác cao | Đạn mực 3 frame + vệt xanh ngắn phía sau + muzzle flash nhỏ |
| **2. Laptop Laser Code** | **Giữ nút bắn nạp `0.4s`** rồi xả tia laser xuyên **mọi quái** trên đường thẳng | Cầu tụ năng lượng ở mũi máy + tia laser 4 bước glow + giật nhẹ camera |
| **3. USB Phi Tiêu** | Ném xoay như shuriken, **nảy tường đấu trường tối đa 2 lần** & nảy qua quái, gây sát thương mỗi lần nảy | 4 frame xoay `90°` sắc nét + tia lửa vàng khi nảy tường/trúng đích |
| **4. Trà Sữa Trân Châu** | Đạn trân châu nảy nhẹ, **tia chính hồi `2 HP`, tối đa một lần/0,5 giây** cho người chơi | Đạn trân châu bóng kem + nổ **hạt bong bóng rỗng** khi trúng |
| **5. Giáo Trình Đại Cương** | Cận chiến vung theo **cung tròn ~130°**, đánh trúng toàn bộ quái trong tầm và **đẩy lùi mạnh (`36px`)** | Hoạt ảnh vung 4 frame + vệt quét cung tròn vàng/trắng |

---

### Hướng dẫn cho người mới và nâng cấp trong trận

- Khi mở ứng dụng: hiển thị nền **loading HUIT 2D riêng**, thanh tải và phần trăm trên sân gạch. Tiến trình tính theo các bước nạp thật: ảnh trang chủ/sảnh/nhân vật/bản đồ/icon trang bị, âm thanh, ví xu và tiến trình màn chơi; không thêm thời gian chờ giả.
- Hoàn tất mới chuyển nhẹ sang **trang chủ HUIT 2D** và hiện **CHƠI** cùng cài đặt. Hướng dẫn mở sau khi nhấn CHƠI, không có nút ? ở trang chủ. Nút CHƠI nằm trong phần sân trống, không che nhân vật. Nếu tải tài nguyên lỗi có nút **Thử lại**; quay về `/start` trong phiên không chạy loading lại.
- Ảnh nền loading: `assets/images/ui/loading_bg.png`. Nền trang chủ đã duyệt thay tại `assets/images/ui/splash_bg.png`. Cả hai là PNG pixel art 2D; thanh tải/nút bấm là widget thật, không vẽ vào ảnh. Logic tập trung tại `lib/ui/splash_screen.dart`, không thêm service hoặc package mới.
- Kiểm tra riêng luồng loading/trang chủ: `flutter test test/startup_screen_test.dart`. Bao gồm ba kích thước ngang, tiến trình chờ dữ liệu thật, lỗi/thử lại, về trang chủ và rời màn khi còn đang tải.

- Chỉ lần đầu nhấn **CHƠI** trên máy mới tự mở hướng dẫn 4 bước. Nhấn **Đã hiểu** hoặc đóng hướng dẫn để vào sảnh và lưu trạng thái đã xem; các lần mở game sau vào thẳng sảnh. Trong sảnh/trận vẫn xem lại được bằng nút **?** hoặc **Xem hướng dẫn chơi** trong menu tạm dừng. Trang chủ không có nút ?.
- Nút **?** có cả trong sảnh và HUD trận đấu. Cài đặt chia Âm thanh/Điều khiển; bố cục nút cho phép chồng lên nhau. Thoát game, về màn hình chính, nút Back và về sảnh từ tạm dừng đều có xác nhận. Hủy xác nhận sẽ giữ đúng trạng thái tạm dừng trước đó. Mở hướng dẫn/cài đặt sẽ dừng cảnh phía sau; đóng hộp thoại sẽ khôi phục trạng thái trước đó. Trong cài đặt, **Về màn hình đầu** lưu lượt hiện tại rồi quay về màn có nút **CHƠI**; **Thoát game** đóng game trên Android sau khi dừng âm thanh, không xóa tiến trình hoặc đổi cài đặt âm thanh.
- Ở mốc **20/40/60/80 quái**, trận tạm dừng để chọn **1 trong 3 thẻ ngẫu nhiên**. Có 8 loại thẻ; tối đa 4 thẻ khác nhau mỗi lượt. Một số cặp tạo combo hoặc tiến hóa vũ khí.
- Thẻ cải thiện sát thương, HP, Chất Xám, di chuyển, Dash, đạn phân nhánh, đạn nảy hoặc sách hộ vệ. Chơi lại xóa thẻ trong trận, giữ trang bị đã mua.
- Đạn nảy giữ **70% sát thương** mỗi lần và không tiếp tục hút máu. Tia phụ chỉ gây **25% sát thương**, không hút máu. Các giới hạn này vẫn áp dụng khi tiến hóa.

### Nội dung và tiến trình lượt chơi

- **Bốn map:** phòng thi có bàn chặn người/đạn; thư viện có kệ sách tạo lối hẹp; phòng thí nghiệm có laser cảnh báo trước khi gây sát thương; căn tin có sàn ướt làm trượt chân. Quái bay vượt vật cản, quái mặt đất đi theo lối trống.
- **Sự kiện:** có thể xuất hiện ở giây 30 và 75 khi còn đủ thời gian. Vỡ deadline yêu cầu sống đủ 25 giây và hạ 14 quái; Áp lực phòng thi yêu cầu sống đủ 25 giây và hạ 10 quái và tổng HP mất không quá 25%; Giữ phòng máy yêu cầu giữ vòng 12 giây/28 giây, ra ngoài bị tụt tiến độ. Nhận sự kiện tăng áp lực quái, không cộng buff miễn phí. Không đạt mục tiêu thì không nhận thưởng.
- **Tiến hóa:** Bút đồ án (phân nhánh + nảy), Trà sữa băng giá (hộ vệ + Chất Xám), USB vòng xoáy (nảy + tốc độ), Laptop tăng áp (sát thương + Chất Xám), Giáo trình bảo hộ (hộ vệ + HP). Tiến hóa chỉ mở cho vũ khí nhân vật đang sở hữu. Xem tên thẻ và công thức trong **Hồ sơ sinh viên** ở nút cúp trong sảnh.
- **Thành tựu:** thắng màn đầu, thắng bằng cả ba lớp, thắng boss không mất HP và khám phá ba tiến hóa. Thắng bằng cả ba lớp mở hào quang Vinh dự gồm huy chương, nguyệt quế, vòng sáng và tia lấp lánh; bật/tắt trong Hồ sơ, không cộng chỉ số. Hiệu ứng dùng Canvas, không blur hoặc sinh component mỗi frame.
- **Tiếp tục trận:** tự lưu mỗi 15 giây, khi tạm dừng, chọn nâng cấp, chuyển pha, rời trận hoặc đưa app xuống nền. Chọn một map khi còn trận dở sẽ hỏi **Tiếp tục trận cũ / Chơi lượt mới**; Hồ sơ không còn nút tiếp tục. Lưu nhân vật, trang bị, thẻ, tài nguyên, thời gian và vật phẩm chưa nhặt. Khi tiếp tục, khôi phục vị trí/HP/đòn đang chuẩn bị của quái và boss, đạn đang bay, bẫy, cà phê, khiên và tuổi đồ rơi; không dọn lại thế trận. Bản lưu mới dùng snapshot phiên bản 2. Bản lưu phiên bản 1 chưa chứa quái/đạn nên không thể phục hồi phần dữ liệu chưa từng được ghi. Trận thắng/thua xóa mốc lưu; bắt đầu lượt mới thay lượt cũ.
- **Sau khi hoàn thành đủ cả bốn màn 1-1 đến 1-4:** mở hai thử thách **Thi lại** (90 giây, quái nhanh hơn, boss nổi giận sớm) và **Không trang bị** (không trang bị hoặc vật phẩm ĐRL). Trận thường sinh tồn **120 giây** rồi gặp boss. Quái ra nhanh hơn theo số thẻ mang; boss tăng HP và nhịp tấn công theo sức mạnh bộ thẻ, vẫn giữ thời gian báo đòn. Kỷ lục điểm/thời gian của thử thách lưu riêng.
- **Hình ảnh và âm thanh:** dùng lại sprite pixel hiện có, thay kích thước/ánh màu vũ khí khi tiến hóa, thêm bốn âm thanh ngắn cho laser/USB/trà sữa/cận chiến. SFX nạp qua pool, không tạo trình phát mỗi phát bắn.

Logic mới chia vào `models/run_features.dart` (quy tắc), `game/run_session.dart` (trạng thái lượt), `components/arena_mechanics.dart` (địa hình), `services/adventure_service.dart` (lưu hồ sơ) và `ui/widgets/adventure_dialog.dart` (giao diện), `components/honor_aura.dart` (hào quang) và `ui/widgets/navigation_dialog.dart` (xác nhận điều hướng). Dữ liệu bổ sung nằm trong SharedPreferences ở khóa JSON `huit_adventure_v1`; chưa thêm mã hóa hoặc đồng bộ mạng.

### Ví xu, cửa hàng và chuẩn bị trước trận

- Nút **CỬA HÀNG** trong sảnh hiển thị số xu đang có. Xu nhặt trong trận được chuyển vào ví khi kết thúc, rời trận hoặc đưa game xuống nền; thua vẫn giữ xu. Chống cộng trùng khi nhiều sự kiện lưu cùng xảy ra. Ví mới bắt đầu từ 0 vì các bản trước chưa lưu lịch sử xu.
- Kho sở hữu mỗi món một bản, gán cho một nhân vật tại một thời điểm: **Bút xung điện** (120 xu, +6% sát thương/cấp), **Áo giáp thực hành** (100 xu, +10 HP/cấp), **Giày vượt deadline** (90 xu, +3% tốc độ/cấp). Mua xong vào **Kho** bằng cách chạm khung nhân vật ở góc trái sảnh để trang bị. Muốn chuyển món đồ sang lớp khác phải chọn lớp cũ trong Kho và tháo trước. Cửa hàng chỉ mua/nâng cấp, không có nút trang bị. Các món bổ trợ chỉ số, không thay thế hai vũ khí riêng của nhân vật.
- Tối đa cấp 3; nâng cấp 2 giá 1,5 lần giá mua, cấp 3 giá 2 lần. Bảng thông số và hồ sơ trong sảnh hiển thị chỉ số sau cộng trang bị và vật phẩm ĐRL. Trang bị không thay đổi chỉ số lớp nhân vật gốc.
- **Thẻ nâng cấp:** chỉ nhận trong trận ở các mốc hạ quái, không mua hoặc chuẩn bị thẻ tại sảnh. Bản cập nhật hoàn một lần 50 xu cho mỗi thẻ cửa hàng chưa dùng; giữ buff trong trận đã lưu để tiếp tục đúng trạng thái cũ. Dữ liệu kho chuyển sang inventoryVersion 3.
- Toàn bộ ví, cấp trang bị, ô đang mang được lưu trong một bản ghi JSON bằng SharedPreferences. Giao dịch xếp hàng, chỉ cập nhật UI sau lưu thành công; không ghi ổ đĩa trong vòng lặp chiến đấu. Ảnh cửa hàng giải mã ở 128px và dùng cache.
- Code mới tập trung trong `models/progression.dart`, `services/progression_service.dart`, `ui/widgets/workshop_dialog.dart`; kiểm thử trong `test/progression_test.dart`.
- Ba ảnh 2D pixel PNG nền trong suốt được tạo bằng imagegen: `assets/images/item/gear_pen.png`, `gear_armor.png`, `gear_boots.png`. Chúng là icon trang bị trong cửa hàng và ô đang mang.
- Không tăng số lượng quái/đạn, không tạo vật phẩm kinh nghiệm mới; phần thưởng được xét khi quái chết, không quét thêm danh sách ở mỗi frame.

## 4. Các tối ưu hiệu năng đã triển khai

1. **Va chạm & Auto-aim không quét `world.children`**:
   - Dùng registry riêng (`enemies`, `items`, `activeBullets`) đăng ký ở `onMount` và gỡ ở `onRemove`.
   - `EnemyComponent`, `BossComponent`, `ItemComponent` và đạn quái dùng `CollisionType.passive`; chỉ `PlayerComponent` là `active`. Hitbox đạn người chơi là `inactive`, dùng swept-check riêng, tránh kiểm tra thừa đạn-với-đạn và đạn quái-với-quái.
   - Đạn người chơi kiểm tra giao cắt đoạn thẳng (**swept segment-vs-circle**) tối đa 1 lần/frame trực tiếp trên `game.enemies` + `game.boss`.
   - Auto-aim làm mới mỗi **`0.15s`** bằng khoảng cách bình phương (không `sqrt`, không cấp phát `Vector2`).
2. **Object Pool & Giảm áp lực Garbage Collector (0 cấp phát trong `render()`)**:
   - Toàn bộ `Paint` được cache dạng `static final` hoặc field; `TextPainter` của số sát thương được cache theo giá trị sát thương.
   - **Object Pool** cho `BulletComponent` (max `120`), hạt hiệu ứng/bong bóng (max `64`), số sát thương (max `24`), muzzle flash, tia laser và vệt chém cận chiến trong `CombatVfxLayerComponent`.
   - `PixelSpriteCache` tạo **1 lần duy nhất** trong `onLoad()` toàn bộ `SpriteAnimation`, bóng chân dùng chung và frame nháy trắng (loại bỏ `ColorFilter` động / `saveLayer` lúc chạy).
3. **Tối ưu Render & HUD**:
   - `ArenaBackgroundComponent` ghi toàn bộ nền + biên đấu trường **1 lần** ra `ui.Picture` rồi phát lại mỗi frame.
   - **Viewport culling** (`isVisibleInCamera`) bỏ qua vẽ mọi thực thể nằm ngoài khung nhìn camera.
   - Đồng hồ sinh tồn chỉ cập nhật `ValueNotifier` khi đổi giây nguyên (`1 Hz`); nút `DashButton` vẽ quạt hồi chiêu trực tiếp bằng `CustomPainter(repaint: cooldownListenable)` (0 rebuild widget khi quét quạt); từng cụm HUD và `GameWidget` đều bọc `RepaintBoundary`.
   - AI quái ở xa (`> 520px`) chỉ tính lại hướng mỗi 3 bước lệch pha. Bước mô phỏng tối đa `1/30s`, tối đa 4 bước/frame, giữ backlog tối đa `0.25s`; không bỏ thời gian ở 10–15 FPS. Backlog được xóa khi tạm dừng/vào nền.
   - Sảnh dừng cập nhật trong lúc chọn màn và chơi trận; tiếp tục khi quay lại. Rung camera giảm dần, xóa cường độ khi kết thúc và khi chơi lại.
   - SFX dùng pool cố định: Android phát bằng `lowLatency`/SoundPool; trình phát được trả về sau độ dài WAV + 30 ms, không tạo thêm khi bắn dồn. Tắt polling vị trí SFX/BGM mỗi frame; hủy timer và giải phóng toàn bộ khi app vào nền. FPS lấy từ khoảng cách giữa các mốc vsync của frame; overlay hiển thị thêm p95, max và số frame trễ trong cửa sổ 120 mẫu.
   - Cửa sổ Android ưu tiên mode 60 Hz cùng độ phân giải gốc nếu thiết bị hỗ trợ, để giữ mục tiêu 60 FPS ổn định và giảm tải trên máy 90/120 Hz. Không thay đổi cài đặt tần số hệ thống; thiết bị không có mode 60 Hz phù hợp vẫn dùng mode sẵn có.

---

## 5. Các lệnh kiểm tra, Benchmark & Sinh lại Sprite Sheet

```powershell
# 1. Kiểm tra phân tích mã tĩnh
flutter analyze

# 2. Chạy toàn bộ unit, widget & performance benchmark test
flutter test

# 3. Chạy riêng bài đo benchmark hiệu năng 32 quái + đạn liên thanh
flutter test test/performance_benchmark_test.dart

# Kiểm tra hồi quy va chạm/pool, thời gian mô phỏng, camera, chuyển màn và FPS
flutter test test/performance_regression_test.dart

# Kiểm tra âm thanh: cài đặt, SoundPool, tự thu hồi, lỗi và độ dài WAV
flutter test test/audio_pool_test.dart

# Địa hình, sự kiện, tiến hóa, thành tựu, lưu trận và thử thách
flutter test test/adventure_features_test.dart
flutter test test/run_state_inventory_test.dart

# 4. Sinh lại toàn bộ sprite sheet PNG 16 màu (64x64 & Boss 96x96) bằng Python + Pillow
pip install pillow
python tools/generate_sprites.py

# 5. Build thử Android Debug APK
flutter build apk --debug
```

Benchmark tự động chờ quái/đạn mount ở từng frame và báo thời gian cập nhật CPU, p95/p99/max, số update vượt 16.67 ms cùng thời gian ghi lệnh render. Các số này **không bao gồm GPU/raster thực hoặc âm thanh native**, không quy đổi trực tiếp thành FPS điện thoại. Để kiểm tra trên máy thật: kết nối USB Debugging, chạy `flutter devices`, sau đó `flutter run --profile -d <device-id>` và xem overlay/DevTools Performance.

Trong Android Studio, chọn **Run → Flutter Run 'main.dart' in Profile Mode** khi chơi thử để đo độ mượt. Nút Run/Debug thông thường có thêm JIT/asserts/theo dõi widget; số đo từ bản đó không đại diện cho bản Profile. Khi so sánh, giữ cùng tần số màn hình (60/90/120 Hz), cài đặt âm thanh và tình huống chơi.

---

## 6. Xử lý các lỗi thường gặp

1. **Lỗi `Timeout waiting for exclusive access to file: ...gradle-9.3.1-all.zip`**
   - Do có 2 tiến trình Gradle chạy cùng lúc (ví dụ extension *Gradle for Java* trong VS Code/Antigravity chạy đè với Android Studio). Hãy bấm **Cancel** thông báo *Gradle: Configure project* trong VS Code, hoặc tắt `java.exe` bị treo:
     ```powershell
     taskkill /F /IM java.exe 2>$null
     Remove-Item -Recurse -Force "$env:USERPROFILE\.gradle\wrapper\dists\gradle-9.3.1-all" -ErrorAction SilentlyContinue
     $env:JAVA_HOME = "E:\Android\Android Studio\jbr"
     cd D:\Project\Mobile\android
     .\gradlew --version
     ```
2. **Lỗi thiếu RAM khi Gradle build (`OutOfMemoryError`)**
   - Mở `android/gradle.properties`, giảm `-Xmx8G` xuống `-Xmx3G -XX:MaxMetaspaceSize=1G`.
3. **Camera hoặc sprite mới chưa cập nhật sau khi sửa code**
   - Khi sửa logic khởi tạo `onLoad()` hoặc thêm asset ảnh mới, cần bấm **Stop (`■`) rồi Run (`▶`) lại** (hoặc **Hot Restart**), vì *Hot Reload* không nạp lại asset bundle mới vào APK và không chạy lại `onLoad()`.

---

## 7. Cấu trúc thư mục dự án

```text
lib/
├── main.dart                         # Khởi tạo app, khóa hướng màn hình ngang (Landscape)
├── constants.dart                    # Bảng 16 màu pixel art, token HUD >=48dp, giới hạn Pool & AI
├── models/
│   ├── player_class.dart             # 3 lớp nhân vật HUIT (IT, Thực Phẩm, Kinh Tế)
│   ├── weapon_info.dart              # Lớp cơ sở thông tin vũ khí
│   ├── weapon_config.dart            # Data + 5 WeaponStrategy (Bút bi, Laptop, USB, Trà sữa, Giáo trình)
│   └── stage_info.dart               # Thông tin các màn 1-1 -> 1-4 & Boss tương ứng
├── services/
│   ├── audio_settings_service.dart   # Quản lý BGM & SFX (có chống nghẽn AudioTrack khi bắn nhanh)
│   ├── sound_effect_pool.dart       # Pool SFX cố định và đọc thời lượng WAV
│   └── stage_progress_service.dart   # Lưu tiến trình mở khóa màn chơi
├── utils/
│   ├── fps_monitor.dart              # Bộ đếm FPS / FrameTiming 2Hz (chỉ bật ở debug/profile)
│   └── pixel_sprite_cache.dart       # Cache SpriteAnimation 1 lần, bóng chân chung & frame hit-flash
├── game/
│   ├── lobby_game.dart               # Sảnh chờ tương tác: di chuyển, đổi nhân vật & vào cổng chọn màn
│   └── huit_game.dart                # Core FlameGame: Registry, Bullet Pool, sinh tồn 02:00 -> Boss
├── components/
│   ├── arena_background.dart         # Nền bản đồ ghi 1 lần ra ui.Picture
│   ├── combat_vfx_layer.dart         # Object Pool cho hạt, bong bóng, muzzle flash, laser, vệt chém, sát thương
│   ├── player_component.dart         # Nhân vật SpriteAnimationComponent, auto-aim 0.15s, Dash 8s
│   ├── enemy_component.dart          # Quái thường SpriteAnimationComponent + AI giảm tải theo khoảng cách
│   ├── boss_component.dart           # Boss lớn với hoạt ảnh idle/attack/phase2/death
│   ├── bullet_component.dart         # Đạn Pooled với swept hit check & hoạt ảnh riêng từng vũ khí
│   └── item_component.dart           # Vật phẩm rơi 4 frame nhấp nhô + lấp lánh
└── ui/
    ├── splash_screen.dart            # Loading thật và trang chủ HUIT pixel 2D
    ├── main_menu_screen.dart         # Giao diện Sảnh chờ đi lại được
    ├── game_screen.dart              # HUD trận đấu bọc RepaintBoundary + FpsOverlayWidget
    └── widgets/
        ├── game_controls.dart        # Joystick, nút Bắn, nút Dash (CustomPainter 0-rebuild), Đổi vũ khí
        ├── stage_map_dialog.dart     # Bản đồ chọn màn 1-1 -> 1-4
        └── audio_settings_dialog.dart# Hộp thoại chỉnh Nhạc nền & SFX

tools/
└── generate_sprites.py               # Script Python + Pillow sinh toàn bộ sprite sheet PNG 16 màu
docs/art/
└── style_guide.md                    # Quy chuẩn bảng 16 màu, viền 1px, kích thước sprite & HUD
design-system/deadline-hunter/
└── MASTER.md                         # Tài liệu tổng hợp hệ thống thiết kế Deadline Hunter
.agents/skills/                       # 4 skill thiết kế game 2D pixel art cho Antigravity
```
