# Fortegra

Fortegra is a beginner-friendly, two-deck DJ app for iPhone, built in SwiftUI on top of AVAudioEngine. It has four tabs:

- **Decks** (home): two records you can really scratch (touch to hold, turn to scratch, forwards and backwards), with the crossfader and a live MIX balance between them. Also includes tabla / dhol / drum sound pads and rhythm loops, hot cues (tap to set, × to clear), loops, FX and EQ.
- **Explore**: tap any song to **listen first** (mini player), then press A or B to put it on a deck. Includes trending, reel-ready, most-played and fresh shelves, filtered by country and scene (Bollywood, Hollywood, Punjabi, K-pop, Afro…).
- **Folders**: user folders such as "Party 🎉" and "Love ❤️" that hold saved mixes and songs. You can **add songs from the device** straight into any folder, and **My Music** lists every imported song.
- **Settings**: app-only items (how to mix, "Free up space", songs from your phone, hidden songs, "Delete all my data", version).

Music streams from the open **Audius** API, or comes from files the user owns. **Firebase Realtime Database** stores folders and copyright reports, and **Firebase Remote Config** holds tuning values and the content blocklist. The app has **no sign-in**.

The original product spec is in [fortegra_product_requirements_document.md](fortegra_product_requirements_document.md).

---

## Requirements

| Tool | Version |
| --- | --- |
| Xcode | 16.4 or later (iOS 17.0 deployment target) |
| XcodeGen | `brew install xcodegen` |
| Firebase CLI | `npm i -g firebase-tools` (only to deploy rules and config) |

Swift Package Manager resolves `firebase-ios-sdk` (12.x): FirebaseDatabase, FirebaseRemoteConfig and FirebaseAppCheck.

## Setup

```bash
# 1. Fetch the Firebase config. It is git-ignored and never committed.
firebase apps:sdkconfig IOS 1:298617955583:ios:3fdcec6418e7f78ba058ca \
  --project fortegra-458b8 -o Fortegra/Resources/GoogleService-Info.plist

# 2. Generate the Xcode project (run again whenever files are added or removed).
xcodegen generate

# 3. Open the project and run the "Fortegra" scheme.
open Fortegra.xcodeproj
```

If the plist is missing, the app still launches. It runs offline on the built-in Remote Config defaults, folders are unavailable, and a warning is logged.

**Before an App Store / TestFlight build:** set `DEVELOPMENT_TEAM` in `project.yml` (bundle ID `com.dangduyduong.fortegra`) and run `xcodegen generate` again.

### Deploy the database rules and Remote Config

```bash
firebase deploy --only database,remoteconfig --project fortegra-458b8
```

- Rules: [firebase/database.rules.json](firebase/database.rules.json)
- Remote Config template: [firebase/remoteconfig.template.json](firebase/remoteconfig.template.json)

The Remote Config template is deployed to `fortegra-458b8`. Check the rules before deploying them.

### Tests

