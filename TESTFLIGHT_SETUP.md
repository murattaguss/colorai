# Getting ColorAI onto your iPhone via TestFlight

This path needs no Mac and no sideloading tools. GitHub Actions builds and signs the app
and uploads it straight to App Store Connect; you install it from the TestFlight app.

It does require an **Apple Developer Program** membership ($99/year) — that is the only
way Apple issues the distribution signing this flow uses.

Builds installed this way last **90 days**, not the 7 days a free-Apple-ID sideload gives.

---

## One-time setup

### 1. Enroll in the Apple Developer Program

<https://developer.apple.com/programs/enroll/> — approval is usually quick but can take a
day or two.

### 2. Note your Team ID

<https://developer.apple.com/account> → **Membership details** → copy the 10-character
**Team ID**.

### 3. Register the App ID

<https://developer.apple.com/account/resources/identifiers/list> → **+** → **App IDs** →
**App** → *Explicit* Bundle ID:

```
com.coloraistudio.ColorAI
```

(This must match `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`. To use a different bundle
ID, change it in both places.)

### 4. Create the app record in App Store Connect

<https://appstoreconnect.apple.com/apps> → **+** → **New App**

- Platform: **iOS**
- Name: anything not already taken on the App Store (e.g. `ColorAI Paint by Numbers`)
- Primary language: your choice
- Bundle ID: the one registered above
- SKU: any internal string, e.g. `colorai-001`

The upload fails if this record doesn't exist yet.

### 5. Create an App Store Connect API key

App Store Connect → **Users and Access** → **Integrations** → **App Store Connect API** →
**Team Keys** → **+**

- Access role: **App Manager** (needs to create signing assets and upload builds)
- Download the `AuthKey_XXXXXXXX.p8` file — **Apple lets you download it only once**
- Copy the **Key ID** and the **Issuer ID** shown on that page

### 6. Add four GitHub secrets

Repo → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**

| Secret name | Value |
|---|---|
| `APPLE_TEAM_ID` | the 10-character Team ID from step 2 |
| `APPSTORE_KEY_ID` | Key ID from step 5 |
| `APPSTORE_ISSUER_ID` | Issuer ID from step 5 |
| `APPSTORE_PRIVATE_KEY` | the **entire contents** of the `.p8` file, including the `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----` lines |

Keep the `.p8` out of the repository — it is a credential. `.gitignore` already excludes
nothing by that name, so simply never commit it.

---

## Every time you want a new build on your phone

1. Repo → **Actions** → **Upload to TestFlight** → **Run workflow**
2. Wait for it to finish (~10 minutes). It verifies the secrets first and fails fast with a
   clear message if any are missing.
3. App Store Connect processes the build (another 5–15 minutes). You get an email when it's
   ready.
4. First time only: App Store Connect → your app → **TestFlight** → **Internal Testing** →
   create a group and add your own Apple ID as a tester. Internal testing needs no App
   Review.
5. On the iPhone: install **TestFlight** from the App Store, sign in with that Apple ID, and
   ColorAI will be listed. Install it.

The build number is set automatically from the workflow run number, so re-running always
produces a build App Store Connect accepts.

---

## What the paywall does in these builds

The TestFlight archive is compiled with the `INTERNAL_BUILD` flag, so `PurchaseManager`
grants entitlement immediately and never contacts RevenueCat. You can use every feature —
pick a photo, generate a puzzle, paint it — without configuring a subscription product.

**Before shipping publicly**, build *without* `INTERNAL_BUILD` and complete the real
monetization setup:

1. Create the weekly auto-renewable subscription in App Store Connect with product ID
   `com.coloraistudio.ColorAI.weekly`
2. Configure RevenueCat with an entitlement named `premium` attached to that product
3. Replace the placeholder in `StoreConstants.revenueCatAPIKey`
   (`ColorAI/Services/PurchaseManager.swift`) with your real public SDK key

CI already builds `Release` without `INTERNAL_BUILD` on every push
(`verify-release-compiles`), so the production paywall path stays compiling.
