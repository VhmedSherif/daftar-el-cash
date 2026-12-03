# دفتر الكاش (Daftar El Cash v2)

تطبيق أندرويد مبني بإطار **Flutter** وقاعدة بيانات **SQLite** المحلية لإدارة المعاملات النقدية اليومية (إيداع وسحب وحساب الأرباح) وسجل الآجل والديون للعملاء مع النسخ الاحتياطي ونقل البيانات التلقائي.

## هيكل المشروع القياسي

```text
daftar-el-cash/
├── .github/workflows/build_apk.yml   # فحص الكود وتشغيل اختبارات الوحدة وبناء APK موقّع عبر GitHub Secrets
├── android/                          # مشروع أندرويد الأصلي (Kotlin DSL + MainActivity + LegacyExtractorService)
├── lib/
│   ├── main.dart                     # نقطة الدخول وثيم التطبيق (RTL)
│   ├── models/                       # نماذج المعاملات والديون وحزم النسخ الاحتياطي
│   ├── data/cash_database.dart       # طبقة SQLite بمعاملات ذرية (Transactions) وفهارس محسنة
│   ├── services/                     # جسر MethodChannel ومحلل الشاشات والنصوص الذكي
│   ├── utils/                        # تنسيق الأرقام بالقروش واستخراج أرقام الهواتف المصرية لواتساب
│   └── ui/                           # الشاشة الرئيسية والتبويبات الأربعة المفصولة
├── test/
│   ├── unit/                         # اختبارات الوحدة للحسابات والمحلل وقاعدة البيانات (sqflite_common_ffi)
│   └── widget/                       # اختبارات الواجهة والتنقل
└── tool/generate_icons.py            # أداة توليد أيقونات التطبيق بدقة عالية
```

## إعداد التوقيع الآمن في GitHub Secrets

لحماية التحديثات ومنع تسريب مفتاح التوقيع في المستودع العام، أضف الأسرار الأربعة التالية في **Settings -> Secrets and variables -> Actions**:

1. `KEYSTORE_BASE64`: ناتج تحويل ملف `release-keystore.jks` إلى Base64 بدون فواصل أسطر.
2. `KEYSTORE_PASSWORD`: كلمة مرور ملف الـ Keystore.
3. `KEY_ALIAS`: اسم المفتاح داخل الـ Keystore.
4. `KEY_PASSWORD`: كلمة مرور المفتاح.

## التشغيل والاختبار محلياً

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
