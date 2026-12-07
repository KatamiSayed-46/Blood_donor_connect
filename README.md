# Blood Donor Connect

Flutter mobile app + Node.js/Express/MySQL/Socket.IO backend. Modules are controlled by feature flags, so you can show only what you want.

## Run a demo on any computer (easiest)

Needs only **Docker** (with Compose) and **Flutter 3.35+** (with the Android SDK). No Node.js or MySQL install. Works on Linux, macOS and Windows.

1. Make sure Docker is running (Linux: `sudo systemctl start docker`; Windows: open Docker Desktop).
2. Connect the Android phone by USB with **USB debugging** on, and tap "Allow" on the phone.
3. Run the start script from the project folder:
   - **Linux / macOS:** `./start-demo.sh`
   - **Windows:** double-click `start-demo.bat`

The script starts MySQL and the API in Docker, loads demo data, forwards port 4000 to the phone and runs the app.
The first run downloads Docker images and builds the app, which takes 10-20 minutes; later runs take about a minute.

| | Linux / macOS | Windows |
|---|---|---|
| Install a prebuilt APK instead of building | `./start-demo.sh --apk app-debug.apk` | `start-demo.bat -Apk app-debug.apk` |
| Start only the backend | `./start-demo.sh --backend-only` | `start-demo.bat -BackendOnly` |
| Stop (data is kept) | `./stop-demo.sh` | `stop-demo.bat` |
- Show/hide modules: edit `server/modules.json`, then `docker compose restart api` and reopen the app.
- Logins: `donor1` / `password123` (donor), `admin` / `admin123` (admin, can open reports).

If the phone was unplugged, run the script again, or just `adb reverse tcp:4000 tcp:4000`.

## Quick start (development)

Prerequisites: Flutter, Node 20+, Docker Desktop with Compose v2.24+, an Android phone with USB debugging.

```bash
# 1. Database
docker compose up -d db

# 2. Backend
cd server
cp .env.example .env
npm ci
node db/migrate.js        # creates tables
node db/seed.js           # demo data: admin/admin123, donor1..5/password123
npm start                 # http://localhost:4000

# 3. Phone (USB): forward the port, then run the app
adb reverse tcp:4000 tcp:4000
cd ../mobile
flutter run               # or: flutter run --dart-define=API_BASE=https://your-server
```

To develop the API locally while Docker is running it, stop the container first: `docker compose stop api`.

## Choosing what to show (feature flags)

Edit `server/modules.json` (true/false), or set `MODULES_OFF=chat,squads` in `server/.env`, then restart the server.
The app reads `GET /api/config/modules` on start-up and hides disabled modules; disabled API routes return 404.

| Flag | Feature |
|---|---|
| auth | Register, login, username check, email/phone verification, reset password |
| donors | Donor profile, donation history, cycle tracker, reliability |
| search | Donor search with filters, distance, pagination |
| requests | Blood requests, status flow, countdown, verified badge, duplicate detection |
| notifications | In-app live notifications |
| chat | Donor-requester chat, typing, online, read receipts |
| community | Posts, like/dislike, live comments |
| ratings | Star ratings (donor, post, app) |
| awareness | YouTube videos, articles, FAQ |
| matching | Travel-time ranked donors |
| emergencyChain | Group A, B, C emergency notification chain |
| duplicateDetection | (runs inside requests) |
| squads | Emergency Donor Squad |
| aiAssistant | LLM assistant and awareness post generator |
| admin / reports | Admin API, PDF/CSV reports |
| uploads | Image upload (Cloudinary or local) |

## Maps, reports and assistant

