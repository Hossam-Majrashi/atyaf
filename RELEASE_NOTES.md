# Atyaf 1.2.16 — أطياف

## العربية

- **عزل Keyring / D-Bus عبر `xdg-dbus-proxy`:** يعزل أطياف الآن الوصول إلى `org.freedesktop.secrets` و`org.kde.kwalletd*` عبر `xdg-dbus-proxy --filter` داخل مقبس runtime خاص بكل بروفايل (`0700`) مع تنظيف العملية والمقبس عند الإيقاف أو الانهيار دون ترك عمليات يتيمة، مع السماح لبوابات سطح المكتب والإشعارات وصينية النظام وعمل `xdg-open` مع المتصفح. عند غياب `xdg-dbus-proxy` يمنع الإطلاق الصامت ويعرض تحذيرًا واضحًا في الواجهة.
- **افتراضيات الملفات الجديدة وترقية القديمة اختياريًا:** أي ملف شخصي جديد (`New profile`) يفعّل افتراضيًا عزل `HOME` (`{profile}/home`) وعزل Keyring/D-Bus، مع إمكانية تعطيلهما من محرر الملف الشخصي. تبقى جميع الملفات الشخصية الحالية دون تعديل تلقائي، مع إضافة زر **تفعيل العزل** لكل ملف قديم غير معزول.
- **اعتمادية الحزم:** إضافة `xdg-dbus-proxy` إلى اعتماديات حزم `deb` و`rpm` و`pkg.tar.zst`.

## English

- **Keyring / D-Bus isolation via `xdg-dbus-proxy`:** Atyaf now runs a per-profile `xdg-dbus-proxy --filter` socket (`0700` runtime directory) that blocks access to `org.freedesktop.secrets` and `org.kde.kwalletd*` while allowing desktop portals, notifications, and system tray services, keeping `xdg-open` working with the host browser, and cleaning up the proxy process and socket on stop or crash with zero orphans. If `xdg-dbus-proxy` is missing, isolated launches fail explicitly with a visible UI warning instead of continuing silently.
- **`New profile` defaults and opt-in upgrade:** New profiles enable `HOME` isolation (`{profile}/home`) and Keyring/D-Bus isolation by default (both toggleable in the profile editor). Existing saved profiles are preserved untouched and include an **Enable isolation** button when unisolated.
- **Packaging:** Added `xdg-dbus-proxy` as a dependency for `deb`, `rpm`, and `pkg.tar.zst` packages.

## Packages and verification / الحزم والتحقق

Linux packages target **x86_64** and **aarch64**. Native packages require GTK3, SQLite, Python 3, XDG tools, `xdg-dbus-proxy`, and a working file-chooser portal. Zstandard TAR files require `zstd` on the host. Flatpak uses GNOME 50.

Download `SHA256SUMS` beside the release assets you need, then run:

```bash
sha256sum --check --ignore-missing SHA256SUMS
```
