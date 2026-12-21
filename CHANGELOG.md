# تاریخچه تغییرات باگت (Baguette Changelog)

---

## [0.4.4] - 2026-12-21

### فارسی
- بازچینی خانه و گزارش‌ها، انتخاب ماه و سال و تب‌های درآمد و مخارج در تراکنش‌ها.
- بودجه‌های جمع‌وجور با فیلتر دوره، انتخاب کشویی دسته و نمایش دسته‌های فعال کاربر.
- ورود چهارخانه‌ای رمز با تأیید خودکار و بازگشت رنگ‌های کرمی و زرد.
- زبان انگلیسی همراه با چیدمان چپ‌چین، تقویم میلادی و گزارش PDF انگلیسی.
- خواندن صفحه‌بندی‌شدهٔ پیامک‌ها، تشخیص و مرتب‌سازی حساب‌های بانکی و همگام‌سازی هنگام بازبودن برنامه و بازگشت به آن. عملکرد روی گوشی شیائومی هنوز با دستگاه واقعی تأیید نشده است.
- حفظ تقویم برنامه‌های تکرارشوندهٔ قبلی در مهاجرت دیتابیس و نمایش powered by camros.

### English
- Reorganize Home and Reports, add month/year selection and income/expense transaction tabs.
- Compact budget rows with cadence filters, a collapsed category selector and user-selected categories.
- Four-cell PIN entry with automatic submission and the restored cream/yellow palette.
- English interface, left-to-right layout, Gregorian calendar and English PDF reports.
- Paginated SMS reading, automatic bank account discovery and ranking, and foreground/resume sync. Physical Xiaomi device verification remains pending.
- Preserve existing recurring-plan calendars during database migration and update the Camros credit.

## [0.4.3] - 2026-12-12

- گیت‌هاب اکشن پیش از انتشار، امضای APK را با نسخهٔ ۰٫۴٫۰ مقایسه می‌کند. برای مهاجرت از ۰٫۳٫۴، ابتدا از تنظیمات همان نسخه پشتیبان JSON بگیرید. بعد از نصب ۰٫۴٫۲ پشتیبان را بازیابی کنید.
- GitHub Actions verifies the APK against the v0.4.0 signing certificate before publishing. To migrate from v0.3.4, export a JSON backup from its settings before uninstalling it, then restore the backup in v0.4.3.

## [0.4.0] - 2026-12-12

