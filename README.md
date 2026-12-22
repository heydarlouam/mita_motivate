# Mita — نقشه راه و مشخصات اجرایی محصول

> این سند مرجع فنی پیاده‌سازی Mita است تا توسعه‌دهندگان Flutter، Backend و پنل مدیریت بتوانند معماری، دیتابیس، APIها، امنیت، پرداخت و ترتیب توسعه را بدون حدس‌زدن اجرا کنند.
>
> **وضعیت:** این سند مشخصات هدف و برنامه اجرایی است، نه ادعای پیاده‌سازی‌شدن بک‌اند. اپ فعلی از Supabase برای کاتالوگ و حساب کاربری استفاده می‌کند و JSONها fallback آفلاین هستند. وضعیت migrationهای اجرایی در `supabase/README.md` ثبت شده است.

## 1. هدف محصول و تصمیم‌های قطعی

Mita اپلیکیشن انگیزشی و آرامش‌بخش با محتوای متنی و صوتی است.

- نصب و استفاده اولیه رایگان.
- محتوای رایگان بدون اجبار به ساخت حساب.
- فروش بسته‌های محتوایی با پرداخت یک‌باره و دسترسی دائمی.
- اشتراک Premium ماهانه و سالانه.
- پرداخت نسخه Android از طریق Myket Billing.
- Backend اصلی کاملاً مبتنی بر Supabase.
- پنل مدیریت برای محتوا، صوت، محصولات، کاربران، خریدها و گزارش‌ها.
- زبان رابط اپ در نسخه فعلی انگلیسی؛ محتوای فارسی و زبان‌های دیگر با فیلد language پشتیبانی شوند.

### 1.1 رفتار مهمان و کاربر ثبت‌نام‌شده

| قابلیت | مهمان بدون حساب | کاربر واردشده |
|---|---|---|
| دیدن دسته‌بندی و محتوای رایگان منتشرشده | بله | بله |
| پخش صوت رایگان | بله | بله |
| دیدن محتوای پولی | فقط معرفی محصول | در صورت داشتن دسترسی |
| خرید و اشتراک | ابتدا ورود/ثبت‌نام | بله |
| علاقه‌مندی‌ها | محلی | آنلاین و همگام |
| تاریخچه و پیشرفت | محلی و اختیاری | آنلاین |
| بازیابی خرید | پس از ورود | بله |
| همگام‌سازی بین دستگاه‌ها | خیر | بله |

مهمان برای محتوای رایگان نباید مجبور به ساخت حساب شود. Flutter با کلید عمومی Supabase فقط داده‌های منتشرشده و رایگان را می‌خواند. علاقه‌مندی و پیشرفت مهمان محلی است. هنگام ورود یا ثبت‌نام، اپ می‌تواند با رضایت کاربر داده‌های محلی را به حساب منتقل کند.

**امنیت:** کلید publishable/anon برای کلاینت قابل استفاده است؛ کلید service_role/secret هرگز نباید داخل Flutter، اپ منتشرشده یا مخزن Git قرار گیرد.

## 2. معماری کلان

~~~text
Flutter Android App (Myket)
  |-- Supabase Flutter SDK
  |     |-- Auth
  |     |-- PostgreSQL / Data API
  |     |-- Storage
  |     |-- Realtime (only where needed)
  |     |-- Edge Functions
  |
  +-- Myket Billing SDK (native Android bridge/plugin)
             |
             +---- purchase result / receipt ----> Supabase Edge Function

Supabase Project
  |-- PostgreSQL (source of truth)
  |-- Auth
  |-- Row Level Security
  |-- Edge Functions (Deno/TypeScript)
  |-- Storage (public covers + private audio)
  |-- Realtime
  |-- scheduled jobs / external scheduler where required

Admin Web App (separate repository)
  |-- Supabase Auth (admin accounts)
  |-- Admin Edge Functions for privileged operations
  |-- Database + Storage through controlled access
~~~

### 2.1 مسئولیت سرویس‌ها

| سرویس | مسئولیت |
|---|---|
| Supabase Auth | ثبت‌نام، ورود، خروج، بازیابی رمز و نشست |
| PostgreSQL | محتوا، محصولات، سفارش، تراکنش، اشتراک، دسترسی و فعالیت |
| RLS | محدودکردن سطرهای قابل مشاهده و ویرایش |
| Edge Functions | عملیات حساس، تأیید خرید، ساخت entitlement و صدور لینک صوت |
| Storage | کاور عمومی و فایل صوتی خصوصی |
| Realtime | تغییرات مشخص؛ نه جایگزین API و نه polling دائمی |
| Flutter | UI، cache، پخش‌کننده و داده مهمان |
| Myket | خرید Android و مرجع وضعیت خرید فروشگاهی |

Supabase منبع اصلی حقیقت برای مجوزهای محتوا و وضعیت خرید است. پاسخ موفق SDK در دستگاه به‌تنهایی دسترسی ایجاد نمی‌کند.

## 3. وضعیت فعلی کد و محدوده مهاجرت

ساختار فعلی بررسی‌شده:

~~~text
assets/data/
  categories.json
  subcategories.json
  motivation.json
  mantra.json
  quotes.json
  music.json

lib/features/motivation/
  data/
    datasources/
      motivation_local_datasource.dart
    models/
      motivation_models.dart
    repositories/
  domain/
    entities/
    repositories/
    usecases/
  presentation/
    providers/
    screens/
    widgets/
~~~

مدل‌های فعلی سه نوع محتوا را می‌شناسند: quote، music و mantra. آیتم صوتی فیلدهایی مانند durationSec و source دارد. دیتاسورس فعلی MotivationLocalDataSource داده‌ها را با rootBundle از assets/data/motivation.json می‌خواند و cache می‌کند. فایل‌های JSON جداگانه نیز وجود دارند. در pubspec فعلی فقط assets/data/motivation.json ثبت شده است.

