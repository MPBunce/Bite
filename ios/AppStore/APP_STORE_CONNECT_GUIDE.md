# App Store Connect: Field-by-Field Guide for Bite

Work through these pages in App Store Connect (appstoreconnect.apple.com → Apps → Bite).
**[Brackets]** = fill in yourself. Everything else can be pasted as-is or tweaked.

---

## 1. New App (the "+" → New App dialog)

| Field | Value |
|---|---|
| Platforms | iOS |
| Name | `Bite: Calorie Counter` *(30 chars max; must be unique on the App Store. If taken, try "Bite – Food & Macro Tracker")* |
| Primary Language | English (U.S.) |
| Bundle ID | `com.mpbunce.Bite` *(pick from dropdown)* |
| SKU | `bite-001` *(internal only, any unique text)* |
| User Access | Full Access |

---

## 2. App Information (left sidebar → General → App Information)

| Field | Value |
|---|---|
| Subtitle | `Food diary, macros & barcodes` |
| Category: Primary | Health & Fitness |
| Category: Secondary | Food & Drink |
| Content Rights | "No, it does not contain, show, or access third-party content" is **not** right: Bite shows food data from Open Food Facts and USDA. Choose **"Yes, it contains third-party content"** and confirm you have the rights. Open Food Facts is open data (ODbL) and USDA data is public domain. |
| Age Rating | Click **Edit** and answer the questionnaire honestly. For Bite, every content category is **None/No**: no violence, no mature content, no gambling, no user-generated content, no unrestricted web access. Expected result: **4+**. If it asks about health or wellness topics, describe Bite as calorie and nutrition tracking. |

---

## 3. Pricing and Availability

| Field | Value |
|---|---|
| Price | **Free** (USD 0.00) |
| Availability | All countries/regions *(or start with just your country)* |
| Tax Category | App Store software (default) |

---

## 4. App Privacy

**Privacy Policy URL (required):** `[https://your-site/bite/privacy]`
→ Publish `AppStore/PRIVACY_POLICY.md` first. Free options: GitHub Pages, a public Notion page, Carrd, or your own site.

**Data Collection:** click **Get Started** and answer:

> "Do you or your third-party partners collect data from this app?" → **No, we do not collect data from this app**

Why that's accurate for Bite: there are no accounts, analytics or ads, and the developer has no server. Diary and Health data stay on the device and in the user's own private iCloud, which Apple doesn't count as you collecting it. Food searches go to Open Food Facts and USDA in real time with no identifiers.
*(If you want to be extra cautious, you could instead declare "Search History → App Functionality → Not linked to identity → Not used for tracking." Either is defensible; "No" is the common choice for apps like this.)*

---

## 5. Version page (iOS App → 1.0 Prepare for Submission)

### Screenshots
All files are in `AppStore/Screenshots/`, opaque PNGs at Apple's exact sizes. Upload in order 1 → 6.

| App Store Connect slot | Folder | Size |
|---|---|---|
| iPhone 6.9" Display (required) | `6.9-inch/` | 1320 × 2868 |
| iPhone 6.5" Display | `6.5-inch/` | 1284 × 2778 |
| iPhone 6.1" / 6.3" Display | `6.3-inch/` | 1206 × 2622 |
| iPad 13" Display | `iPad-13-inch/` | 2064 × 2752 |

**About iPad:** Bite is currently **iPhone-only**, so once build 1.0 is attached, App Store Connect should stop requiring iPad screenshots. The iPad set shows the iPhone app framed on an iPad-sized canvas. Use it only if App Store Connect insists, because Apple prefers screenshots of the app actually running on that device. For a real iPad listing, add native iPad support first and retake these.

### Promotional artwork (App Store featuring)
| Asset | File | Size |
|---|---|---|
| Header | `Promotional/header-5244x2950.png`, `header-3840x2560.png`, `header-1920x1280.png` | 5244 × 2950, 3840 × 2560, 1920 × 1280 |
| Search results | `Promotional/search-results-3840x1646.png` | 3840 × 1646 |

