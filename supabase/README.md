# Supabase — Mita

این پوشه مرجع نسخه‌بندی و مستندسازی تمام تغییرات دیتابیس Supabase پروژه Mita است.

## پروژه متصل
- Project: `mita_motivate_db`
- Project ref: `uayydykiiwydqecussvf`
- Region: `ap-southeast-2`
- Dashboard: https://supabase.com/dashboard/project/uayydykiiwydqecussvf

هیچ رمز دیتابیس، access token، service role/secret key یا داده شخصی واقعی نباید در Git ذخیره شود.

## ساختار

```text
supabase/
├── README.md
└── migrations/
    ├── README.md
    ├── 20261222002058_mita_foundation.sql
    ├── 20261222002138_mita_catalog_seed_and_indexes.sql
    ├── 20261222002257_fix_public_catalog_rls.sql
    ├── 20261222002323_consolidate_content_read_policy.sql
    └── 20261222002351_profile_column_privileges.sql
```

## آنچه اکنون روی پروژه اجرا شده است

1. **Foundation:** schema خصوصی `private`، پروفایل، نقش کاربر، trigger ایجاد پروفایل و نقش `user` پس از ثبت‌نام، جدول‌های محتوا/محصول/خرید/اشتراک/entitlement/فعالیت و audit.
2. **Catalog seed and indexes:** ورود داده JSON فعلی شامل ۳ دسته، ۷ زیردسته و ۸ محتوا؛ حفظ legacy key؛ indexهای foreign key.
3. **Fix public catalog RLS:** تفکیک policy مهمان و کاربر واردشده تا query محتوای رایگان مهمان به مجوز تابع خصوصی نیاز نداشته باشد؛ محدودکردن اجرای تابع event-trigger قدیمی از API roleها.
4. **Consolidate content read policy:** ادغام policyهای SELECT کاربر واردشده برای جلوگیری از policyهای permissive تکراری.
5. **Profile column privileges:** کاربر فقط می‌تواند display_name، avatar_path، locale و timezone پروفایل خودش را ویرایش کند.

### وضعیت تأییدشده پس از اجرا
- ۱۵ جدول برنامه‌ای در schema `public`
- ۳ Storage bucket: `public-covers`، `private-audio` و `user-avatars`
- ۳ دسته، ۷ زیردسته و ۸ محتوای رایگان و منتشرشده
- ۴۴ policy جدول‌های public
- trigger ایجاد پروفایل و نقش پیش‌فرض پس از ایجاد auth user نصب شده است.
- anon می‌تواند ۳ دسته، ۷ زیردسته و ۸ محتوای رایگان را بخواند؛ به جدول پروفایل دسترسی ندارد.
- کاربر واردشده نمی‌تواند مستقیماً سفارش، خرید یا entitlement بسازد.
- بررسی Supabase Issues پس از اصلاح‌ها: هیچ warning یا issue بازگشتی نداشت.
- پنج migration در تاریخچه Supabase ثبت شده و نام فایل‌ها با نسخه‌ها همگام است.
- هیچ محصول Myket، خرید یا اشتراکی seed نشده؛ SKUها باید از پنل واقعی فروشگاه تأیید شوند.

## Flutter user app — پیاده‌سازی فعلی