### 3.1 وضعیت پیاده‌سازی فعلی اپ کاربران

- Supabase Flutter در `main.dart` مقداردهی می‌شود؛ URL و publishable key قابلیت override در زمان build دارند.
- ورود/ثبت‌نام ایمیل و رمز عبور، خروج، بازیابی رمز و صفحه حساب کاربری پیاده‌سازی شده‌اند.
- کاتالوگ منتشرشده از Supabase خوانده می‌شود و در صورت خطا JSON محلی fallback است.
- علاقه‌مندی مهمان محلی است و پس از ورود به جدول `favorites` همگام می‌شود.
- بخش مدیر در این اپ وجود ندارد و در مخزن جداگانه ساخته می‌شود.
- فایل‌های صوتی و خرید Myket هنوز نیازمند تکمیل زیرساخت و تست عملی هستند.

### 3.2 قانون مهاجرت

- UI و تجربه کاربری موجود بدون نیاز محصولی بازطراحی نشود.
- مدل‌های Domain تا حد امکان پایدار بمانند؛ mapping ردیف‌های Supabase به Entityهای فعلی در Data Model/Mapper انجام شود.
- صفحه‌ها مستقیماً به Supabase وابسته نشوند؛ فقط Provider/UseCase را مصرف کنند.
- دیتاسورس محلی با دیتاسورس Supabase جایگزین یا به cache/fallback تبدیل شود.
- JSONهای فعلی seed اولیه محتوا هستند؛ انتشار محتوای جدید بعداً از پنل مدیریت انجام شود.
- شناسه‌های فعلی مثل q1، m1 و t1 به‌عنوان legacy_key حفظ شوند؛ شناسه اصلی دیتابیس UUID باشد.
- مسیرهای نمونه asset://audio/... باید به فایل واقعی Storage تبدیل شوند.

## 4. ساختار پیشنهادی Flutter و Backend

این ساختار هدف سازمان‌دهی است؛ نام‌گذاری نهایی باید با ساختار موجود تطبیق داده شود و فایل‌ها بی‌دلیل جابه‌جا نشوند.

~~~text
lib/
  app/
    app.dart
    router/
    bootstrap/
  core/
    config/
    supabase/
    errors/
    network/
    cache/
    storage/
    auth/
    audio/
    notifications/
    utils/
  features/
    auth/
      data/
      domain/
      presentation/
    motivation/
      data/
        datasources/
          motivation_remote_datasource.dart
          motivation_local_cache.dart
        models/
        mappers/
        repositories/
      domain/
        entities/
        repositories/
        usecases/
      presentation/
        providers/
        screens/
        widgets/
    catalog/
    products/
    purchases/
    subscriptions/
    library/
    favorites/
    progress/
    profile/
    admin/                 # only if admin is in this Flutter workspace
  main.dart

supabase/
  config.toml
  migrations/
  functions/
    _shared/
    purchase-create/
    purchase-verify/
    purchase-restore/
    subscription-sync/
    audio-access/
    account-delete/
    admin-content-publish/
    admin-user-management/
  seed.sql
~~~

### 4.1 قوانین لایه‌بندی

- Presentation: نمایش state و ارسال intent کاربر.
- Domain: Entity، قرارداد Repository و UseCase؛ بدون import از supabase_flutter.
- Data: مدل JSON، mapper، remote/local datasource و پیاده‌سازی Repository.
- Core: client، خطاهای مشترک، cache، logging و ابزارهای عمومی.
- Edge Functions: مرز اعتماد برای عملیات حساس.
- هیچ service_role key در Flutter یا کد قابل دانلود مرورگر قرار نگیرد.
- برای هر درخواست حالت loading، success، empty و error تعریف شود.
- stack trace و جزئیات فنی فقط در log امن سرور ثبت شوند.

## 5. مدل دیتابیس PostgreSQL

جدول‌هایی که از Data API قابل دسترسی‌اند باید RLS فعال داشته باشند. جدول‌های داخلی حساس می‌توانند در schema خصوصی مانند private باشند.

### 5.1 کاربران و نقش‌ها

#### profiles

| ستون | نوع | توضیح |
|---|---|---|
| id | uuid PK, FK auth.users(id) | شناسه کاربر |
| display_name | text nullable | نام نمایشی |
| avatar_path | text nullable | مسیر آواتار |
| locale | text | زبان، پیش‌فرض en |
| timezone | text nullable | منطقه زمانی |
| created_at | timestamptz | زمان ساخت |
| updated_at | timestamptz | آخرین تغییر |

پروفایل پس از ایجاد auth user با trigger امن یا Edge Function ساخته شود. کاربر فقط پروفایل خودش را بخواند و فیلدهای مجاز را ویرایش کند.

#### private.user_roles

| ستون | نوع | توضیح |
|---|---|---|
| user_id | uuid PK/FK | کاربر |
| role | text | user یا admin |
| created_at | timestamptz | زمان اعطا |

نقش مدیریتی از user_metadata قابل ویرایش توسط کاربر خوانده نشود. بررسی admin از داده مورد اعتماد در app_metadata یا جدول خصوصی با تابع/Edge Function امن انجام شود. افزودن مدیر فقط از مسیر امن مدیریتی باشد.

### 5.2 ساختار محتوا

#### categories

- id uuid primary key
- slug text unique not null مثل quotes، music، mantra
- title text not null
- description text nullable
- icon_key text nullable
- display_order int not null default 0
- is_published boolean not null default false
- created_at و updated_at

#### subcategories

- id uuid primary key
- category_id uuid not null references categories(id)
- slug text not null
- title text not null
- description text nullable
- cover_path text nullable
- display_order int not null default 0
- is_published boolean not null default false
- unique(category_id, slug)

#### content_items

