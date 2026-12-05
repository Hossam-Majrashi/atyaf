# Atyaf 1.2.15 — أطياف

## العربية

- **عزل `HOME` وحسابات Electron:** يدعم أطياف الآن توسيع `{profile}` داخل مسارات الملف الشخصي مع ضبط صلاحية `0700` لمجلد `HOME` المُدار، وإضافة خيار **عزل مجلد HOME** اختياريًا في محرر الحساب (مع تحذير من طلب تسجيل الدخول مجددًا وعدم توفر ملفات مثل `.gitconfig` و`.ssh` داخله، ودون تعديل أي حساب حالي تلقائيًا). كما يضيف خيار `--password-store=basic` الاختياري لتطبيقات Electron/Chromium عند الرغبة في فصلها عن Keyring المشترك.
- **الواجهة والأداء والاستقرار:** إصلاح تسرب لون التحديد في شريط البرامج وحوارات التمرير، وتخفيت الأزرار المعطّلة بشفافية من نفس لوحة الألوان، وتحسين الأداء عبر فهرس جزئي غير مدمّر للعمليات المفتوحة وتخزين `boot_id` مؤقتًا وعدم تحديث الواجهة كل ثانية إلا عند تغيّر الحالة فعليًا.

## English

- **Profile `HOME` isolation and Electron credential store:** Atyaf now expands `{profile}` inside profile paths with `0700` permissions for managed `HOME` directories, adds an optional **Isolate HOME folder** helper in the profile editor (warning about re-authentication and unavailable host dotfiles such as `.gitconfig` and `.ssh`, without altering existing profiles), and adds an optional `--password-store=basic` helper for Electron/Chromium apps avoiding shared host Keyring state.
- **UI, performance, and stability:** Clips Material selection and ripple ink inside scrolled lists and dialogs, dims disabled buttons using existing palette opacity, caches `boot_id`, adds a non-destructive open-launches SQLite index, skips idle timer `notifyListeners()` refreshes when state has not changed, and guards missing profile/application lookups and Flatpak bridge timeout stream cleanup.

## Packages and verification / الحزم والتحقق

Linux packages target **x86_64** and **aarch64**. Native packages require GTK3, SQLite, Python 3, XDG tools and a working file-chooser portal. Zstandard TAR files require `zstd` on the host. Flatpak uses GNOME 50.

Download `SHA256SUMS` beside the release assets you need, then run:

```bash
sha256sum --check --ignore-missing SHA256SUMS
```
