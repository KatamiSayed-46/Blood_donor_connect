# Blood Donor Connect

Flutter mobile app + Node.js/Express/MySQL/Socket.IO backend. Modules are controlled by feature flags, so you can show only what you want.

## Quick start (development)

Prerequisites: Flutter, Node 20+, Docker Desktop, an Android phone with USB debugging.

```bash
# 1. Database
docker compose up -d db

# 2. Backend
cd server
cp .env.example .env
npm install
node db/migrate.js        # creates tables
node db/seed.js           # demo data: admin/admin123, donor1..5/password123
npm start                 # http://localhost:4000

# 3. Phone (USB): forward the port, then run the app
adb reverse tcp:4000 tcp:4000
cd ../mobile
flutter run               # or: flutter run --dart-define=API_BASE=https://your-server
```

Everything in one command: `docker compose up --build` (API on :4000, MySQL on :3306; run `docker compose exec api node db/seed.js` once for demo data).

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

## Demo tips

- OTP codes are shown on screen in demo mode (`MOCK_DELIVERY=true`) and printed in the server log.
- Set `CHAIN_WAIT_MS=20000` in `server/.env` so the Emergency Chain moves to the next group after 20 s instead of 10 min.
- Real services are optional: set `GOOGLE_MAPS_KEY` (travel time), `CLOUDINARY_URL`, `LLM_API_KEY` in `server/.env`. Without them the app uses estimates, local uploads and an offline assistant.
- `node test/smoke.js`, `test/chain.js`, `test/social.js`, `test/rest.js` run API checks against a running server.

## Safety notes

Reliability is a platform metric, not a medical score. The app never decides medical eligibility; the cycle tracker shows a reference date only. The AI assistant gives no medical advice.