```bash
xcodebuild test -project Fortegra.xcodeproj -scheme Fortegra \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

---

## Architecture (MVVM)

```
Fortegra/
├── App/                 Entry point, composition root (AppContainer), navigation state
├── Core/
│   ├── DesignSystem/    Theme tokens + components (platter, waveform, crossfader, knob, meters…)
│   ├── Extensions/      Color hex, formatting, user-safe error messages
│   └── Utilities/       Logging, waveform math
├── Models/              Plain value types: Track, Audius DTOs, AppConfig, Explore, Folder
├── Services/            Side effects live here, behind protocols where useful
│   ├── Audio/           MixerEngine, DeckController, DeckLoader, sound pads, loop sequencer, cache
│   ├── Firebase/        Bootstrap, Remote Config, Realtime Database, FolderStore, connection monitor
│   ├── Networking/      HTTPClient + Audius API client
│   └── Storage/         Preferences, imported music (LocalMusicLibrary)
├── ViewModels/          @Observable @MainActor view models, one folder per feature
│   └── Root · Splash · Onboarding · Main · Decks · Explore · Folders · Settings
├── Views/               SwiftUI views only; no networking or Firebase calls
│   └── Root · Splash · Onboarding · Main · Decks · Explore · Folders · Settings
└── Resources/           Assets, PrivacyInfo.xcprivacy, (git-ignored) GoogleService-Info.plist
```

- **Views** read state from a view model and send user intents to it. They never touch services.
- **ViewModels** own presentation state and call services. They are `@MainActor` and use `@Observable`.
- **Services** wrap AVAudioEngine, Firebase, the file system and URLSession. `AppContainer` builds each service once and injects it.

### App flow

1. **Splash**: shows "Warming up the decks…" then "Ready to mix". Behind the scenes it starts the connection monitor and fetches Remote Config, but waits at most 2.5 s; a slow fetch finishes in the background and the real-time listener applies it. It stays up for at least 1.6 s. As soon as it is ready, the main screen is built underneath it, so the splash and onboarding fade into a fully drawn screen (no black flash).
2. **Onboarding (3 screens)**: "Two songs. One mix." → "Add desi flavour." → "Save every vibe." It is shown once, then remembered.
3. **Main tabs**: Decks (home), Explore, Folders and Settings. The first time Decks opens, a "How to mix" banner offers a six-step beginner guide. The guide can be replayed from the "?" button or from Settings.

### Decks screen

| Area | What it does |
| --- | --- |
| Header | Live master BPM (pulses on the beat), "?" guide, **Save** to a folder |
| Waveforms | Scrolling 8-second waveforms for both decks, with hot-cue flags |
| Deck columns | Spinning platter (vinyl mode, see below), song info (tap to change song), overview strip (tap to seek), CUE / PLAY, SYNC, tempo |
| Centre console | Level meters, a **MIX** readout of how much of each deck is heard (for example "70 MIX 30"), and the crossfader |
| Panel tabs | **Sounds** (16 pads + 4 rhythm loops), **Cues** (tap to set or jump, × or long-press to clear), **Loops**, **FX** (echo, reverb, filter), **EQ** (hi/mid/low, volume, tempo, key lock) |

### Changing songs smoothly

- **Play on the other deck.** If one deck is playing and you press ▶ on the deck nobody can hear (crossfader on the other side), [MixerEngine](Fortegra/Services/Audio/MixerEngine.swift) blends into it over about 8 beats (3–6 s). It uses an equal-power crossfade, a bass swap halfway and a filter sweep on the old song, then pauses the old song. Tempo is matched only when the two songs are already within 6 %, so nothing sounds sped up. Touching the crossfader at any point stops the automatic blend and gives you control.
- **New song on a playing deck.** The old song keeps playing while the new one downloads; the deck shows "Next: …" with progress. When it's ready, the old song fades out (0.3 s), the new one starts and fades in (0.5 s). If the download fails, the old song keeps playing and a toast explains.
- Loading a song opens and measures the file on a background thread, so the screen never freezes.

### Vinyl mode (scratching)

A finger on the record holds it still, the same way a hand stops real vinyl, whether the deck is playing or paused. While you drag, [DeckController](Fortegra/Services/Audio/DeckController.swift) plays the slice of audio the needle passes over. Each slice is resampled into the time your finger took, so:

- pitch rises and falls with speed, at up to 8×;
- dragging backwards plays the audio in reverse;
- holding still is silent.

When you let go, the record carries on from where you left it. Scratch audio comes from a separate file reader, and a small grain queue keeps the sound tight to the finger.

### Listen first (previews)

[PreviewPlayer](Fortegra/Services/Audio/PreviewPlayer.swift) streams a song with `AVPlayer`, or plays an imported file, without touching the decks:

- Tapping another song silences the previous one at once (AVPlayer otherwise keeps playing the old item until the new stream has buffered), then fades the new one in when its sound starts.
- Starting a preview fades the decks out quickly and pauses them and any rhythm loops.
- Putting a song on a deck, or pressing play on one, stops the preview.
- The mini player appears in Explore, in folders and in My Music.

### Sound pads

All 16 pad sounds and 4 rhythm loops are **synthesised in code** ([SoundBank.swift](Fortegra/Services/Audio/SoundBank.swift)), so there are no sample files and no sample licences:

- **Tabla**: Na, Tin, Ge, Dha
- **Desi**: Dhol, Tilli (dhol rim), Ghungroo, Snap (chutki)
- **Drums**: Kick, Snare, Clap, Hi-hat
- **FX**: Air horn, Siren, Laser, Riser
- **Loops**: Tabla theka, Dhol bhangra, House beat, Shaker groove. These follow the master BPM.

### Music sources

**Audius** (open API, no key):

| Purpose | Endpoint |
| --- | --- |
| Trending | `GET /v1/tracks/trending?genre=&time=week\|month\|allTime&app_name=Fortegra` |
| Underground | `GET /v1/tracks/trending/underground?app_name=Fortegra` |
| Search | `GET /v1/tracks/search?query=&sort_method=popular&app_name=Fortegra` |
| Stream | `GET /v1/tracks/{id}/stream?app_name=Fortegra` |

Explore shelf sources:

- **Trending**: trending this week.
- **Reel-ready**: tracks no longer than `reel_max_seconds`.
- **Most played**: all-time trending.
- **Fresh**: underground trending.
- **Country filter**: each country shows popular searches for its own scenes, because Audius has no per-country charts. Changing country clears the list at once (loading rows), runs the 5 scene searches in parallel, and caches the result for the session. Shelf subtitles name the scenes used (e.g. "Most popular Bollywood, Punjabi & Desi Hip-Hop songs").

Tracks are downloaded to Caches so that AVAudioFile can seek, loop and analyse the waveform. The cache has an LRU size limit set by Remote Config. Settings calls this "Free up space" (songs kept after playing, so they start faster); clearing it never removes the songs on the decks.

Loading a song opens and measures the file on a background thread (reading an MP3's length scans the whole file), then warms up the audio engine so Play is instant. Waveform analysis runs at utility priority.

**My Music / Add from device.** Users import audio files they own through the Files app (at most 200 MB each), from My Music or from inside any folder. Files are copied into Application Support and play only on that device. A folder stores only a reference to the song.

### Audio graph

For each deck:

```
AVAudioPlayerNode → TimePitch → EQ (low/mid/high + LP/HP filter) → Delay → Reverb → channel mixer (+ level tap) ─┐
Loop sequencer (AVAudioSourceNode, tabla/dhol/house/shaker) → loop channel ──────────────────────────────────────┤
Sound-pad voices (8 × AVAudioPlayerNode) ────────────────────────────────────────────────────────────────────────┤
                                                                                  master mix → Peak limiter → output