### فارسی (Persian)
- حفظ صفحه و اطلاعات فرم‌ها هنگام قفل و باز شدن برنامه و اصلاح عمر کنترلرهای فرم هنگام بسته شدن پنجره‌ها، همراه با تست بازگشت خطا.
- امضای ثابت انتشار با کلید اختصاصی محفوظ در GitHub Secrets برای نصب آپدیت‌های بعدی. امضای نسخهٔ ۰.۳.۴ متفاوت است و جابه‌جایی از آن نیاز به پشتیبان JSON و بازیابی دارد.
- ذخیرهٔ اتمیک نمک و هش رمز ورود و تست ثبت، تغییر، غیرفعال‌سازی رمز و پذیرش رقم‌های فارسی.
- اعتبارسنجی ساخت واقعی PDF فارسی و تثبیت نسخهٔ سازگار کتابخانهٔ تصویر. اصلاح محاسبهٔ ماندهٔ آغاز ماه برای انتقال‌ها و حساب‌های حذف‌شده با تست بازگشت خطا.
- بازطراحی روشن با کارت‌های شیشه‌ای، پالت سبز، فونت آزاد وزیرمتن و سلسله‌مراتب خواناتر مبلغ‌ها و عنوان‌ها.
- آنبوردینگ مرحله‌ای با انتخاب دسته‌های دلخواه، روز شروع ماه مالی و رمز چهاررقمی. امکان تغییر دسته‌های فعال و قفل از تنظیمات.
- ذخیرهٔ هش رمز با PBKDF2 و نمک تصادفی، محدودیت تلاش ناموفق و قفل هنگام خروج از برنامه. داده‌های مالی در SQLCipher رمزگذاری می‌شوند. پشتیبان قابل انتقال با AES-GCM و رمز مستقل ساخته می‌شود.
- پروفایل‌های مالی مستقل، حساب بانکی، کارت و پول نقد. اصلاح جهت فلش‌های ماه و پشتیبانی از نمایش و انتخاب تاریخ شمسی و میلادی.
- بودجهٔ روزانه، هفتگی، ماهانه و سالانه با پیش‌فرض ماهانه، انتقال ماندهٔ مثبت به دورهٔ بعد و پیشنهاد خرج روزانه بر اساس سه ماه قبل. هشدار نزدیک شدن به ۸۰٪ و تمام شدن بودجه.
- نمایش ماندهٔ حساب‌ها در آغاز ماه، پول آزاد روزانه، دارایی خالص و نرخ پس‌انداز. جای بنر استاندارد در صفحهٔ اصلی.
- ارزش‌گذاری مقدار دلار و وزن طلای ۱۸ عیار با API رایگان NerkhAra، نمایش زمان نرخ و وضعیت قدیمی یا قطع اتصال، و معادل دلاری درآمد و خرج با نرخ فعلی. منبع هر ده دقیقه به‌روز می‌شود.
- نمودارهای مستقل خرج، درآمد و مبالغ سرمایه‌گذاری در بازه‌های سه‌ماهه، شش‌ماهه و سالانه، تحلیل خرج‌های انتخابی، مرور و تأیید خرج‌های ماه و خروجی PDF فارسی.
- برنامه‌های مالی برای قسط، چک، اجاره، قبض، حقوق پیش‌بینی‌شده، سررسید کارت اعتباری، یادآوری دلخواه، پروژه، سفر و هدف پس‌انداز. ثبت دریافت یا پرداخت، ساخت موعد بعدی و اتصال قسط به بدهی بدون دوباره‌شماری.
- اعلان‌های محلی سررسید و مرور ماه با بازیابی پس از راه‌اندازی گوشی. ساعت دقیق به مجوز سیستم‌عامل وابسته است.
- نادیده گرفتن تراکنش در گزارش‌ها، تقسیم یک خرج بین چند دسته، برچسب سرمایه‌گذاری و پیشنهاد ثبت دوبارهٔ خرج‌های تکراری.
- ورود اتمیک و تکرارپذیر پیامک، تطبیق محافظه‌کارانهٔ حساب‌ها و تشخیص انتقال «این جیب به اون جیب» با شواهد کارت مقصد. رسید واریز دیرتر به همان انتقال متصل می‌شود.
- پیاده‌سازی اتصال Google Drive برای پشتیبان رمزگذاری‌شده و سینک هنگام باز بودن برنامه با تشخیص تعارض. Google Sheets با تأیید کاربر خروجی خوانا و قابل ویرایش می‌سازد و بازیابی آن پیش از جایگزینی اعتبارسنجی می‌شود.
- اتصال واقعی گوگل به کلاینت OAuth وب و اندروید، SHA-1 نسخهٔ نصب‌شده و فعال بودن APIها در پروژهٔ Google Cloud نیاز دارد. به دلیل در دسترس نبودن این پروژه، ورود و سینک واقعی با حساب گوگل در این نسخه آزمایش نشده‌اند.
- مهاجرت دیتابیس نسخهٔ ۳ به ۴ با حفظ داده‌ها، تست‌های محاسبات و امنیت پشتیبان، بررسی چیدمان باریک و فلش‌های راست‌چین، و تحلیل و تست خودکار پیش از ساخت APK در GitHub Actions.

### English
- Preserve navigation and draft forms across app locking, and keep dialog controllers alive until closing transitions finish, with regression tests.
- Sign CI releases with a persistent dedicated key stored in GitHub Secrets. Version 0.3.4 used a different certificate and requires JSON backup and restore for this one-time transition.
- Refresh the interface with frosted glass cards, a soft green palette, bundled Vazirmatn fonts and clearer financial typography.
- Pin release builds to the locally verified Flutter 3.47.9 toolchain.
- Pin the image dependency compatible with PDF's archive APIs and test real Persian PDF generation. Reuse account-balance calculations for opening balances, including transfers involving archived accounts.
- Add category selection, fiscal month start and PIN setup to onboarding, with persistent lockout and encrypted portable backups.
- Add isolated financial profiles, flexible budget periods, positive rollover, historical daily allowances and budget threshold alerts.
- Add opening balances, savings rate, live-source USD and 18k gold valuation with timestamps and stale/offline states, separate financial trends and Persian PDF reports.
- Add installment, check, rent, bill, expected salary, credit-card and custom reminders, linked debt payments, recurring due dates, event budgets and savings goals.
- Add ignored and split expenses, investment classification, recurring expense suggestions, monthly review and a home banner slot.
- Make SMS import atomic and deduplicated, require stronger evidence for internal transfers and attach delayed incoming receipts to existing transfers.
- Implement encrypted Drive snapshots and foreground synchronization with conflict detection, plus opt-in editable Sheets export and validated restore. Google authentication requires an externally configured OAuth project and could not be verified against a real account for this release.
- Preserve existing records with database schema v4 and run analysis, regression tests and APK builds in GitHub Actions.

