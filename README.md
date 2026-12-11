<<<<<<< HEAD
# ARQuest: AR Scavenger Hunt (Flutter + Firebase)

Team: Tejaswini Kolliboni, Suma Enjam. Graduate track. Proposal due Nov 22, 2026. Final due Dec 13, 2026.

This is a **starter scaffold**. It was written without a Flutter SDK, so the Dart code has **not been compiled or run**.
Expect to fix small compile errors and package-version mismatches on first build. The Node code (quest generator,
tests, evaluation, simulation) *was* run: see "Verified so far" below.

## What is included

| Area | Status |
|---|---|
| F1 Auth + profile (register, sign in/out, edit name, delete account) | Implemented. Preferences UI is a TODO |
| F2 Create / publish hunt (draft in client, validation + publish in Cloud Function) | Implemented |
| F3 Location consent + accuracy gating | Implemented |
| F4 Camera discovery (ML Kit labels, manual fallback at half points) + server-side idempotent completion | Implemented |
| F5 Progress + leaderboard with tie handling | Implemented |
| F6 AR photo capture, overlays, gallery | **Not built.** Rules for `photos` and Storage exist |
| F7 FCM push + deep link | **Not built.** Package is installed |
| Featured AI: `generateQuest` (generator + validator + fallback) | Implemented, tested, evaluated |
| Master's feature (history-aware difficulty) | Starter only (`adaptDifficulty`) |
| Master's challenge (static vs adaptive simulation) | Starter only (`eval/simulate_policy.js`) |
| Analytics, Crashlytics | Crashlytics hooked in `main.dart`. Analytics events are a TODO |
| Remote Config | Implemented (`lib/config.dart`) |

## One-time setup (VS Code)

Prereqs: Flutter SDK, Android Studio or Xcode, Node 20+, Firebase CLI (`npm i -g firebase-tools`), FlutterFire CLI (`dart pub global activate flutterfire_cli`).

1. **Generate the platform folders** (android/, ios/ are not in this zip):
   ```
   flutter create --org edu.yourschool --project-name arquest .
   ```
   If it overwrites `lib/main.dart` or `pubspec.yaml`, restore them from git (`git checkout -- lib/main.dart pubspec.yaml`).
2. `flutter pub get`. If a version conflict appears, run `flutter pub upgrade --major-versions` and fix any API changes.
3. **Firebase project**: create one in the console. Enable Authentication (Email/Password), Firestore, Storage, Cloud Functions (Blaze plan required to deploy functions), Remote Config, Crashlytics, Analytics.
4. `firebase login`, then `firebase use --add` to select the project, then `flutterfire configure` (this overwrites `lib/firebase_options.dart`).
5. **Permissions**
   - Android `android/app/src/main/AndroidManifest.xml`: `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `CAMERA`, `INTERNET`. Set `minSdkVersion` to 21 or higher (ML Kit).
   - iOS `ios/Runner/Info.plist`: `NSLocationWhenInUseUsageDescription`, `NSCameraUsageDescription`.
6. **Backend**: `cd functions && npm install`, then from the project root `firebase deploy --only firestore:rules,firestore:indexes,storage,functions`.
7. **Seed test data** near where you will test: `cd functions && node scripts/seed.js <lat> <lng>` (emulator: set `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080` first). These are synthetic POIs. Replace them with real places for the final demo.
8. `flutter run`.

Local emulators: `firebase emulators:start`. Pointing the app at them needs `useFirestoreEmulator`, `useAuthEmulator` and `useFunctionsEmulator` calls in `main.dart` (not wired yet).

## Verified so far (Node side only)

```
cd functions && npm install && npm test     # 5 unit tests
node eval/run_eval.js                        # Featured AI evaluation -> eval/results.json
node eval/simulate_policy.js                 # static vs adaptive, synthetic players
```

Evaluation run on the 20 synthetic scenarios (10 seeds each) in `eval/scenarios.json`:

| | Generator + validator | Random baseline |
|---|---|---|
| Solvable (of all runs) | 63.5% | 15.5% |
| Prohibited-location violations | 0 | 15 |
| Mean novelty (Jaccard distance) | 0.601 | 0.906 |
| Abstained (no unsafe output) | 36.5% | n/a |

Read this honestly: the generator abstains on 36.5% of runs (mostly `no_route` in dense scenarios and `insufficient_data` in sparse ones) rather than emit an unsolvable or unsafe quest. The baseline is more novel because it ignores constraints. The scenarios are **synthetic** and the thresholds (leg cap, density) were tuned by us once, so these numbers describe this design, not real-world performance. In the simulation the adaptive policy showed no clear gain over static; that is a result to analyze, not hide.

## Project layout

```
lib/                 Flutter app (models, services, screens)
functions/           Cloud Functions: completeClue, publishHunt, generateQuest + lib/questGenerator.js
eval/                Fixed scenarios, evaluation, simulation
docs/                issues.md (GitHub issue list), design-iterations.md, sprint-tracker.md
firestore.rules, storage.rules, firestore.indexes.json, firebase.json
AI_Usage_Log.md      Required AI transparency log
```

## Git and collaboration

```
git init && git add . && git commit -m "Initial ARQuest scaffold"
git branch -M main
git remote add origin https://github.com/<you>/arquest-flutter.git
git push -u origin main
```
On GitHub: Settings > Collaborators > add Suma. Protect `main` (require a pull request). Create one issue per item in `docs/issues.md` and reference it in commits (`F4: scan flow, closes #7`). The rubric checks for steady, attributable commits from each member.

## Security notes

Never commit `google-services.json`, `GoogleService-Info.plist` or service-account keys (already in `.gitignore`). Progress and leaderboard writes are server-only. Hunts can only be published through the `publishHunt` function.
=======
# ARQuest
ARQuest - An adaptive AR scavenger hunt mobile application built with Flutter and Firebase.
>>>>>>> 497b395d9c4b2e4c88dab967e2809a929ce7f4d0