| ستون | نوع | توضیح |
|---|---|---|
| id | uuid PK | شناسه |
| legacy_key | text unique nullable | شناسه JSON قبلی |
| category_id | uuid FK | دسته |
| subcategory_id | uuid FK nullable | زیردسته |
| content_type | text | quote / mantra / audio / meditation |
| title | text | عنوان |
| description | text nullable | توضیح |
| body | text nullable | متن |
| language | text | کد زبان مثل fa یا en |
| cover_path | text nullable | مسیر کاور |
| access_level | text | free / paid |
| is_published | boolean | انتشار |
| published_at | timestamptz nullable | زمان انتشار |
| display_order | int | ترتیب |
| metadata | jsonb | مشخصات توسعه‌پذیر غیرحساس |
| created_at / updated_at | timestamptz | زمان‌ها |

قواعد:
- content_type با CHECK constraint محدود شود.
- پیش‌نویس برای مهمان قابل مشاهده نباشد.
- فقط محتوای منتشرشده و رایگان برای anon قابل خواندن باشد.
- محتوای پولی نباید با query عمومی قابل دانلود باشد.
- دسترسی پولی از مسیر امن و پس از entitlement check انجام شود.

#### audio_assets

- id uuid primary key
- content_item_id uuid not null references content_items(id)
- bucket_id text not null
- object_path text not null unique
- mime_type text not null
- duration_seconds int nullable
- file_size_bytes bigint nullable
- checksum text nullable
- is_downloadable boolean not null default false
- created_at timestamptz

فایل صوتی پولی در bucket خصوصی قرار گیرد. URL دائمی عمومی در جدول یا پاسخ کلاینت ذخیره نشود.

### 5.3 محصولات و دسترسی

#### products

- id uuid primary key
- sku text unique not null؛ شناسه ثابت محصول در Myket
- name text not null
- description text nullable
- product_type text not null؛ bundle / subscription
- billing_period text nullable؛ month / year
- price_display text nullable؛ فقط اطلاعات نمایشی/مدیریتی
- currency text nullable
- is_active boolean not null default true
- display_order int not null default 0
- created_at / updated_at

SKUهای اولیه پیشنهادی:
- bundle_self_confidence
- bundle_deep_sleep
- bundle_morning_energy
- bundle_deep_focus
- premium_monthly
- premium_yearly

SKU باید دقیقاً با شناسه محصول ثبت‌شده در پنل Myket یکسان باشد. پس از انتشار محصول، تغییر SKU بدون هماهنگی فروشگاه ممنوع است.

#### product_items

رابط many-to-many بین محصول و محتوا:
- product_id uuid FK products(id)
- content_item_id uuid FK content_items(id)
- created_at timestamptz
- PK مرکب (product_id, content_item_id)

یک محتوا می‌تواند در چند بسته باشد. برای Premium می‌توان از product_type=subscription و همین جدول استفاده کرد؛ در صورت نیاز به قواعد محتوایی متفاوت، جدول اختصاصی subscription_product_items اضافه شود. در پیاده‌سازی نهایی فقط یک الگو انتخاب شود.

#### user_entitlements

مرجع نهایی حق دسترسی کاربر:
- id uuid primary key
- user_id uuid not null references auth.users(id)
- product_id uuid nullable references products(id)
- content_item_id uuid nullable references content_items(id)
- source_type text not null؛ purchase / subscription / grant
- source_id uuid nullable؛ شناسه خرید یا اشتراک
- starts_at timestamptz not null
- expires_at timestamptz nullable؛ null برای دسترسی دائمی
- status text not null؛ active / revoked / expired
- created_at و updated_at

قواعد:
- خرید bundle یک‌باره entitlement بدون تاریخ انقضا ایجاد می‌کند.
- Premium entitlement دارای expires_at و وابسته به وضعیت اشتراک ایجاد می‌کند.
- انقضای اشتراک نباید entitlement حاصل از خرید مستقل را حذف یا باطل کند.
- entitlement فقط توسط Edge Function یا عملیات مدیریتی مجاز ساخته/لغو شود.
- query باید entitlement فعال و بازه زمانی معتبر را بررسی کند.

### 5.4 پرداخت و اشتراک

#### orders

- id uuid primary key
- user_id uuid not null
- product_id uuid not null
- store text not null default 'myket'
- sku text not null
- status text not null؛ created / pending / verified / failed / cancelled / refunded
- developer_payload text unique nullable
- created_at / updated_at

#### purchases

- id uuid primary key
- order_id uuid unique references orders(id)
- user_id uuid not null
- product_id uuid not null
- store text not null
- store_purchase_token text nullable
- store_order_id text nullable
- receipt_payload jsonb nullable؛ فقط در صورت مجاز بودن ذخیره و محافظت شود
- verification_status text not null؛ pending / verified / rejected / refunded
- verified_at timestamptz nullable
- created_at timestamptz

ترکیب شناسه تراکنش/توکن فروشگاه و store باید قید یکتا داشته باشد تا خرید دوبار اعمال نشود. نام فیلدهای واقعی و روش تأیید باید با نسخه جاری مستندات Myket نهایی شود؛ endpoint یا فرمت رسید نباید حدس زده شود.

#### transactions

- id uuid primary key
- user_id uuid not null
- order_id uuid nullable
- purchase_id uuid nullable
- store text not null
- transaction_reference text nullable
- amount numeric(12,2) nullable
- currency text nullable
- status text not null
- raw_status text nullable
- created_at timestamptz

این جدول برای audit مالی است. حذف رکورد تراکنش مجاز نیست؛ اصلاح وضعیت باید با ثبت رخداد و تاریخچه قابل پیگیری انجام شود.

#### subscriptions

