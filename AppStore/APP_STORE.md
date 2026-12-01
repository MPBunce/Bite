# App Store Listing: Bite

Draft copy for App Store Connect. Fill in the [BRACKETS] and adjust anything that doesn't sound like you.

## Name & subtitle
- **Name (30 chars):** Bite: Calorie Counter
- **Subtitle (30 chars):** Food diary, macros & barcodes

## Promotional text (170 chars, can change anytime)
Every tracking tool, free. Scan barcodes, search millions of foods, hit your macros and sync with Apple Health. No ads, no accounts.

## Description
Bite makes counting calories quick and calm. Log a meal in seconds, see exactly how much you have left, and watch your progress add up.

EVERYTHING YOU NEED, FREE
• Food diary by meal with calories, carbs, fat and protein
• Barcode scanner for packaged foods
• Search generic foods (USDA) and millions of products (Open Food Facts)
• Saved meals, "copy from yesterday" and recipes
• Log by servings or grams
• Exercise, water and weight tracking
• Progress charts and a daily streak
• Apple Health sync, reminders, and Home & Lock Screen widgets
• Siri: "Log water in Bite" or "How many calories do I have left in Bite?"
• iCloud sync across your devices
• Personalized calorie goal from your body, activity and pace
• Pounds or kilograms, cups, fluid ounces or milliliters
• Dark mode

BITE PLUS (ONE-TIME PURCHASE, NO SUBSCRIPTION)
• Reports: monthly and yearly trends, top calorie sources, goal hit rate and best streak
• Different calorie goals for each day of the week
• Export your data to CSV

PRIVATE BY DESIGN
No ads. No accounts. No tracking. Your diary stays on your device and in your own iCloud.

Bite is not a medical device. Talk to a healthcare professional before starting a diet.

## Keywords (100 chars, comma-separated, no spaces after commas)
calorie,counter,macro,diet,food,tracker,nutrition,weight,loss,barcode,protein,keto,meal,log,fitness

## Category
- Primary: Health & Fitness
- Secondary: Food & Drink

## Age rating
4+ (no objectionable content)

## App Privacy (the "nutrition label")
Bite has no accounts, analytics or ads, and the developer receives no user data. Answer **"Data Not Collected"** unless you add analytics or a server later.
- Health data, diary data: stored on device and in the user's own private iCloud. Apple doesn't count that as "collected" by you.
- Food searches and barcodes go to Open Food Facts and USDA in real time with no identifiers. Review Apple's definition of "collect" and decide whether to disclose "Search History" to be conservative.
- **Privacy Policy URL:** required (health data). Host `PRIVACY_POLICY.md` somewhere public (GitHub Pages, Notion, your site) and paste the link.

## In-App Purchase
- **Type:** Non-Consumable
- **Reference name:** Bite Plus
- **Product ID:** `com.mpbunce.Bite.plus` (must match exactly)
- **Price:** $4.99 (Tier 5)
- **Display name:** Bite Plus
- **Description:** Reports, weekday calorie goals and CSV export.
- **Review screenshot:** a screenshot of the Bite Plus paywall (Me → Bite Plus → any row)

## App Review notes
- No login required.
- Apple Health: Me → Connections → Apple Health. Writes nutrition, water and weight; reads workouts and weight.
- Barcode scanner: Dashboard → + → Scan Barcode. Try 5449000000996 (Coca-Cola) with "Enter Code".
- Bite Plus can be tested with the sandbox IAP on the paywall (Me → Bite Plus).

## Screenshots needed
6.9" iPhone (iPhone 17 Pro Max simulator): Dashboard · Diary · Add Food search · Barcode result · Progress · Widgets on Home Screen.

## Checklist before submitting
- [ ] Replace USDA `DEMO_KEY` in `Bite/Data/APIKeys.swift` (and ideally add the small proxy server)
- [ ] Publish the privacy policy and add its URL
- [ ] Create the Bite Plus in-app purchase in App Store Connect
- [ ] In Xcode, Signing & Capabilities: confirm HealthKit, iCloud (CloudKit container `iCloud.com.mpbunce.Bite`), App Groups (`group.com.mpbunce.Bite`) and Push Notifications are enabled for both targets
- [ ] In the CloudKit Console, deploy the schema to Production after testing sync on a device
- [ ] Turn off "Plus unlocked (debug only)"; it's compiled out of Release builds automatically
