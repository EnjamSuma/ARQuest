# ARQuest: AR Scavenger Hunt (Flutter + Firebase)

Graduate-track final project for Mobile App Development.
Team: Tejaswini Kolliboni, Suma Enjam. 
Players follow location-based clues. GPS gets them in range, the camera confirms the find, and the server scores it.
A rule-based quest generator with a validator builds safe quests from place data, and abstains when it cannot.

## Status

| Feature | Status |
|---|---|
| F1 Auth and profile | Done |
| F2 Create and publish hunt | Done |
| F3 Location consent and accuracy | Done |
| F4 Camera discovery, manual fallback, server-side scoring | Done |
| F5 Progress and leaderboard | Done |
| F6 AR photo (overlay, private by default, share, delete) | Done |
| F7 Push notifications and deep links | Done |
| Featured AI: generateQuest, validator, Quest Lab, evaluation | Done |
| Master's feature and challenge | Done |

## Important: how the backend runs

The free Firebase Spark plan cannot deploy Cloud Functions or Storage. Auth and Firestore use the real project `mad-arquest`.
**Functions and Storage run in the Firebase Emulator Suite**, and the app is pointed at the emulators with a build flag.

## Requirements

- Flutter 3.x (tested with 3.47) and an Android emulator or phone (Android only is supported here)
- Node 20 or newer, and a Java runtime (for the Firestore emulator)
- Firebase CLI (`firebase --version`) and FlutterFire CLI (`dart pub global activate flutterfire_cli`)
- Access to the Firebase project `mad-arquest` (ask the owner to add you under Project settings > Users and permissions), or your own Firebase project

## Setup

```
flutter pub get
cd functions && npm install && cd ..
firebase login
firebase use --add            # choose mad-arquest (or your own project)
flutterfire configure         # Android only; creates google-services.json
```

Android settings already in the repo: `minSdk` 24, permissions for internet, location and camera, and a **debug-only** manifest that allows cleartext traffic so a debug build can reach the emulators.
`google-services.json` is not committed (see `.gitignore`). Each person creates it with `flutterfire configure`.

In the Firebase console, enable Authentication (Email/Password) and create the Firestore database. Deploy rules and indexes (free):

```
firebase deploy --only firestore
```

## Run it (emulator mode)

Terminal 1, from the project root:

```
firebase emulators:start --only auth,firestore,functions,storage --import=./emulator-data --export-on-exit
```

Terminal 2, seed demo places near your test location (synthetic places; replace with real ones for a real demo):

```
cd functions
GCLOUD_PROJECT=mad-arquest FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 node scripts/seed.js <lat> <lng>
cd ..
```

Terminal 3, run the app on the Android emulator:

```
flutter run --dart-define=USE_EMULATOR=true
```

On a physical phone on the same Wi-Fi, give your computer's local IP:

```
flutter run --dart-define=USE_EMULATOR=true --dart-define=EMU_HOST=192.168.1.23
```

Emulator UI: http://127.0.0.1:4000. Data is saved on exit to `emulator-data/` (listed in `.gitignore`).

### Play a hunt

1. Register, then tap **Generate a quest for my area** (or open **Quest Lab** to change the inputs).
2. Open the new hunt under **My Hunts** and tap **Start hunt**.
3. Move the emulator location to each clue (Android emulator > Extended controls > Location), then scan or **Confirm manually** (half points). Wait at least 5 seconds between clues.
4. On the Hunt Complete screen, tap **Take AR photo**. View photos under **Profile > My AR photos**.

For quick testing only, you can raise `radiusMeters` on the clue documents in the emulator UI so the button enables without moving the device. Do not use this in the demo.

## Tests and evaluation

```
flutter analyze
flutter test                      # 2 tests (geo)
cd functions && npm test          # 5 tests (generator, validator)
node eval/run_eval.js             # Featured AI evaluation -> eval/results.json
node eval/simulate_policy.js      # static vs adaptive, synthetic players
```

Evaluation on 20 synthetic scenarios, 10 seeds each:

| | Generator and validator | Random baseline |
|---|---|---|
| Solvable (share of all runs) | 63.5% | 15.5% |
| Abstained (no unsafe output) | 36.5% | not applicable |
| Prohibited-location violations | 0 | 15 |
| Mean novelty (Jaccard distance) | 0.601 | 0.906 |

The generator abstains often by design. The scenarios are synthetic and were tuned once, so these numbers describe this design, not real-world performance.
The adaptive-difficulty rule showed no meaningful gain over static in simulation.

**Not covered by automated tests yet:** `completeClue` rejections (too far, wrong order, duplicate, too fast), widgets, CI, physical devices.

## Building an APK

```
flutter build apk --debug --dart-define=USE_EMULATOR=true --dart-define=EMU_HOST=<your computer's IP>
```

Output: `build/app/outputs/flutter-apk/app-debug.apk`. A phone running it needs the emulators running on your computer and on the same Wi-Fi.
A plain release build has no backend for Functions and Storage on the free plan. 

## Project layout

```
lib/                 Flutter app (models, services, screens, utils)
functions/           Cloud Functions (completeClue, publishHunt, generateQuest), lib/questGenerator.js, scripts/seed.js, tests
eval/                Fixed scenarios, evaluation and simulation scripts, results.json
docs/                Design iterations, sprint tracker, issues list, demo script, submission checklist
firestore.rules, storage.rules, firestore.indexes.json, firebase.json
AI_Usage_Log.md     AI transparency log
ARQuest_Final_Project_Report.docx   Final report with evidence
```

## Security notes

- Least-privilege Firestore and Storage rules. Clients cannot write scores, progress updates or leaderboard entries.
- Scoring is server-authoritative and idempotent.
- Photos are private by default and owner-only.
- No secrets are committed. App Check is not enabled. The cleartext setting is debug only.

## Known limitations

- Backend runs in emulators; no live deployment of Functions or Storage.
- Recognition uses on-device ML Kit labels and passes easily for the `object` type.
- Map tiles are OpenStreetMap; the required attribution is not yet shown in the app.
- Shared photos cannot yet be browsed by other users.

## Libraries and attribution

Flutter, Firebase plugins, geolocator, camera, flutter_map, latlong2, Google ML Kit, OpenStreetMap data and tiles.