- id uuid primary key
- user_id uuid not null
- product_id uuid not null
- store text not null default 'myket'
- store_subscription_id text nullable
- status text not null؛ pending / active / grace_period / expired / cancelled / revoked
- started_at timestamptz nullable
- current_period_start timestamptz nullable
- current_period_end timestamptz nullable
- cancelled_at timestamptz nullable
- last_verified_at timestamptz nullable
- created_at / updated_at

وضعیت اشتراک باید با داده معتبر فروشگاه همگام شود. رسید خرید اولیه به معنی فعال ماندن دائمی اشتراک نیست. تمدید، لغو، انقضا و بازپرداخت باید در sync پوشش داده شوند.

### 5.5 داده‌های شخصی و فعالیت

#### favorites
- user_id uuid FK
- content_item_id uuid FK
- created_at timestamptz
- PK مرکب (user_id, content_item_id)

#### playback_history
- id uuid PK
- user_id uuid FK
- content_item_id uuid FK
- position_seconds int not null default 0
- completed boolean not null default false
- last_played_at timestamptz
- updated_at timestamptz

#### daily_progress
- id uuid PK
- user_id uuid FK
- progress_date date not null
- activity_type text not null
- count int not null default 1
- metadata jsonb
- unique(user_id, progress_date, activity_type)

#### private.admin_audit_logs
- id uuid PK
- actor_user_id uuid
- action text not null
- entity_type text not null
- entity_id uuid nullable
- details jsonb
- created_at timestamptz

لاگ audit نباید حاوی کلیدها، رمزها یا اطلاعات کامل پرداخت حساس باشد.

## 6. سیاست‌های امنیتی و RLS

RLS باید برای تمام جدول‌های exposed فعال باشد. سیاست‌ها باید متناسب با نوع داده تعریف شوند.

### 6.1 ماتریس دسترسی

| منبع | anon | authenticated user | admin |
|---|---|---|---|
| دسته‌بندی منتشرشده | SELECT | SELECT | CRUD |
| محتوای رایگان منتشرشده | SELECT | SELECT | CRUD |
| محتوای پولی | بدون دریافت محتوای کامل | فقط با entitlement | CRUD |
| محصولات فعال | SELECT | SELECT | CRUD |
| پروفایل | خیر | فقط رکورد خود | مدیریت محدود |
| علاقه‌مندی | خیر | فقط داده خود | پشتیبانی کنترل‌شده |
| تاریخچه پخش | خیر | فقط داده خود | دسترسی محدود |
| سفارش و خرید | خیر | فقط رکورد خود | عملیات مدیریتی |
| entitlement | خیر | فقط مشاهده مجوزهای خود، بدون mutation | مدیریت امن |
| audit log | خیر | خیر | مدیر مجاز |

### 6.2 قواعد RLS

- مالکیت ردیف با (select auth.uid()) = user_id بررسی شود.
- برای UPDATE هم USING و هم WITH CHECK تعریف شود.
- نقش admin از user_metadata قابل تغییر توسط کاربر خوانده نشود.
- مجوز پولی صرفاً با مخفی‌کردن دکمه در Flutter تأمین نمی‌شود.
- جدول‌های خرید و entitlement نباید policy درج/ویرایش مستقیم برای کاربر داشته باشند.
- Edge Function قبل از عملیات، JWT را اعتبارسنجی کند و هویت را از claims معتبر بگیرد.
- service role فقط در محیط امن Edge Function استفاده شود.
- viewهای قابل دسترسی نباید RLS را دور بزنند؛ در PostgreSQL 15+ در صورت نیاز از security_invoker=true استفاده شود.
- توابع دارای دسترسی بالاتر باید حداقل مجوز اجرا، search_path ثابت و بررسی هویت/نقش صریح داشته باشند.
- جدول‌های private از Data API عمومی در دسترس نباشند.

## 7. Storage و دسترسی صوت

### 7.1 Buckets

| Bucket | دسترسی | محتوا |
|---|---|---|
| public-covers | عمومی، فقط فایل‌های منتشرشده | کاور و تصویر |
| private-audio | خصوصی | صوت رایگان/پولی با کنترل دسترسی |
| user-avatars | خصوصی یا مسیر محدود | آواتار کاربران |

ساختار مسیر پیشنهادی:

~~~text
public-covers/
  categories/{category-id}/...
  content/{content-id}/...

private-audio/
  {content-id}/{asset-version}/{filename}

user-avatars/
  {user-id}/{filename}
~~~

سیاست Storage باید مسیرها را به جدول‌های مرتبط و مالکیت کاربر متصل کند.

### 7.2 دریافت فایل صوتی

1. Flutter درخواست audio-access را با access token کاربر (یا برای صوت رایگان با مجوز عمومی کنترل‌شده) ارسال می‌کند.
2. Edge Function انتشار محتوا و نوع دسترسی را بررسی می‌کند.
3. اگر محتوا رایگان است، مجوز عمومی محتوای منتشرشده اعمال می‌شود.
4. اگر محتوا پولی است، entitlement فعال کاربر بررسی می‌شود.
5. در صورت مجاز بودن، signed URL کوتاه‌مدت صادر می‌شود.
6. Flutter فایل را stream می‌کند؛ URL دائمی در لاگ عمومی یا دیتابیس ذخیره نمی‌شود.
7. انقضای لینک و خطای شبکه در player مدیریت می‌شود.

برای صوت رایگان نیز می‌توان دسترسی عمومی فایل را محدود کرد تا تغییر مسیر و کنترل نسخه ممکن باشد. لینک موقت جایگزین مجوزسنجی نیست؛ مجوز باید قبل از صدور لینک بررسی شود.

## 8. قرارداد Edge Functions و API

نام‌های زیر قرارداد پیشنهادی‌اند. payload نهایی باید با schema و مستندات جاری Myket تثبیت شود.

### 8.1 Content

خواندن فهرست عمومی محتوای رایگان می‌تواند از queryهای RLS-protected روی Data API انجام شود.