---
## [0.3.4] - 2026-11-24

### فارسی (Persian)
- **جملات رندوم در صفحه ورود (Splash):** نمایش تصادفی یکی از ۱۷ جمله مالی/طنز زیر لودینگ در هر بار ورود به برنامه.
- **خلوت‌تر شدن صفحه اصلی:** حذف کامل باکس نقل‌قول از صفحه خانه (`HomePage`).

### English
- **Random Splash Screen Quotes:** Displays one of 17 witty financial quotes randomly on the splash screen before entering the app.
- **Cleaner Home Screen:** Removed the quote card from `HomePage`.

---

## [0.3.3] - 2026-11-24

### فارسی (Persian)
- **بازطراحی کامل لیست دسته‌های خرج و درآمد:** جایگزینی دسته‌های پیش‌فرض با ۲۳ دسته خرج جدید و ۹ دسته درآمد جدید، مرتب‌شده از دسته‌های عمومی‌تر و پرکاربردتر در ابتدا و مهاجرت امن دیتابیس (نسخه ۳).
- **مرتب‌سازی هوشمند دسته‌ها بر اساس تکرار انتخاب:** افزایش خودکار اولویت دسته‌هایی که کاربر بیشتر در تراکنش‌ها انتخاب می‌کند در منوی تعیین دسته و فرم ثبت تراکنش.
- **برچسب‌های «واجب / انتخابی / لذت از زندگی»:** تغییر برچسب «غیرضروری» به «انتخابی»، نمایش برچسب روی ردیف خرج‌ها با امکان تغییر سریع یک‌لمسی، و افزودن فیلتر بر اساس برچسب در صفحه تراکنش‌ها و نمودار دسته‌های صفحه گزارش همراه با کارت تحلیل اهمیت خرج.

### English
- **Revamped Expense & Income Categories:** Replaced default categories with 23 expense and 9 income categories ordered from general/everyday items first, with safe DB v3 migration.
- **Frequency-Based Category Ordering:** Categories dynamically sort higher in pickers and transaction forms based on how often the user selects them.
- **Necessity Tags & Filters (واجب / انتخابی / لذت از زندگی):** Renamed "غیرضروری" to "انتخابی", added quick 1-tap tag badges on expense items and details, and added necessity breakdown & interactive filtering in Transactions and Reports.

---

## [0.3.1] - 2026-11-24

### فارسی (Persian)
- **آیکون رسمی باگت (Adaptive Icon):** طراحی و جایگزینی آیکون پیش‌فرض اپلیکیشن با آیکون تطبیقی مدرن اندروید شامل پس‌زمینه کرم گرم و لایه رویی شفاف در محدوده امن (Safe Zone) بدون بریدگی در ماسک‌های دایره و Squircle.
- **پشتیبانی از آیکون تک‌رنگ (Material You):** افزودن لایه Monochrome در `mipmap-anydpi-v26` برای هماهنگی آیکون با تم والپیپر در اندروید ۱۳ و بالاتر.
- **نسخه Legacy و منابع `assets/icons`:** تولید تمام سایزهای `mipmap` و `drawable` با `flutter_launcher_icons` و تنظیم نسخه `0.3.1+4`.

### English
- **Modern Adaptive Launcher Icon:** Replaced the default Flutter icon with a modern Android Adaptive Icon featuring a warm cream background and a clean foreground centered in the launcher safe zone to prevent clipping on circle/squircle masks.
- **Material You Monochrome Icon:** Added a monochrome layer (`ic_launcher_monochrome`) for Android 13+ themed icon support.
- **Legacy Icon & Assets:** Generated all `mipmap-*` and `drawable-*` resources via `flutter_launcher_icons` and bumped app version to `0.3.1+4`.

---

## [0.3.0] - 2026-11-22