```

Deck chains run at a fixed 48 kHz, and the channel mixer converts that to the hardware rate. If a file arrives in a different format, the mixer stops the graph, rewires that one deck and resumes, because rewiring a running graph would crash AVAudioEngine. After a configuration change the engine restarts and resumes the decks that were playing. Unplugging headphones pauses both decks.

### Firebase usage

**Realtime Database.** No auth; access is protected by the rules described below.

- `/library/{deviceId}/folders/{id}`: `name`, `emoji`, `color`, `createdAt`
- `/library/{deviceId}/items/{id}`: a saved mix (two tracks with positions, tempos and crossfader) or a saved song, plus the `folderId` it belongs to
- `/reports/{trackId}/{deviceId}`: write-once `true` when someone taps **Report song**. Nobody can read it from the app; review reports in the console.

Writes are local-first (offline persistence is on). Deleting a folder removes it and its items in one multi-path update.

**Remote Config keys** (only `company_page_enabled`, `blocked_terms` and `blocked_track_ids` are set in Firebase; the rest use the built-in defaults in `AppConfig.swift` until you add them in the console):

| Key | Used for |
| --- | --- |
| `company_page_enabled` | Shows the promotion page after the splash (off by default). Its address is `/company_page/main` in Realtime Database |
| `audius_api_host`, `audius_app_name` | Audius API host and app name |
| `trending_time_range` | Default trending window |
| `max_track_minutes`, `cache_limit_mb` | Track length and cache size limits |
| `tempo_range_percent` | Tempo slider range |
| `smart_blend_beats` | Not used (the automatic blend is a fixed ~8 beats); kept so older builds keep working |
| `feature_sound_pads` | Shows or hides the Sounds panel |
| `default_region` | Country filter selected on first launch |
| `reel_max_seconds` | Maximum song length for the Reel-ready shelf (60–300) |
| `blocked_terms` | Comma-separated words; any song whose title or artist contains one is hidden |
| `blocked_track_ids` | Comma-separated Audius track IDs to hide |
| `maintenance_message` | Banner text |

Updates apply live through the real-time listener. Every value is validated and clamped on the device.

---

## Copyright and App Review

Fortegra **does not include commercial Bollywood or Hollywood releases**. Those songs are owned by labels such as T-Series, Sony and Universal, and an app cannot stream them without a licence. The unofficial JioSaavn, Spotify and YouTube "APIs" break their terms and App Review guideline 5.2.3. This build deliberately uses only the following sources:

1. **Audius** catalogue: artist-uploaded music, streamed through the official open API, with an "AUDIUS" source badge on every song.
2. **My Music**: files the user already owns, kept on the device only.
3. **Synthesised pads and loops**: generated by code, with no samples.

Safety nets for uploads that infringe:

- **Report song** in every track menu writes to `/reports` and hides the song on that device immediately.
- **`blocked_terms` / `blocked_track_ids`** in Remote Config hide songs for everyone within minutes, with no app update. A starter list of major-label artist names is already deployed; extend it whenever a report comes in.
- Settings shows how many songs the user has hidden and lets them restore those songs.

**App Store checklist:**

- Use only the app's own UI with Audius or original music in screenshots, previews and the description. Do not name famous songs or artists.
- Suggested review note: *"Fortegra streams music only from the Audius open API (music uploaded by artists, accessed through Audius's public developer API) or from files the user imports from their own device. Sound pads are synthesised in code. Users can report songs; reported or blocklisted songs are hidden via Firebase Remote Config. No sign-in is required."*
- Age rating: user-generated music may contain explicit lyrics, so answer the questionnaire accordingly.

---

## Security and leak prevention

**No secrets in source.**

- The repo contains no API keys or tokens.
- `GoogleService-Info.plist` is git-ignored (see [.gitignore](.gitignore)). Audius needs no key.
- Firebase iOS API keys are identifiers, not secrets. Even so, restrict the key in **Google Cloud Console → APIs & Credentials** to the iOS bundle ID `com.dangduyduong.fortegra`.

**Locked-down database.**

- Root reads and writes are denied, so nobody can list other devices' libraries or read reports.
- A library path must be an uppercase UUID. Every field is schema-validated, unknown fields are rejected, artwork must be `https://`, and numbers are range-checked.
- Reports are write-once and cannot be read.
- These rules were verified with 14 unauthenticated REST probes (valid writes accepted, bad colour / http artwork / extra field / bad device ID / report overwrite / listing rejected), all of which behaved as expected. The old `/parties` path is now rejected.