در branch فعلی، اپ کاربران به Supabase متصل شده است:
- مقداردهی Supabase Flutter در `main.dart` با Project URL و publishable key عمومی؛ امکان override با `SUPABASE_URL` و `SUPABASE_PUBLISHABLE_KEY` در زمان build.
- ثبت‌نام، ورود و خروج با ایمیل و رمز عبور.
- بازیابی رمز با deep link برابر `mita://auth-callback` و صفحه تعیین رمز جدید.
- صفحه حساب کاربری و ویرایش نام نمایشی؛ پروفایل از جدول `profiles` خوانده می‌شود.
- دسته‌بندی، زیردسته و محتوا مستقیماً از Supabase خوانده می‌شود؛ در خطای سرور یا RLS دیگر به JSON محلی fallback نمی‌شود تا محتوای خارج از سطح دسترسی نمایش داده نشود.
- علاقه‌مندی مهمان در دستگاه ذخیره می‌شود؛ پس از ورود با UUID محتوا به حساب همگام و staging محلی پاک می‌شود تا به حساب بعدی روی همان دستگاه منتقل نشود. علاقه‌مندی حساب واردشده فقط از جدول `favorites` خوانده/نوشته می‌شود.
- با تغییر حساب، cache محتوای قبلی پاک و محتوا با RLS کاربر جدید دوباره دریافت می‌شود.
- بازشدن محتوا برای کاربر واردشده در `daily_progress` ثبت می‌شود. Provider مربوط به `playback_history` و ذخیره موقعیت/تکمیل پخش نیز اضافه شده؛ اما تا وقتی player callback در رابط صوتی متصل نشود، سابقه پخش واقعی ثبت نخواهد شد.
- Android و iOS برای callback بازیابی رمز scheme مربوط به `mita` را ثبت کرده‌اند؛ مجوز INTERNET نیز در Android اضافه شده است.

برای بازیابی رمز، در Authentication → URL Configuration → Redirect URLs مقدار `mita://auth-callback` را به allow list اضافه کنید. برای اجرای محلی، `flutter pub get` سپس `flutter run` را اجرا کنید. در صورت نیاز URL و کلید عمومی با `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...` قابل override هستند. تست build و `flutter analyze`/`flutter test` در این محیط اجرا نشده‌اند؛ workflow مربوط به CI نیز به مخزن اضافه شده است.

## Storage — بارگذاری و پخش موسیقی

Bucket موسیقی آماده استفاده است:
- نام: `private-audio`
- دسترسی: Private؛ آن را Public نکنید.
- حداکثر اندازه هر فایل در سطح Bucket: ۱۰۰ MiB
- MIMEهای مجاز: `audio/mpeg` (MP3)، `audio/mp4` (M4A)، `audio/aac`، `audio/ogg`، `audio/wav` و `audio/x-wav`.
- فایل‌های این Bucket فقط با signed URL موقت قابل پخش هستند. اپ لینک امضاشده ۶ ساعته را فقط پس از بررسی RLS دریافت می‌کند؛ محتوای رایگان برای مهمان و کاربر واردشده، و محتوای پولی فقط برای کاربر دارای entitlement فعال قابل دسترسی است.
- برای بارگذاری، در Dashboard به Storage → `private-audio` بروید. مسیرهای پیشنهادی:
  - `music/m1/rain.mp3` برای «صدای باران»
  - `music/m2/focus.mp3` برای «فوکوس آرام»
- بعد از آپلود، مسیر دقیق فایل (Object path) را ارسال کنید؛ URL عمومی نسازید. مسیر را به رکورد `audio_assets` همان `content_item_id` وصل می‌کنیم.
- محدودیت سراسری پروژه بر محدودیت Bucket اولویت دارد: در پلن Free حداکثر هر فایل ۵۰ MB است؛ در Pro/Team می‌توان Global file size limit را تا ۵۰۰ GB تنظیم کرد. برای فایل‌های بزرگ‌تر از ۵۰ MB، ابتدا Storage → Settings → Global file size limit و نوع پلن پروژه را بررسی کنید.

## Auth — ایمیل و رمز عبور

روش موردنظر اپ: **Email + Password**. ورود مهمان به محتوای رایگان می‌تواند بدون حساب بماند.

برای اینکه ثبت‌نام بلافاصله session ایجاد کند و منتظر لینک ایمیل نماند، در Supabase Dashboard:

1. به Authentication → Sign In / Providers → Email بروید.
2. Email provider را فعال نگه دارید.
3. گزینه **Confirm email** را خاموش کنید.
4. ذخیره کنید.

