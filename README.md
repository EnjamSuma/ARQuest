
# ARQuest: AR Scavenger Hunt (Flutter + Firebase)

Graduate-track final project for Mobile App Development. Team: Tejaswini Kolliboni, Suma Enjam. Players follow location-based clues. GPS gets them in range, the camera confirms the find, and the server scores it. A rule-based quest generator with a validator builds quests from place data, checks geographic safety constraints, and abstains when it cannot.

## Status

| **Feature** | **Status** |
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

The free Firebase Spark plan cannot deploy Cloud Functions or Storage. Auth and Firestore use the real project `mad-arquest`. **Functions and Storage run in the Firebase Emulator Suite**, and the app is pointed at the emulators with a build flag.

## Requirements

- Flutter 3.x (tested with 3.47) and an Android emulator or phone (Android only is supported here)
- Node 20 or newer, and a Java runtime (for the Firestore emulator)
- Firebase CLI (`firebase --version`) and FlutterFire CLI (`dart pub global activate flutterfire_cli`)
- Access to the Firebase project `mad-arquest` (ask the owner to add you under Project settings > Users and permissions), or your own Firebase project

## Setup

```bash
flutter pub get
cd functions && npm install && cd ..
firebase login
firebase use --add            # choose mad-arquest (or your own project)
flutterfire configure         # Android only; creates google-services.json
```

Android settings already in the repo: `minSdk` 24, permissions for internet, location and camera, and a **debug-only** manifest that allows cleartext traffic so a debug build can reach the emulators. `google-services.json` is not committed (see `.gitignore`). Each person creates it with `flutterfire configure`.

In the Firebase console, enable Authentication (Email/Password) and create the Firestore database. Deploy rules and indexes (free):

```bash
firebase deploy --only firestore
```

## Run it (emulator mode)

Terminal 1, from the project root:

```bash
firebase emulators:start --only auth,firestore,functions,storage --import=./emulator-data --export-on-exit
```

Terminal 2, seed demo places near your test location (synthetic places; replace with real ones for a real demo):

```bash
cd functions
GCLOUD_PROJECT=mad-arquest FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 node scripts/seed.js <lat> <lng>
cd ..
```

For Windows PowerShell:

```powershell
cd functions
$env:GCLOUD_PROJECT="mad-arquest"
$env:FIRESTORE_EMULATOR_HOST="127.0.0.1:8080"
node scripts/seed.js <lat> <lng>
cd ..
```

Terminal 3, run the app on the Android emulator:

```bash
flutter run --dart-define=USE_EMULATOR=true
```

On a physical phone on the same Wi-Fi, give your computer's local IP:

```bash
flutter run --dart-define=USE_EMULATOR=true --dart-define=EMU_HOST=192.168.1.23
```