| عملیات | روش/مسیر پیشنهادی | ورودی | خروجی |
|---|---|---|---|
| فهرست دسته‌ها | SELECT categories | language, published | categories |
| زیردسته‌ها | SELECT subcategories | category_id | subcategories |
| محتوای رایگان | SELECT content_items | category_id, subcategory_id, cursor | items |
| جزئیات محتوا | SELECT یا Function | content_id | item با فیلدهای مجاز |
| فهرست محصولات | SELECT products | active=true | product catalog |

صفحه‌بندی ترجیحاً cursor/keyset باشد؛ از دریافت یک‌باره کل محتوا خودداری شود.

### 8.2 Auth

استفاده از Supabase Auth:
- signUp
- signInWithPassword یا روش ورود منتخب
- signOut
- refresh session
- reset password
- update profile

برای مرور مهمان، sign-in اجباری نیست. اگر anonymous auth در آینده برای نگهداری cloud guest state لازم شد، باید با claim is_anonymous و policyهای مجزا طراحی شود؛ صرفاً به role=authenticated تکیه نشود.

### 8.3 Purchase flow

| Function | مسئولیت |
|---|---|
| purchase-create | بررسی کاربر و SKU فعال، ساخت order و developer payload یکتا |
| purchase-verify | اعتبارسنجی خرید با روش رسمی Myket و ثبت idempotent نتیجه |
| purchase-restore | دریافت خریدهای قابل بازیابی از Myket و تطبیق با حساب جاری |
| subscription-sync | به‌روزرسانی وضعیت اشتراک از منبع معتبر فروشگاه |
| audio-access | entitlement check و صدور signed URL |
| admin-content-publish | انتشار/لغو انتشار محتوا با کنترل نقش مدیر |

فرایند خرید:
1. کاربر باید وارد حساب شده باشد.
2. اپ کاتالوگ محصول را از Backend می‌گیرد و SKU را به SDK مایکت می‌دهد.
3. پیش از خرید، purchase-create سفارش pending و developer payload یکتا ایجاد می‌کند.
4. SDK مایکت پرداخت را اجرا می‌کند.
5. اپ داده خرید/رسید/شناسه‌های برگشتی را به purchase-verify می‌فرستد.
6. Edge Function کاربر، SKU، order، payload و پاسخ/رسید فروشگاه را بررسی می‌کند.
7. نتیجه verification به‌صورت اتمیک ثبت می‌شود.
8. اگر bundle معتبر است، entitlement دائمی ایجاد می‌شود.
9. اگر اشتراک معتبر است، subscription و entitlement زمان‌دار ایجاد/به‌روزرسانی می‌شود.
10. پاسخ نهایی به Flutter برمی‌گردد و Library refresh می‌شود.

**Idempotency:** ارسال دوباره یک رسید یا callback نباید order، purchase یا entitlement دوم بسازد. از unique constraint و transaction دیتابیس استفاده شود.

**محدودیت مستندات فروشگاه:** نام دقیق API سمت سرور، روش تأیید امضا/رسید، فیلدهای token و lifecycle اشتراک باید از مستندات جاری Myket Developer/Billing تأیید شود. تا زمان تأیید رسمی، endpoint فرضی یا الگوریتم تأیید حدس زده نشود. SDK Android از طریق plugin معتبر Flutter یا Platform Channel Kotlin متصل شود.

### 8.4 Restore

- Restore فقط پس از ورود به حساب انجام شود.
- خریدهای فروشگاه با خریدهای Backend تطبیق داده شوند.
- اگر خرید معتبر به حساب دیگری متصل است، انتقال خودکار انجام نشود؛ سیاست پشتیبانی/اتصال حساب باید مشخص باشد.
- restore نباید خرید قبلی را دوباره شارژ یا entitlement مضاعف ایجاد کند.
- نتیجه restore باید تفکیک کند: restored، already-owned، expired، not-found، needs-support.

## 9. مدل تجاری و قواعد دسترسی

### 9.1 محصولات یک‌باره

نمونه:
- Self Confidence
- Deep Sleep
- Morning Energy
- Deep Focus

پس از تأیید خرید، دسترسی دائمی به محتواهای مرتبط ایجاد می‌شود. بازپرداخت یا revoke معتبر می‌تواند دسترسی را لغو کند؛ انقضای Premium روی این خریدها اثر ندارد.

### 9.2 اشتراک Premium

- اشتراک ماهانه و سالانه.
- دسترسی تا پایان بازه معتبر تأییدشده.
- تمدید، لغو، انقضا و بازپرداخت باید sync شوند.
- لغو تمدید خودکار لزوماً به معنی قطع فوری دسترسی نیست؛ تا پایان دوره پرداخت‌شده، دسترسی طبق وضعیت فروشگاه حفظ می‌شود.
- grace period فقط در صورت پشتیبانی رسمی فروشگاه اعمال شود.
- تاریخ انقضای ساعت دستگاه منبع حقیقت نیست.

### 9.3 الگوریتم مجوز دسترسی

برای درخواست محتوای پولی:
1. هویت user از JWT معتبر استخراج شود.
2. انتشار و فعال بودن content بررسی شود.
3. entitlement فعال و در بازه زمانی معتبر بررسی شود.
4. دسترسی مستقیم محصول یا دسترسی از طریق اشتراک بررسی شود.
5. در صورت مجاز بودن، محتوای مجاز یا signed URL برگردد.
6. در غیر این صورت پاسخ استاندارد 403 با code=access_required برگردد.

## 10. پنل مدیریت

پنل می‌تواند Flutter Web باشد و با همان پروژه Supabase کار کند؛ اما routeهای مدیریت فقط برای admin هستند. مخفی کردن منو یا صفحه، امنیت محسوب نمی‌شود.

### 10.1 ماژول‌ها