با خاموش بودن Confirm email، Supabase ایمیل ثبت‌نام را auto-confirm می‌کند. این تنظیم project-level است و از migration SQL قابل تنظیم نیست. مالک پروژه اعلام کرده Confirm email را خاموش کرده و Redirect URL مربوط به بازیابی رمز را اضافه کرده است؛ این تنظیمات از طریق ابزار متصل مستقیماً خواندنی نبودند، بنابراین هنوز با یک ثبت‌نام و بازیابی رمز واقعی end-to-end تست نشده‌اند. اپ در حال حاضر از `signUp(email, password)` و `signInWithPassword(email, password)` استفاده می‌کند و اگر Supabase به‌جای session مقدار null برگرداند، به کاربر پیام روشن می‌دهد.

**توجه امنیتی:** auto-confirm به معنی اثبات مالکیت ایمیل نیست؛ این تنظیم عمداً مرحله تأیید را حذف می‌کند. برای عرضه عمومی، CAPTCHA/rate limiting و بازیابی امن رمز را فعال کنید.

## نقش مدیر

همه کاربران جدید به‌صورت خودکار نقش `user` می‌گیرند. هیچ کاربری از user metadata قابل ویرایش خودش مدیر نمی‌شود.

پس از ثبت‌نام حساب مالک/مدیر، UUID همان کاربر را از Authentication → Users بردارید و فقط یک بار در SQL Editor اجرا کنید:

```sql
insert into private.user_roles (user_id, role)
values ('REPLACE_WITH_OWNER_AUTH_USER_UUID', 'admin')
on conflict (user_id) do update set role = 'admin';
```

UUID را با شناسه واقعی حساب مدیر جایگزین کنید. این کار را برای کاربران عادی انجام ندهید. نقش مدیر در جدول خصوصی نگهداری می‌شود.

## مواردی که هنوز نیازمند تکمیل هستند

- فایل‌های صوتی هنوز در Storage بارگذاری نشده‌اند و جدول `audio_assets` هنوز برای دو محتوای اولیه رکورد ندارد؛ پس از دریافت مسیر فایل‌ها این رکوردها ثبت می‌شوند.
- جدول‌های پرداخت و اشتراک ساخته شده‌اند، اما Myket Billing، receipt verification، restore و Edge Functions هنوز پیاده‌سازی نشده‌اند.
- صفحه‌های ثبت‌نام/ورود/حساب کاربری، اتصال catalog، همگام‌سازی علاقه‌مندی و ثبت فعالیت روزانه در Flutter پیاده شده‌اند. وضعیت build و تست باید از آخرین اجرای GitHub Actions همین branch بررسی شود.
- طبق اعلام مالک پروژه، Confirm email خاموش و `mita://auth-callback` به Redirect URLs اضافه شده است؛ تست end-to-end ثبت‌نام و بازیابی رمز هنوز باید روی دستگاه انجام شود.
- فایل‌های صوتی واقعی هنوز در Storage بارگذاری نشده‌اند؛ آیتم‌های صوتی فعلی placeholder هستند.
- CLI در محیط اجرای این کار نصب نبود؛ migrationها از طریق ابزار رسمی متصل Supabase اجرا و history از خود پروژه خوانده شد. برای کار محلی بعدی Supabase CLI نصب و project link شود.

## قانون قطعی تغییر دیتابیس
1. schema و migration history بررسی شود.
2. SQL کامل در migration جدید ذخیره و بازبینی شود.
3. همان SQL روی پروژه `uayydykiiwydqecussvf` اعمال شود.
4. schema، RLS، Storage و migration history verify شوند.
5. migration اعمال‌شده immutable است؛ اصلاح با migration جدید انجام شود.
6. هیچ secret یا داده واقعی کاربر در migration/seed/README قرار نگیرد.

## مستندات رسمی
- [Supabase Flutter](https://supabase.com/docs/reference/dart/introduction)
- [Supabase Auth](https://supabase.com/docs/guides/auth)
- [Email and password authentication](https://supabase.com/docs/guides/auth/passwords)
- [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security)
- [Storage access control](https://supabase.com/docs/guides/storage/security/access-control)
- [Database migrations](https://supabase.com/docs/guides/deployment/database-migrations)
