# Blood Donor Connect: Final Plan (v1.0)

Courses covered: **Mobile Application Development Lab** (Flutter app) and **Web course** (React admin and awareness web panel).
Timeline: 9 weeks, one demo per week. Competition-ready polish in week 9.

---

## 1. Architecture

```
Flutter app (donor/requester)  ─┐
                                ├─► Node/Express API ─► MySQL
React+Vite+Tailwind web panel  ─┘    REST + GraphQL        │
(admin, reports, awareness)          Socket.IO             Cloudinary (files)
                                     node-cron/BullMQ      Google Maps APIs
                                     LLM API, TF model     FCM push, Email, SMS (mock)
```

- One backend serves both clients, so the junior and the teacher see a single system.
- Backend is deployed to the cloud (Render/Railway for the API, Aiven/Railway for MySQL, Cloudinary for files). The junior only runs the Flutter app, with the API URL in a config file.
- Docker Compose (api + mysql) is the local fallback and satisfies requirement 22.

## 2. Final stack

| Layer | Choice |
|---|---|
| Mobile | Flutter, Riverpod (state), go_router, dio, socket_io_client, flutter_animate/Lottie |
| Maps | google_maps_flutter, Directions/Distance Matrix API, geolocator |
| Auth | JWT (access + refresh), bcrypt, email verification link, phone OTP (Firebase Phone Auth, or mock OTP shown in the dev console) |
| Push | firebase_messaging (FCM), plus SMS fallback (mocked gateway, logged and displayed) |
| On-device ML | tflite_flutter, with a small availability-prediction model |
| Gen AI | LLM API through the backend (never put keys in the app) |
| Backend | Node.js, Express, mysql2/Prisma, Apollo GraphQL, Socket.IO, node-cron, Multer to Cloudinary |
| Web panel | React, Vite, Tailwind, Framer Motion, Recharts, PDF/Excel report export |
| DevOps | Git, GitHub (branches and PRs), Docker, GitHub Actions (lint, test, build, deploy) |
| Docs | diagrams.net or LaTeX for the ERD, exported as vector PDF; Postman collection |

## 3. Teacher requirements to implementation

| # | Requirement | Where and how |
|---|---|---|
| 1 | ERD (scalable PDF) | draw.io export, Week 1 |
| 2 | Real-time comments | Socket.IO room per post, live append in Flutter |
| 3 | Like/dislike with live count | Socket event plus optimistic UI |
| 4 | Live username check | Debounced `GET /auth/username-available` |
| 5 | Email and phone verification | Email link/code, phone OTP screen (Gmail-style steps) |
| 6 | Multiple text boxes and dropdowns | Request form, donor profile (blood group, district, area, urgency, hospital) |
| 7 | Interactive rating | Donor/post/app star rating with live average |
| 8 | Pagination | Infinite scroll in the app, numbered pages in the web panel (donors, requests, posts, comments) |
| 9 | Embedded video | `youtube_player_flutter` in the Awareness module |
| 10 | Google Maps | Map screen, hospital pin, route and ETA, plus iframe map on the web panel |
| 11 | Session/JWT | Login, logout, refresh, secure storage |
| 12 | TFLite on-device | Donor availability prediction (see §6) |
| 13 | Upload and cloud storage | Profile photo, request document, post image to Cloudinary |
| 14 | Datepicker | Required date/time, last donation date |
| 15 | GSAP/Framer Motion | Framer Motion on the web panel; Flutter implicit animations and Lottie in the app |
| 16 | Sass/Tailwind | Tailwind on the web panel |
| 17 | Git/Gulp/Vite | Git workflow, Vite on web, optional small Gulp task for web assets |
| 18 | GraphQL | Donor search and the dashboard aggregate query |
| 19 | REST | All CRUD, documented in Postman |
| 20 | Crystal Report | **Needs teacher confirmation.** Proposed: server-side PDF/Excel reports (Donations by month, Requests by district, Donor report). Offer to also produce one real `.rpt` on Windows if the teacher insists. |
| 21 | Modern framework | Flutter and React |
| 22 | Docker/CI-CD | docker-compose and GitHub Actions |
| 23 | Generative AI | Chat assistant plus awareness-post generator |
| 24 | TBD | Reserve the last week for it |

## 4. Scope: core versus unique features

**Core (must ship):** Auth, donor profile, request lifecycle, donor search/filter, notifications, chat, map, community posts, awareness, rating, admin and reports.

