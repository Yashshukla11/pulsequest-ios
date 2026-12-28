# PulseQuest for iPhone and Apple Watch

A SwiftUI fitness game for iPhone (iOS 17+) with a watchOS 10+ companion, 42 animated exercise guides and a [separate Python form review and leaderboard service](https://github.com/Yashshukla11/pulsequest-backend). The guided workouts, local journal and avatar work without a server. League and live form review use the Python API.

## Run the native app

1. Unzip the project on a Mac with Xcode, the iOS and watchOS platforms installed, and an Apple development team that can sign both HealthKit targets. Keep all the folders together.
2. Open **PulseQuest.xcodeproj**. In **Signing.xcconfig**, replace `com.pulsequest.training` with your unique reverse-domain identifier. The Watch identifier inherits it with the suffix `.watchkitapp`.
3. In **Signing & Capabilities**, choose the same Team for **PulseQuest** and **PulseQuestWatch**. Both targets already include HealthKit entitlements. The Watch Info.plist enables workout processing. Leave automatic signing on.
4. Select **PulseQuest** and your iPhone as the run destination, then press Run. Install the companion on the paired Apple Watch. Use the **PulseQuestWatch** scheme to run the Watch target directly if needed.
5. On iPhone, go to **Today → Connect Apple Health** and choose the data to share. Launch PulseQuest on the Watch and allow workout recording when starting a workout. The iPhone can also use **Today → Watch icon → Use iPhone steps only**.
6. Open **Train** and tap **Start 10 min session**. Camera, account and Watch are optional. The simulator can preview training, profile and journal screens. Use a real paired set to check the camera, HealthKit and Watch behavior.

**For form review or competition**, follow the [server instructions](https://github.com/Yashshukla11/pulsequest-backend#readme). Enter the trusted server address under **League → Connect to league**. A league login opens a separate local profile. A guest workout stays in the guest journal.

## What to try

| Screen | Actions |
| --- | --- |
| Today | Customize your name, outfit, hair, skin and step goal. View personal XP, streak, quests and activity. |
| Activity & devices | Check the step source, walking/running and cycling distances, active energy, exercise minutes, latest heart rate, flights climbed and up to 100 recent Health workouts from the past 30 days. Missing samples display a dash. |
| Train | Choose full body, weight management, endurance, strength, mobility or yoga. Set experience and avoid jumps, deep knee bends or overhead reaches. Shuffle or preview the order. |
| Guided session | Follow the loop, spoken countdown and next exercise. Pause and resume, or save a partial workout. With review enabled, tap **My avatar** during work to see detected positions. Tap **Guide** to switch back. |
| Journal | Replay a private recording, remove the video, review individual exercises, check referee approval, revisit the guides and log meals with optional calories. |
| League | Compare approved points and minutes for the player’s area, city or whole league. Filter by gender group and day, week or all time. Pull to refresh. |
| Apple Watch | Follow iPhone cues and see live heart rate and active energy when available. Start an independent run, walk, yoga, gym, mindfulness or cycling session. End on the Watch if the devices disconnect. |

## How a workout is built

The planner filters moves by the player’s settings. It favors warm-ups at the beginning, the requested focus in the middle and cool-down movements at the end. Weight management favors cardio and strength. The selected ability and restrictions drive the choice. The app makes no assessment of a person’s abilities from their appearance. A saved seed reproduces the sequence until the player shuffles or changes settings. Each 15 consecutive intervals contains distinct moves. Longer sessions revisit exercises.

| Total | Intervals | Demo and preparation | Active time |
| --- | ---: | ---: | ---: |
| 10 min | 15 | 2 min 30 sec | 7 min 30 sec |
| 20 min | 30 | 5 min | 15 min |
| 30 min | 45 | 7 min 30 sec | 22 min 30 sec |

Every interval has 10 seconds to preview and 30 seconds to follow along. The clock switches automatically. The app pauses when it leaves the foreground during a workout. The bundled guides are original, silent H.264 loops. Narration comes from speech synthesis on the phone.

## Data and game rules

- The device owner’s HealthKit readings are independent of the league account. Health and phone step sources are never added together by the app. The Watch saves workouts to Health. A phone timer alone does not create measured Health records.
- One minute of guided work earns 1 personal XP, capped at 30 per day. Logging distinct meal categories earns 2 XP each for up to three categories. A level takes 100 XP. Calories do not drive points. A streak day needs at least 60 active seconds in one session. Personal XP cannot raise a league score.
- Recording is off by default. To record, stand facing the front camera with the phone upright and leave space for hands and feet. The full, silent video stays in the phone journal. A separate switch sends sampled images during work intervals to the selected server. These may show a face, clothing, other people or the room. Only use this with a trusted operator and a private space. There is no video picker.
- The account token is kept in Keychain. Journals, settings, meals and movies are stored locally by profile and excluded from device backup by this app. They do not follow a user to a different phone. Signing out preserves the local journal. Deleting a league account removes its server records and its journal on this phone. Other devices may retain their local copies.
- The service estimates pose matches and provides cues. A front view cannot reliably evaluate depth, rotation, balance, comfort or safety. A match is not an identity check or a guarantee of correct technique. Ranked workouts require a trusted in-person witness. No automated claim of 100% identity verification is made.

## Verification

The shared Swift tests cover 432 configurations, all 42 target poses, alternate sides and interval boundaries. Run them from this repository with the Swift command-line tools.

```sh
mkdir -p build
swiftc -swift-version 5 Shared/*.swift Tests/CoreTests.swift -o build/CoreTests
./build/CoreTests
```

For the Swift networking test, start a disposable instance of [pulsequest-backend](https://github.com/Yashshukla11/pulsequest-backend) on port 4297 first. The test creates and removes a temporary account.

```sh
swiftc -swift-version 5 Shared/*.swift iPhone/Art.swift iPhone/Account.swift Tests/ClientTests.swift -o build/ClientTests
./build/ClientTests
```

The development machine had Swift command-line tools and a macOS SDK. Platform syntax, project references, video metadata and the macOS-compatible portion of the SwiftUI code were checked. The iPhone and Watch SDKs were unavailable. Complete the [device checklist](Tests/Devices.md) before distributing the app.

## Update the exercise references

The backend includes its own copy of the 42 reference poses as JSON. To change movements, check out both repositories in the same parent folder. Run these commands from the iOS repository. Review and commit the updated catalog in the Python repository with its tests.

```sh
mkdir -p build
swiftc -swift-version 5 Shared/*.swift Tools/ExportCatalog.swift -o build/ExportCatalog
./build/ExportCatalog > build/catalog.json
cp build/catalog.json ../pulsequest-backend/pulsequest/catalog.json
```
