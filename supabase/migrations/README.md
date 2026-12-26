# Migration log

تمام تغییرات schema و داده seed اولیه Mita باید در این پوشه ثبت شوند.

## Migration history

| Version | File | Purpose | Status |
|---|---|---|---|
| 20261224130000 | `20261224130000_localize_personalization_keep_notification_sync.sql` | حذف تنظیمات شخصی‌سازی از Supabase و انتقال Sync اعلان‌ها به جدول مستقل | Applied |
| 20261222002058 | `20261222002058_mita_foundation.sql` | Schema، Auth profile trigger، RLS، Storage و جداول اصلی | Applied |
| 20261222002138 | `20261222002138_mita_catalog_seed_and_indexes.sql` | داده اولیه JSON، indexها و بهینه‌سازی policyها | Applied |
| 20261222002257 | `20261222002257_fix_public_catalog_rls.sql` | جداسازی RLS مهمان و authenticated؛ بستن اجرای helper قدیمی | Applied |
| 20261222002323 | `20261222002323_consolidate_content_read_policy.sql` | ادغام policy خواندن محتوا برای کاربر واردشده | Applied |
| 20261222002351 | `20261222002351_profile_column_privileges.sql` | محدودکردن ستون‌های قابل ویرایش پروفایل | Applied |
| 20261222010103 | `20261222010103_allow_free_audio_streaming.sql` | اجازه ساخت signed URL امن موسیقی رایگان؛ حفظ entitlement برای محتوای پولی | Applied |
| 20261222010503 | `20261222010503_allow_shared_audio_asset_object_path.sql` | اجازه استفاده چند محتوای صوتی از یک object واحد در Storage | Applied |
| 20261222164336 | `20261222164336_add_profile_daily_goal.sql` | افزودن هدف روزانه به پروفایل | Applied |
| 20261222181011 | `20261222181011_add_growth_xp_system.sql` | ثبت XP روزانه و به‌روزرسانی مجموع XP پروفایل | Applied |
| 20261222183708 | `20261222183708_add_user_content_views.sql` | ثبت بازدید روزانه از محتوا برای پیشنهادها و تحلیل فعالیت | Applied |
| 20261223103034 | `20261223103034_add_user_item_events.sql` | ژورنال append-only تعاملات اعلان، محتوا، صوت و علاقه‌مندی با RLS مالکیت کاربر | Applied |
| 20261223104206 | `20261223104206_add_admin_engagement_rollups.sql` | تجمیع روزانه خصوصی و RPC گزارش مدیریتی با RLS بدون نمایش تاریخچه فردی | Applied |
| 20261223104917 | `20261223104917_fix_admin_engagement_rollup_upsert.sql` | اصلاح upsert تریگر تجمیع و backfill رویدادهای قبلی | Applied |
| 20261223105133 | `20261223105133_exclude_dismissals_from_top_engagement_items.sql` | جداکردن بستن اعلان از رتبه‌بندی محتوای پرتفاعل | Applied |
| 20261223105439 | `20261223105439_preserve_content_engagement_history.sql` | جلوگیری از حذف فیزیکی محتوایی که تاریخچه تعامل دارد | Applied |

## Rules
- فایل‌های اعمال‌شده immutable هستند؛ تغییر بعدی با migration جدید.
- فایل باید پیش از اجرا در Git commit شود و همان محتوا روی پروژه اعمال شود.
- نسخه فایل باید با version ثبت‌شده در `supabase_migrations.schema_migrations` تطابق داشته باشد.
- قبل از production migration، SQL و اثرات destructive بازبینی شود.
- secret و داده شخصی واقعی در migration/seed قرار نگیرد.
- Supabase CLI در محیط اجرای این کار نصب نبود؛ migrationها از طریق ابزار رسمی متصل Supabase اجرا و history از خود پروژه خوانده شد. برای توسعه محلی بعدی CLI نصب و پروژه link شود.


## Myket purchase finalization (2026-12-26)

| Version | File | Purpose | Status |
|---|---|---|---|
| 20261226092517 | `20261226092517_finalize_myket_purchase_atomically.sql` | ثبت اتمیک خرید تأییدشده در purchases، تغییر وضعیت orders و ثبت transactions؛ جلوگیری از استفاده مجدد از token و پشتیبانی از retry امن | Applied |
| 20261226092555 | `20261226092555_expose_myket_purchase_finalizer_for_edge_function.sql` | wrapper قابل فراخوانی از PostgREST برای Edge Function؛ اجرای تابع فقط برای service_role مجاز است | Applied |

تابع نهایی‌سازی خرید فقط پس از تأیید server-side رسید با API رسمی Myket باید فراخوانی شود. نقش‌های `anon` و `authenticated` مجوز اجرای آن را ندارند. هیچ secret مربوط به Myket در migration ذخیره نشده است.
