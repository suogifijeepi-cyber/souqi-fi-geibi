# سوقي في جيبي

تطبيق سوق إلكتروني عربي للبيع والشراء داخل السودان، مبني باستخدام Flutter وSupabase.

## ما تم بناؤه
- تهيئة Supabase داخل تطبيق Flutter باستخدام Project URL ومفتاح publishable العام.
- إنشاء حساب بالبريد الإلكتروني وكلمة المرور وتسجيل الدخول وتسجيل الخروج.
- حفظ الاسم الظاهر للمستخدم في جدول `profiles`.
- عرض أحدث الإعلانات المنشورة والبحث بالعنوان.
- إنشاء إعلان مع السعر والحالة والقسم والمدينة.
- استخدام جلسة Supabase الحالية وسياسات Row Level Security الموجودة في قاعدة البيانات.

## قاعدة البيانات
المشروع مرتبط بمشروع Supabase الحالي. الجداول الموجودة تشمل:
`cities`, `categories`, `profiles`, `listings`, `listing_images`, `favorites`, `conversations`, `messages`, `subscriptions`, `featured_ads`, `payment_submissions`, `reports`.

تم تفعيل RLS على الجداول العامة. لا تضع أبداً مفتاح `service_role` أو أي secret key داخل تطبيق الهاتف. المفتاح العام publishable الموجود في تطبيق العميل مخصص للاستخدام العام ويجب أن تقترن طلباته بسياسات RLS.

## تشغيل التطبيق محلياً
1. ثبّت Flutter SDK.
2. من جذر المستودع شغّل:
   ```bash
   flutter create --platforms=android --project-name souqi_fi_geibi .
   flutter pub get
   flutter run
   ```
3. إذا كان تأكيد البريد الإلكتروني مفعّلاً في Supabase، أكّد البريد قبل تسجيل الدخول.

## بناء APK
يوجد GitHub Actions workflow باسم **Build Android APK**. بعد تشغيله بنجاح، افتح تبويب Actions في GitHub، واختر آخر تشغيل، ثم نزّل artifact باسم `souqi-fi-geibi-debug-apk`.

## الحالة
هذه نسخة تأسيسية قيد التطوير. رفع صور الإعلانات والمفضلة والمحادثات وإدارة الحساب ولوحة الإدارة ستضاف في مراحل لاحقة. لم يتم بعد اختبار APK على جهاز فعلي.
