# Product Requirements Document (PRD): PulseDeck

- **Document Version:** 1.0 (Client Approval + Stitch UI + Swift Build Spec)
- **Target Platform:** iOS (iPhone & iPad) — Swift, SwiftUI, AVAudioEngine
- **Backend & Cloud:** Firebase (Auth, Firestore, Realtime Database, Remote Config, Storage, Crashlytics, Analytics)
- **Primary Goals:**
  1. Client sign-off on product scope, dual-mode UX, and Apple-compliant music sourcing.
  2. Direct UI/screen generation in Stitch using explicit screen specs and design tokens.
  3. Clean handoff to a Swift/Firebase coding workflow after approval.

---

## 1. Executive Summary

PulseDeck is a dual-mode iOS DJ mixer and non-destructive track editor designed for:
- **Normal Users (Flow Mode):** Auto-aligned blends, one-gesture transitions, drum/beat overlays, quick song trimming, and social-ready exports.
- **Pro DJs (Deck Mode):** Dual decks, tempo/key lock, 3-band EQ & filters, hot cues, loops, beat-grid nudging, FX sends, and mix recording.

### 1.1 Apple Music & App Store Compliance (Critical Scope Note)
- **Full DSP / Editing / Export Engine:** Requires **local/user-owned audio files** (Files/iCloud Drive, AirDrop, DRM-free tracks) and **built-in/Firebase royalty-free beat packs**.
- **Apple-Approved Catalog Integration:** Uses `MusicKit` and `MPMediaLibrary` for compliant discovery, metadata, and playback states. DRM-protected streams **must not** be routed into offline mix export or raw waveform-mutation pipelines.

---

## 2. Signature Differentiator: Transition Ghosting (Magnetic Copilot)

- **Ghost Overlay Preview:** Renders a translucent preview of Deck B's incoming phrase/drop directly over Deck A's outgoing waveform so users spot vocal/snare clashes before blending.
- **Adaptive Execution:** Flow Mode executes a phrase-aligned EQ swap + filter sweep in one swipe; Deck Mode lets DJs lock, scrub, or edit automation keyframes.
- **Mix Recipes:** Stores non-destructive transition snapshots (track IDs/hashes, cue markers, EQ/filter curves) in Firestore without redistributing copyrighted audio.

---

## 3. Core Functional Requirements

### 3.1 Music Sources & Beats
- Folder/file picker with security-scoped bookmarks (`MP3`, `WAV`, `M4A`, `AIFF`, `FLAC` as supported).
- `MPMediaLibrary` & `MusicKit` integration with clear DRM/export eligibility badges.
- Built-in + Firebase Storage downloadable beat/drum packs synced to master BPM.

### 3.2 Dual-Deck DJ Engine (`AVAudioEngine`)
- Independent Deck A & Deck B chains: source node -> time/pitch lock -> 3-band EQ + resonant filter -> FX send/return (reverb, delay, echo-out) -> crossfader & limiter.
- BPM detection, manual beat-grid nudge, tap tempo, 8 hot cues/deck, auto-loops (`1/16` to `32` beats).

### 3.3 Song & Mix Editor
- Non-destructive trim, split, fade curves, gain normalization, and beat-layering tracks.
- Offline export (`M4A/AAC`, `WAV`) for eligible audio; explicit UI lock on restricted streams.

### 3.4 Firebase Backend
- **Auth:** Sign in with Apple, Email/Password, Anonymous/Guest mode.
- **Firestore:** Profiles, `Flow`/`Deck` preference, cue points, beat grids, saved Mix Recipes.
- **Realtime Database:** Optional live party setlist / crowd request queues.
- **Storage:** User custom sample packs, artwork, non-copyrighted mix backups.
- **Remote Config:** Feature flags, featured beat drops, paywall/tier variants.
- **Crashlytics & Analytics:** Audio buffer drops, export success, session telemetry.

### 3.5 Monetization & Compliance
- StoreKit 2 freemium + Pro subscription (Pro Decks, unlimited exports, cloud recipes, extra packs).
- Background audio (`UIBackgroundModes: audio`), `CoreHaptics` detents, demo/guest access for App Review.

---

## 4. Design System & Tokens (Stitch-Ready)

Use these exact tokens across all generated screens:

- **Color Palette**
  - `bg.canvas`: `#090B10` (obsidian studio background)
  - `bg.surface`: `#121622` (cards, pads, inspector sheets)
  - `bg.elevated`: `#1A2030` (active controls, modals)
  - `border.hairline`: `rgba(255, 255, 255, 0.09)`
  - `accent.deckA`: `#00E5FF` (Electric Cyan)
  - `accent.deckB`: `#FFB020` (Warm Amber)
  - `accent.copilot`: `#A855F7` (Transition Ghosting Violet)
  - `status.ok`: `#22C55E` | `status.warn`: `#F59E0B` | `status.locked`: `#94A3B8`
- **Typography**
  - Display / Titles: SF Pro Display (Semibold/Bold, tight tracking)
  - Body / Labels: SF Pro Text (Regular/Medium)
  - Telemetry (BPM, timers, pitch %, cue numbers): Monospaced tabular numerals (`font-variant-numeric: tabular-nums`)
- **Spatial & Tactile Rules**
  - 1px hairline borders, subtle inner glow only on active/playing decks.
  - Minimum 44pt touch targets; thumb-reachable crossfader and transport bar.
  - Explicit source badges on tracks: `LOCAL`, `BEAT PACK`, `APPLE MUSIC (STREAM)`.

---

## 5. Screen-by-Screen Specification (For Stitch UI Generation)

### Screen 1: Flow Mode (Normal User Mixer)
- **Layout:** Top mode switcher (`Flow` | `Deck`) + profile/sync pill; dual stacked smart waveforms with Violet **Transition Ghosting** overlay; one-swipe "Smart Blend" card; bottom beat-layer toggles + "Edit Song" & "Export" CTA.
- **States:** Empty (sample deck prompt), Blending, Export Locked (DRM badge).

### Screen 2: Deck Mode (Pro DJ Console)
- **Layout:** Compact dual deck headers (track title, source badge, BPM, key, `SYNC` toggle); dual synchronized waveforms + Ghosting markers; two interactive jog wheels; 8-pad hot cue/loop matrix per deck; central 3-band EQ knobs, filter pills, FX send buttons, and horizontal crossfader.
- **States:** Playing, Cued, Loop Active, Headphone Cue Selected.

### Screen 3: Music Sources & Beats Hub
- **Layout:** Search bar + segmented tabs (`My Files`, `Apple Music`, `Beat Packs`, `Recipes`); track rows showing artwork, duration, BPM, eligibility badge, and `Load A` / `Load B` / `Edit` actions.
- **States:** Permission prompt, Downloading pack, DRM stream notice.

### Screen 4: Non-Destructive Song & Mix Editor
- **Layout:** Multi-track timeline (Main Track + Beat Layer + Automation Lane); pinch-to-zoom ruler; split/trim/fade/normalize toolbar; top `Cancel` and `Export Mix` actions.
- **States:** Region selected, Rendering progress sheet, Export complete share sheet.

### Screen 5: Account, Cloud Recipes & Paywall
- **Layout:** Apple Sign-In / Guest status card; Firebase sync status; saved Mix Recipes list; StoreKit 2 Pro comparison sheet (`Flow` free vs `Pro Decks & Exports`).

---

## 6. Swift & Firebase Coding Handoff Rules (Post-Approval)

- **Module Layout:** `App/`, `DesignSystem/`, `AudioEngine/`, `MusicSources/`, `Editor/`, `FirebaseSync/`, `Paywall/`.
- **Concurrency:** Isolate `AVAudioEngine` & FFT/waveform extraction off `@MainActor`; publish throttled UI snapshots (`30–60fps`).
- **Protocols:** `AudioSourceProtocol` implemented by `LocalFileSource`, `BeatPackSource`, and `AppleMusicSource`.
- **Milestones:**
  - **M1:** Dual decks + local/beat playback + Flow/Deck shell.
  - **M2:** Folder bookmarks + `MusicKit` + Transition Ghosting + cues.
  - **M3:** Non-destructive editor + eligible export + StoreKit 2.
  - **M4:** Firebase Auth/Firestore/Remote Config/Crashlytics + TestFlight.

---

## 7. Client Sign-Off Checklist

- [ ] Approve Dual-Source Music Architecture (Local/Beats for DSP & export; `MusicKit` for compliant catalog playback).
- [ ] Approve Flow Mode + Deck Mode scope and Transition Ghosting as the MVP differentiator.
- [ ] Approve Stitch visual direction (dark obsidian, Cyan/Amber/Violet tokens).
- [ ] Approve Firebase services & StoreKit 2 tier boundaries.