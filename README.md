# Olet — personal expense manager

A minimal, offline-first Android expense manager built with Kotlin and Jetpack Compose (Material 3).

## Features
- **Optional sign in** — Google Sign-In (Credential Manager) or continue without an account
- **Expenses & income** — title, amount, category, account, date and note; edit, swipe-to-delete with undo
- **Categories** — defaults (Food, Transport, Utilities, Entertainment, Shopping, Health, Other / Salary, Business, Gift, Other), plus your own with icon and color
- **Accounts** — Cash, Bank, Mobile Banking (bKash/Nagad), Card, Other with live balances
- **Loans** — who owes you and whom you owe, partial payments, due dates, overdue highlight
- **Investments** — date, amount, company/person and contact info, active/closed
- **Smart entry** — title autocomplete from your history (fills category, account and amount), remembered amounts, quick +50/+100/+500/+1000, categories ordered by usage, Today/Yesterday date chips, person/company suggestions for loans and investments
- **Floating navigation** with a center + quick-add sheet, spending donut chart, hide-balance toggle, search across all transactions
- Monthly summaries, currency picker (৳ default), light/dark/system theme, Plus Jakarta Sans typeface (OFL, see `licenses/`)

All data is stored locally on the device (Room + DataStore).

## Build
Requires JDK 17 and the Android SDK (API 36).

```bash
./gradlew assembleDebug        # app/build/outputs/apk/debug/app-debug.apk
./gradlew testDebugUnitTest    # DB + end-to-end UI tests (Robolectric); screenshots in app/build/screenshots
./gradlew lintRelease          # Android Lint checks
./gradlew assembleRelease      # Release APK
./gradlew bundleRelease        # Signed Play Store AAB (requires keystore.properties or RELEASE_KEYSTORE_* env vars)
```

## Google Play Store Release
See `play-store/store-listing.md` for the full Play Console submission checklist, Data Safety answers, store listing copy, and graphics (`play-store/icon-512.png`, `play-store/feature-graphic-1024x500.png`). A GitHub Pages–ready Privacy Policy is in `docs/privacy-policy.html`.

For local Play Store signing, copy `keystore.properties.example` to `keystore.properties` (gitignored) and point it at your upload keystore.

## Releases (GitHub Actions)
Every push to `main` runs unit tests + `lintRelease`, builds a release APK (plus a Play Store `.aab` and `mapping.txt` when release signing secrets are set), and publishes them as a GitHub Release (`v1.0.<run number>`).

Optional repository secrets:

| Secret | Purpose |
| --- | --- |
| `GOOGLE_WEB_CLIENT_ID` | Enables Google Sign-In (OAuth *Web application* client ID from Google Cloud). Without it, the Google Sign-In button is hidden and the app works fully offline. |
| `PRIVACY_POLICY_URL` | Optional hosted Privacy Policy URL linked from Settings → Privacy Policy. |
| `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD`, `RELEASE_KEY_ALIAS`, `RELEASE_KEY_PASSWORD` | Sign with your upload key (required for Play Store `.aab`). Without them, the APK is signed with the committed `app/debug.keystore`. |

For Google Sign-In on Play Store, add your **Play App Signing** SHA-1 to an **Android** OAuth client (`com.hikmahlab.olet`) in the same Google Cloud project.
