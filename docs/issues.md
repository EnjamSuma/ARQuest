# GitHub issues to create (one each)

Label each with `feature`, `challenge`, `ai`, `infra` or `docs`. Assign an owner. Reference the issue number in commits.

## Infrastructure
- Create Firebase project, run flutterfire configure, enable services
- Generate android/ios folders, add location and camera permissions
- Deploy rules, indexes and functions; seed POIs
- CI: run `flutter analyze`, `flutter test`, `npm test` on pull requests

## Core features
- F1 Auth + profile: preferences UI (difficulty, radius, location sharing, photo visibility default)
- F2 Create/publish hunt: edit drafts, delete hunt, map picker for clue locations
- F3 Location consent + accuracy: permission matrix test (granted, denied, denied forever, services off)
- F4 Discovery recognition: device test on 2+ phones, bright/dim/backlit, record failures
- F5 Progress + leaderboard: resume after relaunch, offline then reconnect, tie handling test
- F6 AR photo capture: overlays, owner-only default, share toggle, delete (NOT BUILT)
- F7 FCM push + deep link: completion/rank notification, duplicate suppression (NOT BUILT)

## Must-solve challenges
- AR camera fused with GPS (geofence gate + camera + server re-check): write the test log
- Location permissions and accuracy: Remote Config threshold tuning
- Engaging discovery: playtest with 2-3 classmates, record before/after
- Stability across devices and lighting: results table with failures

## Featured AI and graduate work
- Featured AI: widen scenario set, add failure-case writeup, live "vary the inputs" screen in app
- Featured AI: optional LLM clue rewording in a Cloud Function (validator stays the authority)
- Master's feature: use real gameplay history (templates, abandoned clues) in `generateQuest`
- Master's challenge: replace synthetic players with a documented model, add noisy-GPS injection, report fairness/limits
- Ethics/privacy analysis: location retention, minimization, prohibited zones

## Docs and delivery
- README final pass, `AI_Usage_Log.md` kept current
- Analytics events + Crashlytics verification
- Demo video script (20-25 min), APK build and test