1. **Dashboard:** تعداد کاربران، کاربران فعال، فروش روزانه/ماهانه، اشتراک فعال و نرخ تبدیل مهمان به ثبت‌نام/خرید.
2. **Categories:** ساخت، ویرایش، مرتب‌سازی و انتشار دسته.
3. **Subcategories:** ساخت، ویرایش، مرتب‌سازی و انتشار زیردسته.
4. **Content:** ایجاد quote، mantra، audio و meditation؛ ویرایش متن، زبان، کاور و ترتیب؛ draft/published/archived؛ پیش‌نمایش.
5. **Audio Library:** آپلود، MIME، حجم و مدت؛ اتصال به content item؛ تعویض نسخه فایل و حذف کنترل‌شده.
6. **Products & Bundles:** ساخت بسته، اتصال محتوا با product_items، فعال/غیرفعال‌کردن محصول و نمایش SKU.
7. **Subscriptions:** مشاهده وضعیت، دوره‌ها و sync.
8. **Purchases & Transactions:** جست‌وجو با کاربر، SKU، شناسه تراکنش و وضعیت؛ مشاهده خطای verification؛ refund/revoke فقط با فرآیند مجاز و audit.
9. **Users:** پروفایل، وضعیت حساب و خریدها؛ عملیات پشتیبانی با audit.
10. **Notifications:** تعریف پیام، زمان‌بندی و segment کاربران.
11. **Audit Logs:** مشاهده تغییرات مدیریتی و عملیات حساس.

### 10.2 عملیات مدیریتی

- تمام عملیات حساس از Edge Function با بررسی role=admin عبور کنند.
- service_role فقط داخل Edge Function باشد.
- تغییر قیمت در پنل مدیریت نباید به‌تنهایی قیمت Myket را تغییر دهد؛ قیمت فروشگاه در پنل Myket مدیریت می‌شود و کاتالوگ باید با آن همگام باشد.
- حذف محصول دارای سابقه خرید ممنوع باشد؛ محصول غیرفعال شود.
- حذف محتوای خریداری‌شده به archive/soft-delete تبدیل شود تا سوابق خرید خراب نشود.

## 11. Cache، Offline و Realtime

### 11.1 Cache

- دسته‌ها و محتوای رایگان: cache محلی با زمان اعتبار و refresh.
- کاتالوگ محصول: cache کوتاه‌مدت؛ قیمت و وضعیت خرید نهایی از Backend/Store تأیید شود.
- محتوای پولی: cache فقط پس از احراز دسترسی.
- فایل صوتی دانلودشده: فقط در صورت پشتیبانی محصول، با کنترل دسترسی و سیاست حذف/انقضا.
- در نبود اینترنت، محتوای رایگان cacheشده قابل مشاهده باشد؛ خرید جدید یا اشتراک تا sync معتبر، از روی حدس فعال نشود.

### 11.2 Realtime

Realtime فقط برای نیازهای مشخص مانند تغییرات Library، وضعیت پردازش یا پنل مدیریت استفاده شود. برای صفحه‌های عادی subscription بی‌هدف و دریافت همه جداول ممنوع است. پس از reconnect، داده‌ها با query مرجع refresh شوند.

## 12. صوت و تجربه پخش

پلیر در feature مستقل پیاده شود و از صفحه جزئیات محتوا جدا باشد.

نیازمندی‌ها:
- streaming آنلاین
- پخش پس‌زمینه
- کنترل notification و lock screen
- play/pause/seek
- ادامه از آخرین موقعیت
- صف پخش
- سرعت پخش در صورت نیاز
- sleep timer
- مدیریت قطع شبکه و retry محدود
- مدیریت انقضای signed URL
- history و completed state
- جلوگیری از پخش هم‌زمان ناخواسته
- مدیریت lifecycle و audio focus سیستم‌عامل

دانلود آفلاین در فاز بعدی است. فایل پولی نباید صرفاً با پنهان‌کردن URL محافظت شود. حقوق نشر فایل‌های موسیقی، صدای طبیعت و گویندگی باید قبل از عرضه تأمین شود.

## 13. اعلان‌ها

- اعلان محلی برای یادآوری‌های زمان‌بندی‌شده دستگاه.
- Push برای پیام‌های سرور، کمپین‌ها و رویدادهای حساب.
- ذخیره preference و consent کاربر.
- زمان‌بندی بر اساس timezone کاربر.
- عدم ارسال اعلان تبلیغاتی بدون رضایت/مجوز لازم.
- ارسال انبوه از Edge Function یا سرویس ارسال مناسب؛ کلید سرویس ارسال در اپ قرار نگیرد.

## 14. خطاها، لاگ و مشاهده‌پذیری

کدهای خطای قراردادی پیشنهادی:
- unauthenticated
- invalid_request
- content_not_found
- content_unavailable
- access_required
- purchase_pending
- purchase_invalid
- purchase_already_processed
- subscription_expired
- rate_limited
- server_error

هر پاسخ خطا باید code پایدار و message قابل نمایش داشته باشد. جزئیات فنی فقط در log امن سرور ثبت شوند. داده حساس، رسید کامل، توکن یا اطلاعات احراز هویت در log عمومی چاپ نشود.

برای پرداخت، شناسه correlation/request id ثبت شود تا مسیر order تا verification و entitlement قابل پیگیری باشد.

## 15. تست و معیار پذیرش

### 15.1 Database و Security
- RLS روی همه جدول‌های exposed فعال باشد.
- مهمان نتواند داده کاربر دیگر را بخواند.
- کاربر نتواند user_id رکورد خود را به شخص دیگر تغییر دهد.
- کاربر نتواند entitlement یا purchase ایجاد/ویرایش کند.
- کاربر عادی نتواند endpoint مدیریتی را اجرا کند.
- فایل صوتی خصوصی بدون signed URL معتبر قابل دریافت نباشد.
- service_role در bundle اپ و repo وجود نداشته باشد.

