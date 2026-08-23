# FixKaro Google Play Store Submission & Data Safety Checklist

---

## 1. Store Listing Information
- **Application Name**: FixKaro — Home Services & On-Demand Repair
- **Short Description**: Book trusted local professionals for home repairs, AC servicing, plumbing, and electrical works.
- **Full Description**: FixKaro is India's leading home-services platform connecting users with verified technicians and specialists. Features include real-time tracking, transparent pricing, 30-day service warranty, and secure digital payments.
- **Application Category**: House & Home / Lifestyle
- **Content Rating**: Everyone (PEGI 3 / ESRB Everyone)
- **App Support Email**: `support@fixkaro.in`
- **Privacy Policy URL**: `https://fixkaro.in/privacy-policy`

---

## 2. Google Play Data Safety Form Declarations
- **Data Collected**:
  1. **Personal Information**: Name, Phone Number, Email Address (For user authentication & booking contact).
  2. **Location Data**: Approximate Location / Pincode (For service availability & technician dispatch).
  3. **Financial Info**: Payment history & transaction IDs (Processed securely via Razorpay PCI-DSS Level 1 gateway).
- **Data Security**:
  - All data is encrypted in transit over HTTPS (TLS 1.3).
  - Users can request account and data deletion via `support@fixkaro.in`.

---

## 3. Target SDK & Android Compliance Requirements
- **Target SDK Version**: 34+ (Android 14)
- **Min SDK Version**: 21 (Android 5.0 Lollipop)
- **64-bit Architecture Compliance**: Verified via Flutter engine.
- **Release Build Command**:
  ```bash
  flutter build appbundle --release --obfuscate --split-debug-info=build/app/outputs/symbols
  ```

---

## 4. Closed Testing Track Protocol
1. Upload `.aab` (Android App Bundle) file to **Internal Testing / Closed Testing** track in Google Play Console.
2. Invite minimum 20 opt-in testers for 14 consecutive days (Google Play Developer Requirement for personal developer accounts).
3. Verify test purchase orders via Google Play Sandbox / Razorpay Test Mode.
4. Promote build to **Production Track**.
