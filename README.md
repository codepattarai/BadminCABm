# BadminCAB (Court Allocation Board)

A Flutter app for running badminton club sessions: court assignments, match timer, player rest rotation and cost reports.

- **Package:** `com.codepattarai.badmincab`
- **Platforms:** Android (Windows build optional)
- **Desktop (Python) version:** separate repository, `codepattarai/BadminCAB`

## Features

- Automatic court assignments with rest rotation and fixed pairs
- Match and break timer with sound
- Cost reports per date, with CSV export
- Club profiles protected by a 4-digit PIN, backed up as `.bcab` files
- 7-day free trial, then a one-time Pro purchase through Google Play

## Project layout

| Path | Contents |
|---|---|
| `lib/` | App source |
| `lib/license_config.dart` | Trial length, license server address, product ID |
| `android/` | Android project |
| `assets/` | Icons and beep sound |
| `server/` | Cloudflare Worker (`worker.js`) and D1 table (`schema.sql`) for trial records |

## Setup

Needs Flutter (stable), Android Studio with the Android SDK, and Git.

```powershell
flutter pub get
flutter run
```

Release signing needs `android/key.properties` and an upload keystore. Neither is stored in Git.

## Scripts (run from the project folder)

| Command | Purpose |
|---|---|
| `.\test_trial.bat` | Test the trial with a 5-minute limit |
| `.\build_release.bat` | Build the release `.aab` and `.apk` into `..\releases` |
| `.\git_commit.bat ..\commit_msg.txt` | Commit all changes and push |

To set the trial length for one run: `flutter run --dart-define=TRIAL_MINUTES=60`

## Releasing

1. Update `version:` in `pubspec.yaml`. The number after `+` must increase for every Play upload.
2. Run `.\build_release.bat`.
3. Upload the `.aab` in Play Console.

## Licensing notes

- Price and discounts are set on the `badmincab_pro` product in Play Console.
- The trial server stores a hashed device ID and the trial start date.
- The Windows build skips licensing.

## Contact

codepattarai@gmail.com