### 15.2 Guest و Auth
- نصب تازه بدون ورود محتوای رایگان را دریافت کند.
- مهمان محتوای رایگان cacheشده را offline ببیند.
- ثبت‌نام/ورود/خروج و refresh session درست کار کند.
- داده مهمان فقط با رضایت به حساب منتقل شود.
- پس از ورود، داده حساب از دستگاه دیگر بازیابی شود.

### 15.3 Content
- مدیر دسته و زیردسته بسازد.
- مدیر متن و صوت ایجاد و منتشر کند.
- تغییر محتوا بدون انتشار نسخه جدید اپ قابل مشاهده باشد.
- draft برای کاربران عادی قابل مشاهده نباشد.
- pagination، مرتب‌سازی و فیلتر زبان درست کار کند.

### 15.4 Purchase و Subscription
- خرید موفق یک بسته فقط یک entitlement دائمی ایجاد کند.
- callback یا receipt تکراری دسترسی تکراری نسازد.
- خرید نامعتبر دسترسی ایجاد نکند.
- restore خرید معتبر را بازیابی کند.
- اشتراک منقضی‌شده دسترسی Premium را متوقف کند.
- خرید یک‌باره بعد از انقضای Premium باقی بماند.
- لغو تمدید، دسترسی دوره پرداخت‌شده را زودتر قطع نکند.
- refund/revoke معتبر، دسترسی را مطابق سیاست لغو کند.
- pending، cancel، timeout و قطع اینترنت تست شوند.

### 15.5 Audio
- صوت رایگان قابل پخش باشد.
- صوت پولی بدون entitlement قابل دریافت نباشد.
- signed URL منقضی‌شده درست refresh شود.
- پخش پس‌زمینه و کنترل notification کار کند.
- sleep timer و resume position تست شوند.

### 15.6 Admin
- نقش غیرمدیر هیچ عملیات مدیریتی را اجرا نکند.
- تمام تغییرات مدیریتی audit شوند.
- غیرفعال‌کردن محصول، سوابق خرید را حذف نکند.
- انتشار و آرشیو محتوا referenceها را خراب نکند.

## 16. نقشه راه پیاده‌سازی مرحله‌ای

هر فاز با تست و خروجی قابل تحویل بسته شود. شروع فاز بعدی نباید با خطای امنیتی بحرانی انجام شود.

### فاز 0 — ممیزی و تثبیت قرارداد
- بررسی تمام صفحات، Providerها، Repositoryها، مدل‌ها، اعلان‌ها و پخش صوت.
- فهرست قابلیت‌های فعلی که باید حفظ شوند.
- تعیین قرارداد Entity و mapping برای category/subcategory/content.
- بررسی assetها و مسیرهای صوت.
- تثبیت SKUهای Myket.
- **خروجی:** inventory، معماری نهایی، قرارداد API و تست‌های baseline.

### فاز 1 — Supabase Foundation
- ساخت Supabase project برای dev/staging/prod.
- راه‌اندازی Supabase CLI و migration workflow.
- تنظیم environment و secrets.
- ساخت schemaها، constraints، indexها و timestamp triggers.
- پیاده‌سازی Auth و profiles.
- فعال‌سازی RLS و تست نقش anon/authenticated/admin.
- **خروجی:** migrationهای قابل تکرار، Auth سالم و تست امنیت اولیه.

### فاز 2 — Content Backend
- ایجاد categories، subcategories، content_items و audio_assets.
- import داده‌های JSON با حفظ legacy_key.
- ایجاد bucketهای Storage و policyها.
- ایجاد queryهای فهرست، جزئیات و pagination.
- پیاده‌سازی cache و mapper در Flutter.
- جایگزینی LocalDataSource با RemoteDataSource و fallback مناسب.
- **خروجی:** محتوا از Backend مدیریت شود و انتشار نیازمند نسخه جدید اپ نباشد.

### فاز 3 — Guest و حساب کاربری
- مسیر مهمان بدون ثبت‌نام.
- ورود، ثبت‌نام، خروج و بازیابی حساب.
- نگهداری محلی favorites و progress مهمان.
- sync داده محلی پس از login با سیاست conflict روشن.
- پروفایل و تنظیمات کاربر.
- **خروجی:** مسیر مهمان و حساب کاربری بدون از دست‌رفتن داده.

### فاز 4 — Products و Entitlements
- ایجاد products و product_items.
- تعریف بسته‌های یک‌باره و Premium.
- پیاده‌سازی access resolver سمت سرور.
- ایجاد فروشگاه و جزئیات محصول.
- نمایش وضعیت قفل/باز بودن محتوا در Flutter.
- **خروجی:** کاتالوگ و منطق دسترسی آماده، بدون فعال‌سازی پرداخت واقعی.

### فاز 5 — Myket Billing
- مطالعه مستندات جاری Myket و انتخاب SDK/نسخه مناسب.
- پیاده‌سازی native bridge/plugin.
- ساخت order و developer payload.
- پیاده‌سازی verification سمت سرور.
- ثبت purchase و transaction به‌شکل idempotent.
- ایجاد entitlement پس از تأیید قطعی.
- پیاده‌سازی restore و تست با محیط/حساب تست فروشگاه.
- **خروجی:** خرید و بازیابی قابل اتکا.

### فاز 6 — Subscription Lifecycle
- ثبت شروع و دوره جاری اشتراک.
- sync وضعیت اشتراک از منبع معتبر Myket.
- مدیریت renew، cancel، expire، refund و revoke.
- grace period فقط در صورت پشتیبانی رسمی فروشگاه.
- پاک‌سازی/انقضای entitlementهای زمان‌دار.
- **خروجی:** Premium با چرخه عمر صحیح.

