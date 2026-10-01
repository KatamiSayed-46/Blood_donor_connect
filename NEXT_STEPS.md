# Status and next steps

Last updated: 2026-10-01

## Done and tested (backend, API tests pass)
auth, donors, search, requests (+duplicate detection, verified badge), notifications, chat, community, ratings,
awareness, matching (travel-time ranking), emergency chain, squads, admin API, reports (JSON/PDF/CSV), AI assistant
(LLM with offline fallback), uploads (Cloudinary or local).

## Done, needs on-device testing (Flutter app in `mobile/`)
Login/register (live username check, 2-step verification), requests (create with date picker, dropdowns, countdown,
accept/decline, chain status, squad), donor search (filters, near me), donor profile, chat, community (live like/comments),
notifications, awareness (YouTube), assistant, profile/impact dashboard, admin report links.

## Not done yet
| Item | Req | Notes |
|---|---|---|
| ERD PDF | 1 | Build from `server/db/schema.sql` in draw.io; export PDF |
| Google Map screen in app | 10 | Currently opens Google Maps via link. Add `google_maps_flutter` + API key |
| TFLite model | 12 | Train small classifier (hour/day/response) in Python, export `.tflite`, add `tflite_flutter` |
| Image upload UI for profile photo / request document | 13 | Backend ready (`POST /api/uploads`); post images work |
| GraphQL | 18 | Add `graphql-http` endpoint for donor search + dashboard |
| React admin panel | 15,16,21 | Tailwind + Framer Motion + Vite, uses `/api/admin` and `/api/reports` |
| GitHub Actions + deployment | 22 | Build/test workflow; deploy API to Render/Railway |
| Push notifications (FCM) | | Token endpoint exists; sending not implemented |
| Admin screens in app | | Use the web panel instead |
| Replace demo YouTube IDs | 9 | `server/db/seed.sql`: the IDs are placeholders, check they play |

## Hand-off checklist for the junior
1. `git pull`, then follow `README.md`.
2. Turn modules on/off in `server/modules.json` to match the week's demo.
3. Use `node db/seed.js` for demo data and login as `donor1` / `password123` (admin: `admin` / `admin123`).