Emulator UI: [http://127.0.0.1:4000](http://127.0.0.1:4000). Data is saved on exit to `emulator-data/` (listed in `.gitignore`).

### Play a hunt

1. Register, then tap **Generate a quest for my area** (or open **Quest Lab** to change the inputs).
2. Open the new hunt under **My Hunts** and tap **Start hunt**.
3. Move the emulator location to each clue (Android emulator > Extended controls > Location), then scan or **Confirm manually** (half base points). Wait at least 5 seconds between clues.
4. On the Hunt Complete screen, tap **Take AR photo**. View photos under **Profile > My AR photos**.

For quick testing only, you can raise `radiusMeters` on the clue documents in the emulator UI so the button enables without moving the device. Do not use this in the demo.

## Tests and evaluation

```bash
flutter analyze
flutter test                      # 2 tests passed
cd functions
npm test                          # 19 tests passed (13 unit, 6 integration)
cd ..
node eval/run_eval.js             # Featured AI evaluation -> eval/results.json
node eval/simulate_policy.js       # Adaptive difficulty -> eval/results_policy.json
```

Firebase emulators must be running in a separate terminal when executing the backend integration tests.

### Master's Feature: Quest Generation Evaluation (ARQ-G1)

Evaluation on 20 synthetic scenarios, 10 seeds each, comparing the generator against random and deterministic fixed-template baselines:

| **Metric** | **Generator and validator** | **Random baseline** | **Fixed-template baseline** |
|---|---|---|---|
| Solvable (share of all runs) | 63.5% | 15.5% | 10.0% |
| Valid quests | 127/200 | 31/200 | 20/200 |
| Prohibited-location violations | 0 | 15 | 0 |
| Mean novelty (Jaccard distance) | 0.601 | 0.906 | 0.000 |
| Replayability proxy | 0.796 | 1.000 | 0.100 |

The generator abstained in 36.5% of runs. All returned generator quests passed the implemented validator.

The generator achieved a solvability improvement of 48 percentage points over the random baseline and 53.5 percentage points over the fixed-template baseline.

The fixed-template baseline selects template-compatible locations in a deterministic order. Replayability is measured using the diversity of valid generated quests as a proxy for actual player replayability.

The generator abstains often by design. The scenarios are synthetic and were tuned once, so these numbers describe this design, not real-world performance. The adaptive-difficulty rule showed no meaningful gain over static in simulation.

### Master's Challenge: GPS-aware Adaptive Difficulty (ARQ-G2)

The adaptive difficulty policy uses historical player performance, unfinished hunts and current GPS accuracy.

- Reliable GPS (0–20 m): adjusts difficulty based on player performance.
- Moderate GPS noise (above 20 m through 30 m): retains the requested difficulty.
- Poor GPS accuracy (above 30 m): pauses quest generation and allows retry.
- GPS recovery: resumes performance-based adaptation.
- Missing GPS accuracy: retains the requested difficulty for backward compatibility.

For reliable GPS readings, an average completion time below 120 seconds per clue increases difficulty, while an average above 400 seconds decreases difficulty. A high unfinished-hunt ratio can also reduce difficulty. Difficulty remains within levels 1–5.

Unfinished hunts are used as a proxy for abandonment and may include hunts that players intend to resume.

The active hunt screen supports location reconnection, accuracy checks, retry and fresh location verification after camera confirmation.

The evaluation compares five policies:

- Fixed quest
- Static difficulty
- Adaptive difficulty
- Pace-based adaptive difficulty
- GPS-aware production difficulty

The simulation uses four synthetic player profiles, 10 seeds and 40 sessions per seed, totaling 8,000 synthetic session opportunities.

#### GPS-aware production policy results

| **Player** | **Completion rate** | **Frustration proxy** | **Average final difficulty** |
|---|---|---|---|
| Fast | 100% | 0.22 | 3.9 |
| Average | 96.5% | 0.38 | 3.0 |
| Struggling | 52.13% | 1.77 | 2.6 |
| Noisy GPS | 72.5% | 4.18 | 3.0 |

#### GPS degradation and recovery

| **Scenario** | **GPS accuracy** | **Result** |
|---|---|---|
| Reliable GPS, fast player | 5 m | Difficulty increases from 3 to 4 |
| Moderate GPS noise | 25 m | Difficulty remains at 3 |
| Severe GPS noise | 45 m | Generation paused in simulation |
| GPS recovered | 5 m | Adaptation resumes, difficulty increases to 4 |
| Reliable GPS, struggling player | 5 m | Difficulty decreases from 3 to 2 |

All five synthetic GPS degradation and recovery checks passed. No prohibited-location violations were recorded across the policy simulations.

The GPS-aware policy did not demonstrate a meaningful completion-rate improvement over static difficulty, but it retains the requested difficulty when GPS readings are unreliable.

The simulation uses the actual adaptive difficulty function while approximating Firebase history and GPS conditions. Severe GPS rejection is mirrored in the simulation rather than directly tested through the Firebase callable.

### Final Testing Results

| **Test** | **Result** |
|---|---|
| Flutter analysis | No issues found |
| Flutter tests | 2/2 passed |
| Quest generator unit tests | 5/5 passed |
| Adaptive difficulty unit tests | 8/8 passed |
| Firebase integration tests | 6/6 passed |
| Total automated tests | 21/21 passed |
| Synthetic GPS recovery checks | 5/5 passed |

Firebase integration tests cover:

- Valid clue completion.
- Rejection when too far from the target.
- Rejection of incorrect clue order.
- Rejection of completion that is too fast.
- Duplicate submissions do not award points twice.
- Rejection of poor GPS accuracy.

Adaptive difficulty unit tests cover:

- Difficulty increases for fast players.
- Difficulty decreases for struggling players.
- Stable difficulty for average performance.
- Moderate GPS noise handling.
- Suppression of unfinished-hunt penalties under GPS noise.
- Difficulty bounds.
- Missing performance history.
- Adaptation after GPS recovery.

**Not covered by automated tests yet:** direct GPS-aware `generateQuest` callable testing, widgets, CI and physical-device GPS recovery.

The evaluation uses synthetic data and proxy metrics. Real-world accessibility, pedestrian safety and player engagement require further verification.

## Building an APK

```bash
flutter build apk --debug --dart-define=USE_EMULATOR=true --dart-define=EMU_HOST=<your computer's IP>
```

Output: `build/app/outputs/flutter-apk/app-debug.apk`. A phone running it needs the emulators running on your computer and on the same Wi-Fi. A plain release build has no backend for Functions and Storage on the free plan.

## Project layout

```text
lib/                 Flutter app (models, services, screens, utils)
functions/           Cloud Functions (completeClue, publishHunt, generateQuest), lib/questGenerator.js, scripts/seed.js, tests
eval/                Fixed scenarios, evaluation and simulation scripts, results.json, results_policy.json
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
- GPS accuracy and distance are checked before clue completion.
- Client-reported GPS accuracy is not independent proof of physical location.
- Location and historical performance are used for quest generation and difficulty adaptation.

## Known limitations

- Backend runs in emulators; no live deployment of Functions or Storage.
- Recognition uses on-device ML Kit labels and passes easily for the `object` type.
- Map tiles are OpenStreetMap; the required attribution is not yet shown in the app.
- Shared photos cannot yet be browsed by other users.
- Geographic validation does not guarantee safe or accessible pedestrian routes.
- Adaptive difficulty evaluation uses synthetic players rather than real-user data.
- Physical-device GPS recovery requires further verification.

## Libraries and attribution

Flutter, Firebase plugins, geolocator, camera, flutter_map, latlong2, Google ML Kit, OpenStreetMap data and tiles.