- Donor search offers a map view using OpenStreetMap tiles; no map API key is required. The added Flutter dependencies are `flutter_map` and `latlong2`. The app asks for location permission before using the current position. Donor map pins are approximate (coordinates are rounded by the API); exact donor coordinates are not returned by the map endpoint. OpenStreetMap attribution is shown on the map.
- In the app, open **Donors** and use the fixed map button beside the filter chips. **Near me** and map view request permission as needed; the current position is used as a search center and is not saved by that search. Use the stop-location button to clear it. A saved donor-profile location is optional and can be removed from **Me > Donor profile** before saving.
- Donors can record a donation from **Me > Your impact > Record a donation**. To see saved records, open **Donation history** in the same card. The authenticated API reads the current donor's rows from `donation_history`; the PDF preview/export uses those returned records, including linked recipient/request details and saved hospital information where available. Print or share from the PDF preview. The schema does not store notes, and recipient information is present only for records linked to a blood request.
- Admin reports use live database records and support date ranges, with blood-group and request-status filters where applicable. Request and donation history, blood-group breakdowns, and monthly/yearly donation totals are available as PDF or CSV. Open the PDF in a compatible viewer to print it.
- The bilingual assistant can search live donor records for blood groups and recognized locations in natural-language messages. It returns only matching, available database donors; it does not invent donor details. Medical advice remains out of scope.

## Demo tips

- OTP codes are shown on screen in demo mode (`MOCK_DELIVERY=true`) and printed in the server log.
- Set `CHAIN_WAIT_MS=20000` in `server/.env` so the Emergency Chain moves to the next group after 20 s instead of 10 min.
- Real services are optional: set `GOOGLE_MAPS_KEY` (Google travel-time lookup), `CLOUDINARY_URL`, and `LLM_API_KEY` (Anthropic/Claude API key) in `server/.env`. Without them the app uses estimated travel times, local uploads and the built-in assistant. The assistant API key is only used on the backend.
- `node test/features.js`, `test/smoke.js`, `test/chain.js`, `test/social.js`, `test/rest.js` (in `server/`) run API checks against a running, seeded server.

For local Docker configuration, copy the project-root `.env.example` to `.env`. For production, also copy `server/.env.example` to `server/.env` and set a unique `JWT_SECRET`, `DB_PASSWORD`, delivery credentials and any optional provider keys. Keep `MYSQL_ROOT_PASSWORD` in the project-root `.env` equal to `DB_PASSWORD` in `server/.env`. All real environment files are ignored by Git; do not commit them. The checked-in example values are for local development only.

GitHub Actions runs Flutter analysis, tests and an Android debug build, backend integration tests against a temporary MySQL service, and a backend Docker build. CI uses test-only credentials and does not require external API keys.

No backend runtime dependency was added: reports continue using the existing PDFKit package, and donor lookup uses the existing MySQL/Express stack.

## Language and theme

The app supports **English and Bangla** (switch on the login screen or in Me > Settings) and a **light, dark or system** theme.
All UI text lives in `mobile/lib/core/strings.dart`; `flutter test` fails if a key is missing in either language.
Awareness content has Bangla columns (`title_bn`, `body_bn`), and the assistant replies in Bangla when the app is in Bangla.
Notification texts are generated by the server and are still English.

## Verification codes (OTP)

Codes are used for email/phone verification, password reset and "Log in with a one-time code".
They are 6 digits from a secure random generator, stored only as a keyed hash, valid for 10 minutes
and usable once. Resending has a 60-second cooldown and a limit of 5 per hour; 5 wrong attempts
block that code type for 15 minutes. Codes are never written to logs.

Delivery is set in `server/.env` (see `.env.example`): `SMTP_*` for email, `SMS_API_URL` for SMS.
Without them, demo mode (`MOCK_DELIVERY=true`) shows the code on screen. Use `MOCK_DELIVERY=false` in production.

## Notifications

Matching donors are notified about new requests in their district (rare groups: anywhere),
accepted donors get status updates, and requesters see when a donor is on the way. While the app is
running, these appear as system notifications with the unread count as the app-icon badge (on launchers
that show badges). Delivering push notifications while the app is fully closed would need Firebase Cloud Messaging.

## Code quality

```bash
(cd mobile && dart format lib test && flutter analyze && flutter test)
(cd server && npx prettier --write "src/**/*.js" "db/*.js" "test/*.js" && npm test)
(cd server && npm run test:integration) # API must be running with demo seed data
```

## Safety notes

Reliability is a platform metric, not a medical score. The app never decides medical eligibility; the cycle tracker shows a reference date only. The AI assistant gives no medical advice.
