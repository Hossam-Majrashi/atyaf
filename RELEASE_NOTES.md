# Atyaf 1.2.19 — أطياف

## العربية

- **تحسينات شاملة لواجهة سطح المكتب (UI/UX):**
  - **تدرّج بصري واضح للأزرار:** تمييز الإجراء الأساسي (`Launch` / `Stop`، `Save`، `Next`) بلون الهوية `accent`، وتخفيف الأزرار الثانوية، وإزالة الإطارات الدائرية الدائمة عن أزرار `TextButton` و`IconButton` (بحجم `40×40` وتظليل خفيف عند التمرير بالماوس أو التركيز).
  - **إصلاح الشريط المضيء وتوهّج التمرير:** تعطيل `scrolledUnderElevation` و`surfaceTint` في الشريط العلوي، وإلغاء توهّج التمرير على Linux، ومنع تفعيل `busy` أثناء انتظار المستخدم داخل الحوارات مع حجز مساحة ثابتة `4px` لمؤشر التقدم لمنع اهتزاز التخطيط.
  - **تحسين الحوارات وحقول الإدخال:** تكييف ارتفاع `DesktopDialog` مع المحتوى بحد أقصى `86%` (مع إبقاء الارتفاع الكامل لمعرض الأيقونات)، وإضافة حاشية علوية تمنع قصّ التسميات العائمة وتداخلها، وتنظيم محرر الملف الشخصي ومحرر التطبيق.
  - **تحسين لوحة التطبيقات وباقي الشاشات:** وضع قائمة التطبيقات الجانبية داخل لوحة مرتبة، وعرض أيقونة التطبيق وشارة نوعه في لوحة التفاصيل، وإزالة الخطوط الإضافية داخل بطاقات السجلات والأخطاء، وتنظيم الإعدادات في بطاقات متناسقة مع دعم كامل لاتجاه RTL والعربية.

## English

- **Desktop UI/UX polish:**
  - **Clear button hierarchy:** Primary actions (`Launch` / `Stop`, `Save`, `Next`) now use the `accent` fill, secondary actions stay lighter, and `TextButton`/`IconButton` drop permanent pill/circle borders (`40×40` hit target with subtle hover/focus highlight).
  - **Scroll & progress indicator fixes:** Disabled `AppBar` `scrolledUnderElevation` and `surfaceTint`, disabled overscroll glow on Linux desktop, stopped activating `busy` while waiting inside user dialogs, and reserved a fixed `4px` progress bar slot to prevent layout shift.
  - **Dialogs & form layout:** `DesktopDialog` now sizes to content up to `86%` max height (keeping full height for the icon gallery), adds top padding so floating labels never clip or collide, and refines spacing across application, profile, autostart, and terminal command dialogs.
  - **Library & secondary views:** Framed the application sidebar in a clean panel, added app icon and type badge to the details header, removed extra dividers inside log/error expansion cards, and grouped settings into cards with full RTL/Arabic support.

## Packages and verification / الحزم والتحقق

Linux packages target **x86_64** and **aarch64**. Native packages require GTK3, SQLite, Python 3, XDG tools, `xdg-dbus-proxy`, and a working file-chooser portal. Zstandard TAR files require `zstd` on the host. Flatpak uses GNOME 50.

Download `SHA256SUMS` beside the release assets you need, then run:

```bash
sha256sum --check --ignore-missing SHA256SUMS
```
