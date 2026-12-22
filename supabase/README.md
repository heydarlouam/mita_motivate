# Supabase — Mita

این پوشه مرجع نسخه‌بندی و مستندسازی تمام تغییرات دیتابیس Supabase پروژه Mita است.

## پروژه متصل

- **Project:** `mita_motivate_db`
- **Project ref:** `uayydykiiwydqecussvf`
- **Region:** `ap-southeast-2`
- **Dashboard:** https://supabase.com/dashboard/project/uayydykiiwydqecussvf

> شناسه پروژه secret نیست. رمز دیتابیس، access token، service role key و سایر secretها نباید در Git ذخیره شوند.

## ساختار

```text
supabase/
├── README.md
└── migrations/
    └── README.md
```

تمام migrationهای SQL در `migrations/` نگهداری می‌شوند. هر migration باید مستقل، مرتب‌شده با timestamp و دارای نام توصیفی باشد.

## قانون قطعی تغییر دیتابیس

1. قبل از هر تغییر، وضعیت پروژه و migration history بررسی شود.
2. SQL دقیق هر تغییر قبل از اجرا در یک فایل migration ذخیره و بازبینی شود.
3. همان SQL روی پروژه Supabase اجرا شود؛ نسخه اجراشده نباید با فایل Git تفاوت داشته باشد.
4. بعد از اجرا، نتیجه با بررسی schema، جدول‌ها و migration history تأیید شود.
5. فایل migration و مستندات مرتبط در همین branch یعنی `solid` commit شوند.
6. هیچ تغییر ساختاری مستقیم و بدون migration در Dashboard یا SQL Editor انجام نشود.
7. migration اعمال‌شده را برای اصلاح، بی‌صدا بازنویسی نکنید؛ migration اصلاحی جدید بسازید.
8. هیچ secret، داده شخصی واقعی یا داده تولیدی در migration/seed/README قرار نگیرد.

## وضعیت اولیه در 2026-12-22

در زمان ایجاد این مستندات، پروژه متصل بررسی شد:

- Migration history: خالی؛ هیچ migration ثبت‌شده‌ای وجود نداشت.
- Schema `public`: هیچ جدول برنامه‌ای نداشت.
- بنابراین هنوز migration اجرایی برای Mita ساخته یا روی این پروژه اعمال نشده است.
- این commit فقط ساختار پوشه و مستندات را اضافه می‌کند و دیتابیس را تغییر نمی‌دهد.

## روند اجرای هر migration

برای هر تغییر جدید:

- یک فایل SQL در `supabase/migrations/` ایجاد شود.
- فایل شامل تمام DDL لازم، policyها، grantها، indexها، triggerها و commentهای مرتبط باشد.
- SQL همان فایل روی پروژه `uayydykiiwydqecussvf` اعمال شود.
- نتیجه اجرا و اثر آن بررسی شود.
- در صورت نیاز، توضیحات تغییر در همین README یا مستند feature مربوطه به‌روز شود.

برای اجرای محلی با Supabase CLI، ابتدا تنظیمات CLI و فایل `config.toml` را با نسخه نصب‌شده CLI ایجاد/تطبیق دهید؛ این مستندات جایگزین تنظیمات محیط توسعه نیستند.

## مستندات رسمی

- [Local development workflow](https://supabase.com/docs/guides/local-development/cli-workflows)
- [Database migrations](https://supabase.com/docs/guides/deployment/database-migrations)
- [Supabase CLI](https://supabase.com/docs/reference/cli/introduction)
