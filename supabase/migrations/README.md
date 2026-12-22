# Migration log

تمام تغییرات schema و داده seed اولیه Mita باید در این پوشه ثبت شوند.

## Migration history

| Version | File | Purpose | Status |
|---|---|---|---|
| 20261222002058 | `20261222002058_mita_foundation.sql` | Schema، Auth profile trigger، RLS، Storage و جداول اصلی | Applied |
| 20261222002138 | `20261222002138_mita_catalog_seed_and_indexes.sql` | داده اولیه JSON، indexها و بهینه‌سازی policyها | Applied |

## Rules

- فایل‌های اعمال‌شده immutable هستند؛ تغییر بعدی با migration جدید.
- فایل باید پیش از اجرا در Git commit شود و همان محتوا روی پروژه اعمال شود.
- نسخه فایل باید با version ثبت‌شده در `supabase_migrations.schema_migrations` تطابق داشته باشد.
- قبل از production migration، SQL و اثرات destructive بازبینی شود.
- secret و داده شخصی واقعی در migration/seed قرار نگیرد.
- Supabase CLI در محیط اجرای این کار نصب نبود؛ migrationها از طریق ابزار رسمی متصل Supabase اجرا و history از خود پروژه خوانده شد. برای کار محلی بعدی CLI نصب و project link شود.