### فارسی (Persian)
- **تشخیص هوشمند بلوبانک:** شناسایی دقیق پیامک‌های بلوبانک با واژه «بلو» جهت ورود خودکار تراکنش‌ها بدون خطا.
- **پشتیبانی سراسری از بانک‌های کشور:** افزودن ده‌ها بانک و نئوبانک ایرانی (ویپاد، آبانک، توبانک، باجت، ملی، ملت، سامان و...) برای استخراج خودکار مبالغ و کارت‌ها.
- **انتقال بین حساب‌ها (این جیب به اون جیب):** ثبت انتقال پول میان حساب‌های خود شخص بدون تاثیر در مخارج و درآمدهای ماهانه و حفظ کامل لاگ و بالانس هر حساب.
- **تشخیص خودکار جفت‌پیامک‌های انتقال:** تجمیع هوشمند دو پیامک واریز و برداشت هم‌مبلغ در یک تراکنش انتقال داخلی.
- **دکمه تبدیل دستی به انتقال:** امکان تبدیل هر تراکنش به «این جیب به اون جیب» با یک لمس در صفحه جزئیات تراکنش.
- **دکمه «+ دسته جدید» در منوی سریع:** ساخت فوری دسته جدید با نام و ایموجی دلخواه از درون شیت انتخاب دسته و اختصاص آنی به تراکنش.
- **دکمه متنی «وارد کردن تراکنش از sms ها»:** اضافه شدن دکمه اختصاصی در بالای صفحه تراکنش‌ها برای استعلام و ثبت سریع پیامک‌ها.
- **اصلاح جهت فلش‌های تقویم:** تنظیم حرکت ماه بعد (فلش راست) و ماه قبل (فلش چپ) متناسب با چیدمان زبان فارسی و راست‌چین.

### English
- **Smart BluBank Detection:** Accurately recognizes BluBank SMS using the "بلو" (Blu) keyword for seamless auto-import.
- **All Iranian Banks Support:** Added parsing support for all major Iranian banks & neo-banks (Wepod, Abank, Tobank, Bajet, Mellat, Melli, Saman, etc.).
- **Internal Transfers (Pocket-to-Pocket):** Transfers between own accounts update account balances without affecting monthly expense/income totals.
- **Automatic Transfer Pair Matching:** Automatically merges matching withdrawal and deposit SMS into a single internal transfer transaction.
- **Manual Convert to Transfer:** One-tap button in transaction details to convert any transaction into an internal transfer.
- **New Category (+) Button:** Create and immediately assign a new category with custom emoji and name directly from the quick category picker.
- **Dedicated SMS Import Button:** Prominent "وارد کردن تراکنش از sms ها" button in transactions top bar for 1-tap SMS reading.
- **RTL Month Pager Fix:** Fixed month navigation arrow directions for right-to-left layout (Right = Next month, Left = Previous month).

---

## [0.2.0] - 2026-11-21

### فارسی (Persian)
- **ورود خودکار پیامک‌های بانکی:** خواندن خودکار پیامک‌های بانکی و استخراج مبلغ، نوع تراکنش، تاریخ شمسی و شماره کارت.
- **دسته‌بندی اختیاری (Blank):** خالی ماندن فیلد دسته‌بندی برای انتخاب دلخواه توسط کاربر همراه با برچسب تعیین دسته در لیست.
- **جلوگیری از ثبت تکراری:** ذخیره شناسه پیامک‌ها در جدول دیتابیس `imported_sms` جهت جلوگیری از ثبت مجدد.
- **تاریخ دقیق در ماه مالی:** قرارگیری هر تراکنش در ماه مالی متناظر با تاریخ وقوع پیامک.

### English
- **Automatic Bank SMS Import:** Automatically reads incoming banking SMS and parses amount, transaction type, Shamsi date, and card number.
- **Blank Category by Default:** Keeps category blank upon import, allowing users to categorize easily with a visible tag.
- **Duplicate Prevention:** Stores processed SMS IDs in `imported_sms` database table to prevent re-importing.
- **Exact Financial Month Placement:** Places imported transactions in their respective financial month based on SMS timestamp.

---

## [0.1.0] - 2026-11-09

### فارسی (Persian)
- **راه‌اندازی اولیه اپلیکیشن:** انتشار نسخه اولیه MVP با دیتابیس امن رمزنگاری‌شده (SQLCipher)، تقویم شمسی و شناسایی باگ‌های ولخرجی.

### English
- **Initial MVP Release:** First release with encrypted local database (SQLCipher), Persian solar calendar, and spending leak detection.
