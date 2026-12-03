# Daftar El Cash (دفتر الكاش)

An Android application built with **Flutter** for managing daily financial transactions, e-wallet transfers, and customer credit/debt ledgers.

تطبيق أندرويد مبني باستخدام **Flutter** لإدارة المعاملات المالية اليومية، وحركات المحافظ الإلكترونية، وسجل الديون والآجل.

---

## Features | المميزات الرئيسية

### English
- **Daily Transactions Screen**: Record deposits and withdrawals with automatic calculation of today's profit and total transaction volume.
- **Credit & Debt Ledger**: Manage customer debts and credit accounts with full support for partial payments, search by name or note, and instant account statement sharing via WhatsApp.
- **Automatic Legacy Data Migration**: Automatically imports and migrates legacy data into a structured **SQLite** database.
- **Backup & Restore**: Full data backup and restore support in both **JSON** and **SQLite** formats.
- **Automated Signed Releases**: Signed Android APKs are automatically built and published to the **Releases** section via **GitHub Actions**.

### العربية
- **شاشة معاملات اليوم**: تسجيل عمليات الإيداع والسحب مع حساب ربح اليوم وإجمالي الحركات تلقائياً.
- **سجل الآجل والديون**: إدارة حسابات الديون والآجل مع دعم السداد الجزئي، والبحث بالاسم أو الملاحظة، ومشاركة كشف الحساب مباشرة عبر واتساب.
- **سحب واستيراد البيانات القديمة تلقائياً**: استيراد البيانات القديمة وتحويلها تلقائياً إلى قاعدة بيانات **SQLite**.
- **النسخ الاحتياطي والاسترجاع**: دعم كامل للنسخ الاحتياطي واستعادة البيانات بصيغتي **JSON** و **SQLite**.
- **نشر تلقائي للنسخ الموقعة**: بناء ونشر نسخ **APK** الموقعة تلقائياً عبر **GitHub Actions** في قسم **Releases**.

---

## Tech Stack | التقنيات المستخدمة

- **Flutter** & **Dart**
- **SQLite**
- **Android AccessibilityService**
- **GitHub Actions CI/CD**

---

## Installation | طريقة التحميل والتشغيل

### Download APK | تحميل التطبيق مباشرة
Download the latest signed APK from the **Releases** section of this repository and install it on your Android device.

قم بتحميل أحدث ملف **APK** موقع من قسم **Releases** في المستودع وتثبيته على جهاز الأندرويد الخاص بك.

### Build from Source | البناء من المصدر
1. **Install dependencies:**
   ```bash
   flutter pub get
   ```
2. **Build the APK:**
   ```bash
   flutter build apk
   ```
