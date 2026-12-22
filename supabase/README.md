# Supabase — Mita

این پوشه مرجع نسخه‌بندی و مستندسازی تمام تغییرات دیتابیس Supabase پروژه Mita است.

## پروژه متصل

- **Project:** `mita_motivate_db`
- **Project ref:** `uayydykiiwydqecussvf`
- **Region:** `ap-southeast-2`
- **Dashboard:** https://supabase.com/dashboard/project/uayydykiiwydqecussvf

هیچ رمز دیتابیس، access token، service role/secret key یا داده شخصی واقعی نباید در Git ذخیره شود.

## ساختار

```text
supabase/
├── README.md
└── migrations/
    ├── README.md
    ├── 20261222002058_mita_foundation.sql
    └── 20261222002138_mita_catalog_seed_and_indexes.sql
```

## آنچه اکنون روی پروژه اجرا شده است

### Migration 1 — Foundation
- schema خصوصی `private` و نقش‌های کاربر
- پروفایل و trigger ساخت خودکار پروفایل/نقش user بعد از ثبت‌نام Auth
- دسته‌ها، زیردسته‌ها، محتوا و فایل‌های صوتی
- محصولات، ارتباط محصول و محتوا، سفارش، خرید، تراکنش، اشتراک و entitlement
- علاقه‌مندی، تاریخچه پخش، پیشرفت روزانه و audit log مدیریتی
- RLS و سیاست‌های مالکیت و دسترسی
- سه Storage bucket: `public-covers`، `private-audio` و `user-avatars`

### Migration 2 — Catalog seed and indexes
- وارد کردن داده‌های اولیه JSON فعلی: ۳ دسته، ۷ زیردسته و ۸ محتوا
- حفظ شناسه‌های legacy مثل `q1`، `m1` و `t1`
- همه موارد اولیه به‌صورت free و published seed شدند.
- indexهای کلید خارجی و بهینه‌سازی policyهای مدیریتی

### وضعیت تأییدشده پس از اجرا
- ۱۵ جدول برنامه‌ای در schema `public`
- ۴۳ policy برای جدول‌های public
- ۳ Storage bucket
- trigger ایجاد پروفایل پس از ثبت‌نام فعال است.
- ۳ دسته، ۷ زیردسته، ۸ محتوای رایگان منتشرشده
- هیچ محصول/اشتراک/خریدی seed نشده؛ SKUهای Myket باید از پنل واقعی فروشگاه تأیید شوند.
- دو migration در تاریخچه Supabase ثبت شده‌اند.
- فایل‌های migration در Git با version ثبت‌شده در Supabase هم‌نام شده‌اند.

## Auth — ایمیل و رمز عبور

روش ورود اپ: **Email + Password**. ورود مهمان به محتوای رایگان همچنان می‌تواند بدون حساب بماند.

برای اینکه ثبت‌نام بلافاصله session ایجاد کند و منتظر لینک ایمیل نماند، در Supabase Dashboard:

1. به Authentication → Sign In / Providers → Email بروید.
2. Email provider را فعال نگه دارید.
3. گزینه **Confirm email** را خاموش کنید.
4. ذخیره کنید.

با خاموش بودن Confirm email، Supabase ایمیل ثبت‌نام را auto-confirm می‌کند. این تنظیم project-level است و از migration SQL قابل تنظیم نیست؛ ابزار متصل در این اجرا دسترسی تغییر Auth configuration را ارائه نکرد، بنابراین این مرحله هنوز در Dashboard انجام و verify نشده است. پس از فعال‌سازی، Flutter از `signUp(email, password)` و `signInWithPassword(email, password)` استفاده می‌کند. برای بازیابی رمز، جریان reset password جداگانه لازم است.

**توجه امنیتی:** auto-confirm به معنی اثبات مالکیت ایمیل نیست. این انتخاب عمداً friction ثبت‌نام را حذف می‌کند اما ریسک ثبت‌نام با ایمیل دیگران را می‌پذیرد. برای عرضه عمومی، CAPTCHA/rate limiting و مسیر امن بازیابی رمز را فعال کنید.

## نقش مدیر

همه کاربران جدید به‌صورت خودکار نقش `user` می‌گیرند. هیچ کاربری از metadata قابل ویرایش خودش مدیر نمی‌شود.

پس از ثبت‌نام حساب مالک/مدیر، UUID همان کاربر را از Authentication → Users بردارید و فقط یک بار در SQL Editor اجرا کنید:

```sql
insert into private.user_roles (user_id, role)
values ('REPLACE_WITH_OWNER_AUTH_USER_UUID', 'admin')
on conflict (user_id) do update set role = 'admin';
```

UUID را با شناسه واقعی حساب مدیر جایگزین کنید. این کار را برای کاربران عادی انجام ندهید. نقش مدیر در جدول خصوصی نگهداری می‌شود.

## نکات مهم تکمیل محصول

- فایل‌های صوتی فعلی در JSON به `asset://audio/...` اشاره می‌کنند؛ خود فایل‌ها هنوز در Storage بارگذاری نشده‌اند. تا زمان آپلود و ساخت رکوردهای `audio_assets`، این دو آیتم صرفاً metadata هستند.
- جدول‌های پرداخت و اشتراک ساخته شده‌اند، اما Myket Billing/receipt verification و Edge Functions هنوز پیاده‌سازی نشده‌اند.
- migration دیتابیس، اتصال SDK Flutter یا صفحه‌های UI ثبت‌نام/ورود را به‌تنهایی ایجاد نمی‌کند.
- کلید publishable در Flutter مجاز است؛ کلید secret/service role فقط سمت سرور.
- نقش مدیر، خرید و entitlement نباید از کلاینت ساخته یا تغییر داده شوند.

## قانون قطعی تغییر دیتابیس

1. ابتدا schema و migration history بررسی شود.
2. SQL کامل در migration جدید ذخیره و بازبینی شود.
3. همان SQL روی پروژه `uayydykiiwydqecussvf` اعمال شود.
4. بعد از اجرا، schema، RLS، Storage و migration history verify شوند.
5. migration اعمال‌شده immutable است؛ اصلاح با migration جدید انجام شود.
6. هیچ secret یا داده واقعی کاربر در migration/seed/README قرار نگیرد.

## مستندات رسمی

- [Supabase Flutter](https://supabase.com/docs/reference/dart/introduction)
- [Supabase Auth](https://supabase.com/docs/guides/auth)
- [Email and password authentication](https://supabase.com/docs/guides/auth/passwords)
- [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security)
- [Storage access control](https://supabase.com/docs/guides/storage/security/access-control)
- [Database migrations](https://supabase.com/docs/guides/deployment/database-migrations)