**App Check.** The Debug provider is used in DEBUG builds and DeviceCheck in Release. To enforce it:

1. Firebase Console → App Check: register the app with DeviceCheck (upload the .p8 key).
2. Add the debug token that is printed on first debug launch.
3. Turn on **Enforce** for Realtime Database.

**Remote Config can't redirect traffic.**

- `audius_api_host` must be `https://` on `audius.co` or a subdomain of it; anything else falls back to the default.
- All numbers are clamped, enums are allow-listed, and lists are trimmed and capped.

**Imported files are sandboxed.**

- Files are opened with security-scoped access and copied, never referenced in place.
- Track IDs are validated so a crafted ID cannot address a path outside the import folder.

**Network hygiene.**

- HTTPS only, on an ephemeral `URLSession` with no cookies or URL cache.
- Audius sometimes answers with HTTP 500 or times out. Requests are retried twice (after 0.4 s and 1.2 s) on 5xx, 429 and timeouts. Explore shelves load independently, so one failed request never blanks the page, and style charts that fail or return few songs fall back to a popular search. `time=year` is not used because Audius rejects it with HTTP 400.
- Query values use strict percent-encoding.

**No data leaks in logs or UI.**

- `os.Logger` with private interpolation by default.
- Users see friendly messages instead of raw system errors.
- Firebase logging is set to `.error` in Release.

**Privacy.**

- No tracking and no sign-in. The only identifier is an anonymous random device UUID.
- It is declared in [PrivacyInfo.xcprivacy](Fortegra/Resources/PrivacyInfo.xcprivacy) along with the required-reason APIs: UserDefaults and file timestamps.
- **Delete all my data** (Settings) stops playback, empties both decks, deletes `/library/{deviceID}` from the Realtime Database, deletes imported songs, kept songs and every `pd.*` preference, then creates a new random device ID and restarts at onboarding. Reports already sent stay in `/reports` (write-once, keyed by the old random ID only).
- Cached and imported audio use file protection. The stream cache is excluded from iCloud backup; imported songs belong to the user, so they are backed up like other personal files.

**Debug hooks are stripped from Release.** Hooks such as `PD_DEMO_PREVIEW`, `PD_FOLDER_ROUTE`, `PD_SWITCH_REGION`, `PD_OPEN_PICKER` and `PD_DEMO_ERASE` are for screenshots and smoke tests only. [DebugAutomation.swift](Fortegra/App/DebugAutomation.swift) sits entirely inside `#if DEBUG`.

**Memory-leak prevention.**

- Escaping closures, timers and notification observers capture `[weak self]`.
- Observer tokens are removed in `deinit`.
- Realtime Database listeners are wrapped in a `DatabaseObservation` token that removes the observer when the token is cancelled or deallocated.
- The two decks and their level-meter taps live for the app's whole lifetime, so nothing re-installs taps. Audio-thread code shares state with the UI only through locks.
- Search debounce and toast timers are cancellable `Task`s, cancelled on replacement.

---

## Not in this build

These PRD items are not included:

- the multi-track **Editor** screen (PRD screen 4)
- StoreKit paywall / subscriptions
- recording/export

Account sign-in, Party mode and Flow mode were removed on purpose.