**Unique features to build (5, as the document recommends):**
1. **Emergency Donor Chain.** Server timers send Group A (5), Group B (10), then Group C, with a 10-minute timeout, and stop on the first acceptance.
2. **Smart matching and travel-time ranking.** Score = f(blood compatibility rules table, ETA from Distance Matrix, distance, availability, response history, urgency). Described as ranking *volunteers logistically*, not medical compatibility.
3. **Duplicate request detection.** Rule-based similarity score on blood group, hospital, time window, location, requester and units. It shows a warning before submit.
4. **Verified request badge.** Phone-verified, hospital info, document, and admin verification shown as 🟢 or 🟡.
5. **Emergency Donor Squad.** Temporary group, with "units secured/remaining" updated live.

**Cheap extras (low effort, high showcase value):** Emergency countdown timer, reliability score card, donation cycle tracker (dates only, with a medical disclaimer), impact dashboard, smart notification priority levels, SMS fallback (mocked).

**Deferred (only if time remains):** Live donor movement (consent-based), rare donor registry, referral network.

Safety rules to display in the app: reliability is a platform metric, not medical suitability. The app never decides medical eligibility. The AI assistant gives no medical advice.

## 5. Database (MySQL), core tables

`users, donor_profiles, donation_history, donor_availability, blood_requests, request_status_history, request_matches (donor, group_no, notified_at, response), squads, squad_members, conversations, messages, notifications, posts, post_reactions, comments, ratings, reports (fake/abuse), verifications, media_files, awareness_content, device_tokens, otp_codes`

Relationships and keys will be finalized in the ERD during Week 1.

## 6. AI/ML scope (kept simple)

- **TFLite (req. 12):** a small classifier trained in Python on synthetic donor activity data (hour of day, day of week, past response). It outputs "likely responsive now" and runs on-device. The same score feeds into matching.
- **Matching and duplicate detection:** deterministic scoring in the backend (explainable in a viva).
- **LLM assistant:** the backend proxies the API with a system prompt limiting it to app guidance and general donation information.

## 7. Weekly milestones (each ends in a demoable build)

| Week | Deliverable | Reqs |
|---|---|---|
| 1 | Repo and Git workflow, ERD PDF, MySQL schema, Docker Compose, Flutter skeleton and theme, deployed "hello" API | 1, 17, 22 (start) |
| 2 | Auth: register (live username check), email and phone verification, login/logout JWT, secure storage | 4, 5, 11, 19 |
| 3 | Donor profile, datepicker, dropdown-heavy forms, Cloudinary photo upload, pagination, donor search/filter | 6, 8, 13, 14 |
| 4 | Blood request CRUD and status flow, countdown, verified badge, Google Maps and distance/ETA | 10, 19 |
| 5 | Socket.IO: notifications, donor-requester chat, online/typing. Emergency Donor Chain and push | 2 (partly) |
| 6 | Community: posts, likes/dislikes live, live comments, ratings and reliability score, YouTube awareness | 2, 3, 7, 9 |
| 7 | AI: smart matching, duplicate detection, TFLite model, LLM assistant, squads | 12, 23 |
| 8 | React admin panel (Tailwind, Framer Motion, Vite), GraphQL queries, reports PDF/Excel, moderation | 15, 16, 18, 20, 21 |
| 9 | CI/CD with GitHub Actions, testing, bug fixing, UI polish, demo script and seed data, slides, APK build, req. 24 | 22, 24 |

## 8. Workflow between you and the junior

- You develop and test on your device and push to GitHub. The junior pulls, and the repo includes `README` with a 5-step setup, `.env.example`, and a seeded demo database/accounts.
- Repo layout: `/mobile` (Flutter), `/server`, `/web`, `/docs` (ERD, API docs, Postman), `/docker`.
- Branches: `main` (demo-stable), `dev`, `feature/*`. A tagged release each week (`v0.1`... `v0.9`) so he can always demo a known-good version.
- Each week also ships a release APK and a short demo script (what to tap, in what order).
- Secrets (Maps, LLM, Cloudinary, Firebase) live in `.env` or server config, never in Git. The junior receives a separate restricted dev keys file.

## 9. Open items / risks

1. **Crystal Report:** confirm with the teacher whether PDF/Excel reports are acceptable.
2. **Phone OTP:** real SMS costs money. Firebase test numbers or a mock OTP will be used for the demo.
3. **Google Maps APIs** need a billing-enabled project (free tier is enough). Fallback is OpenStreetMap plus straight-line distance.
4. **Free-tier cloud** services sleep when idle, so warm the backend before demos.
5. **Flutter and Android SDK:** I will check your installed versions and a working emulator or physical device at the start of Week 1.
6. Does the junior need to be able to explain every part? If so, I'll add short code-explanation notes per module.

## 10. Proposed next step

Start Week 1: create the repo structure, ERD, MySQL schema, Docker Compose, backend skeleton, and Flutter project.