All key content sits inside the central ~84% so edge cropping won't cut anything important.

**Regenerating:** `cd AppStore/Screenshots && swift make_assets.swift .` rebuilds every set from `raw/`.

### Text
| Field | Value |
|---|---|
| Promotional Text *(170, editable anytime)* | `Every tracking tool, free. Scan barcodes, search millions of foods, hit your macros and sync with Apple Health. No ads, no accounts.` |
| Description | Copy the **Description** section from `AppStore/APP_STORE.md` |
| Keywords *(100)* | `calorie,counter,macro,diet,food,tracker,nutrition,weight,loss,barcode,protein,keto,meal,log,fitness` |
| Support URL *(required)* | `[https://your-site/bite/support]`. A simple page with a contact email is enough (template below). |
| Marketing URL | *(optional)* `[https://your-site/bite]` |
| Version | `1.0` |
| Copyright | `2026 [Your Name]` |

### Build
After the upload finishes processing (10–30 min), click **Add Build** and pick **1.0 (1)**.
If asked about **encryption**: the build already declares it uses only exempt encryption (standard HTTPS), so you shouldn't be asked.

### App Review Information
| Field | Value |
|---|---|
| Sign-in required | **No** |
| Contact First / Last Name | `[Your first name]` / `[Your last name]` |
| Phone | `[Your phone]` |
| Email | `[Your email]` |
| Notes | Paste the block below |

```
No account or login is needed.

• Apple Health: Me → Connections → Apple Health. Bite writes nutrition, water and
  body weight, and reads workouts and body weight. All data stays on device / in
  the user's iCloud.
• Barcode scanner: Dashboard → + → Scan Barcode. On a device without a camera use
  "Enter Code" and try 5449000000996.
• Bite Plus (one-time in-app purchase, com.mpbunce.Bite.plus) unlocks Reports,
  weekday calorie goals and CSV export: Me → Bite Plus.
• Food data comes from USDA FoodData Central (public domain) and Open Food Facts
  (open data).
```

### Version Release
**Manually release this version**, so you choose the launch moment after approval.

---

## 6. In-App Purchase (Monetization → In-App Purchases → "+")

| Field | Value |
|---|---|
| Type | **Non-Consumable** |
| Reference Name | `Bite Plus` |
| Product ID | `com.mpbunce.Bite.plus` *(must match exactly)* |
| Price | $4.99 |
| Display Name | `Bite Plus` |
| Description | `Reports, weekday calorie goals and CSV export. One-time purchase.` |
| Review Screenshot | Screenshot of the Bite Plus paywall (Me → Bite Plus → any row while not unlocked) |
| Family Sharing | On *(recommended for a one-time purchase)* |

Then, on the version page, under **In-App Purchases**, add **Bite Plus** so it's reviewed with 1.0.

---

## 7. Support page template (paste into any simple website)

```
Bite: Support

Need help or found a bug? Email [your-email] and I'll get back to you.

Common questions
• Where's my data? On your iPhone, and in your private iCloud if iCloud Sync is on
  (Me → Connections).
• How do I restore Bite Plus? Me → Bite Plus → any row → Restore Purchase.
• How do I connect Apple Health? Me → Connections → Apple Health.
• Delete my data? Delete the app. For iCloud data: Settings → [your name] →
  iCloud → Manage Account Storage → Bite.

Privacy policy: [link]
```

---

## 8. Before you press "Submit for Review"
- [ ] App record created and build 1.0 (1) uploaded and selected
- [ ] Privacy Policy URL and Support URL live
- [ ] Screenshots uploaded (6.9")
- [ ] Bite Plus IAP created and attached to the version
- [ ] USDA key swapped from `DEMO_KEY` (Bite/Data/APIKeys.swift), then upload a new build (1.0 (2))
- [ ] Tested iCloud sync on a real device, then **CloudKit Console → Deploy Schema Changes to Production**
- [ ] Tested on TestFlight on your own iPhone
