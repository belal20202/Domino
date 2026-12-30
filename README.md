# دومنة العراق
## إعداد Firebase (مجاني ضمن حدود خطة Spark)
1. أنشئ مشروعاً في console.firebase.google.com
2. Authentication ← Sign-in method ← فعّل Anonymous
3. Realtime Database ← Create، ثم في Rules ضع:
   {"rules":{".read":"auth != null",".write":"auth != null"}}
4. انسخ Web API Key (من Project settings) ورابط قاعدة البيانات إلى config.gd

## بناء APK
ارفع كل الملفات (ومنها مجلد .github) إلى مستودع GitHub، ثم Actions ← Build APK ← نزّل domino-apk.

## ملاحظة
هذه القواعد للتجربة. قبل النشر للعامة شدّد القواعد وانقل توزيع القطع إلى خادم لمنع الغش.
