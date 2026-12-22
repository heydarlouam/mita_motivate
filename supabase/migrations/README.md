# Migration log

این پوشه فقط شامل فایل‌های SQL نسخه‌بندی‌شده است که تغییرات دیتابیس Mita را ثبت می‌کنند.

## Naming

فرمت نام فایل:

`YYYYMMDDHHMMSS_short_description.sql`

نام timestamp باید هنگام ساخت migration از ابزار رسمی Supabase CLI تولید شود؛ timestamp ساختگی وارد نکنید.

## قواعد

- هر فایل فقط یک تغییر منطقی و مرتبط را پیاده‌سازی کند.
- فایل‌های اعمال‌شده immutable هستند؛ اصلاح بعدی با migration جدید انجام شود.
- قبل از اعمال روی پروژه remote، SQL بازبینی شود.
- بعد از اعمال، migration history و schema بررسی شوند.
- ترتیب اجرا بر اساس timestamp فایل‌ها است.
- migrationهای destructive باید قبل از اجرا صریحاً بررسی و تأیید شوند.
- migrationها نباید شامل secret یا داده واقعی کاربران باشند.

## وضعیت فعلی

تا تاریخ 2026-12-22، migration ثبت‌شده‌ای در پروژه `mita_motivate_db` وجود نداشت؛ بنابراین هنوز فایل SQL اجرایی در این پوشه نیست.