### فاز 7 — Audio Platform
- آپلود و مدیریت فایل‌ها از پنل.
- اتصال audio_assets به content_items.
- صدور signed URL بعد از access check.
- پیاده‌سازی background player، notification controls، resume و sleep timer.
- مدیریت خطا و انقضای لینک.
- **خروجی:** پخش امن و پایدار صوت رایگان و پولی.

### فاز 8 — Admin Panel
- احراز هویت و کنترل نقش مدیر.
- داشبورد و مدیریت دسته‌ها، محتوا و صوت.
- مدیریت محصولات و اتصال محتوا به بسته‌ها.
- مدیریت کاربران، خریدها و اشتراک‌ها.
- audit log و گزارش‌ها.
- **خروجی:** مدیریت روزمره محصول بدون تغییر مستقیم دیتابیس.

### فاز 9 — Notifications و Analytics
- تنظیمات اعلان کاربر و push.
- یادآوری‌های محلی.
- رویدادهای محصول و گزارش استفاده.
- قیف مهمان تا ثبت‌نام و خرید.
- **خروجی:** گزارش‌های قابل اتکا و اعلان‌های کنترل‌شده.

### فاز 10 — QA، امنیت و انتشار Myket
- تست end-to-end در دستگاه واقعی.
- تست خرید، restore، اشتراک، صوت و حالت offline.
- تست RLS و نفوذ به endpointها.
- بررسی عملکرد، pagination و مصرف Storage/Database.
- تنظیم backup، monitoring و alert.
- آماده‌سازی نسخه release، privacy policy و توضیحات فروشگاه.
- **خروجی:** نسخه قابل انتشار و چک‌لیست عملیاتی.

## 17. محیط‌ها و استقرار

سه محیط جدا توصیه می‌شود:
- Development: داده آزمایشی و کلیدهای dev.
- Staging: مشابه production و متصل به حساب/محیط تست فروشگاه در صورت فراهم بودن.
- Production: کاربران و خریدهای واقعی.

قواعد:
- schema فقط از migrationهای version-controlled تغییر کند.
- seed فقط برای داده نمونه و محیط غیرتولیدی باشد.
- secrets از environment/secrets manager تزریق شوند.
- پیش از production migration، backup و برنامه rollback مشخص باشد.
- Edge Functionها نسخه‌بندی و تست شوند.
- کلیدها، فایل env واقعی و رسیدهای تست در Git commit نشوند.

## 18. متغیرهای محیطی

نمونه نام متغیرها؛ مقادیر واقعی نباید در README یا Git قرار گیرند:

~~~env
SUPABASE_URL=
SUPABASE_PUBLISHABLE_KEY=
# فقط سمت سرور / Edge Function:
SUPABASE_SERVICE_ROLE_KEY=

MYKET_PUBLIC_KEY=
MYKET_SERVER_CREDENTIAL=
APP_ENV=
~~~

کلید عمومی فروشگاه و credentialهای سرور ماهیت متفاوت دارند. هر secret فقط در محیطی قرار گیرد که واقعاً به آن نیاز دارد. نام و روش استفاده از credentialهای Myket پس از بررسی مستندات جاری نهایی شود.

## 19. اصول غیرقابل مذاکره

1. هیچ پرداختی فقط با پاسخ Flutter موفق تلقی نمی‌شود.
2. هیچ entitlementی از کلاینت ساخته یا تمدید نمی‌شود.
3. هیچ service_role/secret key داخل Flutter قرار نمی‌گیرد.
4. تمام جدول‌های exposed دارای RLS و تست policy هستند.
5. محتوای پولی و صوت خصوصی بدون entitlement ارائه نمی‌شود.
6. خرید مستقل با انقضای اشتراک از بین نمی‌رود.
7. خرید و verification idempotent است.
8. حذف سوابق مالی ممنوع است؛ اصلاح با audit trail انجام می‌شود.
9. قیمت و SKU فروشگاه با Myket هماهنگ می‌ماند.
10. UI موجود بدون دلیل محصولی بازطراحی نمی‌شود.
11. قابلیت‌ها قبل از اعلام تکمیل، تست پذیرش دارند.
12. endpointها و جزئیات فروشگاه از مستندات رسمی جاری تأیید می‌شوند و حدس زده نمی‌شوند.

## 20. تعریف پایان پروژه

Mita زمانی از نظر Backend و محصول آماده انتشار است که:
- محتوای فعلی از دیتابیس و Storage مدیریت شود.
- مهمان محتوای رایگان را بدون حساب استفاده کند.
- کاربر با حساب علاقه‌مندی و پیشرفت را همگام کند.
- بسته‌های پولی و Premium در پنل مدیریت تعریف شوند.
- خرید Myket سمت سرور تأیید و idempotent ثبت شود.
- restore و چرخه عمر اشتراک درست عمل کند.
- صوت پولی فقط برای دارنده entitlement قابل دریافت باشد.
- مدیر بدون انتشار نسخه جدید اپ محتوا و محصولات را مدیریت کند.
- تست امنیت، پرداخت، صوت، offline و regression موفق باشند.
- مستندات استقرار و نگهداری تکمیل شده باشند.

## منابع رسمی

- Supabase Docs: https://supabase.com/docs
- Supabase Flutter: https://supabase.com/docs/reference/dart/introduction
- Supabase Auth: https://supabase.com/docs/guides/auth
- Supabase RLS: https://supabase.com/docs/guides/database/postgres/row-level-security
- Supabase Edge Functions: https://supabase.com/docs/guides/functions
- Supabase Storage: https://supabase.com/docs/guides/storage
- Myket Android Billing sample: https://github.com/myketstore/billing-sample-android

> پیش از شروع پیاده‌سازی هر قابلیت، نسخه جاری مستندات رسمی و محدودیت‌های پلن انتخاب‌شده بررسی شود. این سند قرارداد محصول و معماری است؛ جزئیات SDK و API فروشگاه ممکن است با نسخه‌های آینده تغییر کند.
