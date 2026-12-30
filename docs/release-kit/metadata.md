# Fortegra: App Store metadata

The character count is in brackets.

| Field | Value |
|---|---|
| Name (30) | Fortegra [8] |
| Subtitle (30) | Two-deck DJ mixer & scratch [27] (en-GB only; other locales empty) |
| Category | Music |
| Age rating | To be answered by hand: streamed songs are uploaded by Audius users and may have explicit lyrics |
| Privacy Policy URL | https://for-te-gra-agency.site/privacy-gdpr/ |
| Support URL | https://for-te-gra-agency.site/contact/ |
| Marketing URL | https://for-te-gra-agency.site/ |
| Copyright | 2026 Fortegra |

**Keywords (100)** [95]

```
dj,mixer,turntable,scratch,crossfader,tabla,dhol,beats,remix,decks,bpm,loops,bhangra,vinyl,sync
```

**Promotional text (170)** [139]

```
Two records you can really scratch, tabla and dhol pads, and a crossfader that blends for you. Pick two songs, press play and start mixing.
```

**Description** [1243 of 4000]

```
Fortegra is a beginner-friendly DJ booth with two decks. Put a song on each record, press play and slide from one to the other.

Touch a record to hold it and turn it to scratch, forwards or backwards. When you're ready for the next song, press play on the other deck and Fortegra blends across for you, or take the crossfader and do it by hand.

DECKS
• Two records you can really scratch
• SYNC matches one song's speed to the other
• Scrolling waveforms and a live MIX readout
• Hot cues, beat loops, echo, reverb, filter and EQ
• Key lock keeps the pitch the same when you change tempo

SOUND PADS
• 16 pads: tabla, dhol, ghungroo, drums, air horn and more
• Four rhythm loops that follow the song's tempo

MUSIC
• Stream songs uploaded by artists to Audius
• Listen first, then put a song on Deck A or Deck B
• Browse by country and style, or search
• Import audio files you own from the Files app

FOLDERS
• Save mixes and songs in folders such as Party, Love or Workout
• Open a saved mix to load both songs back onto the decks

New to DJing? "How to mix" explains it in six short steps.

No account needed. Streaming and folders need an internet connection. Imported songs stay on your device. Fortegra does not record or export mixes.
```

## App Review notes

Same text as `asc/app_review_information_notes.txt`:

```
1. HOW TO SEE THE APP'S CORE FEATURE IN 2 MINUTES

No account, sign-in or demo credentials are needed. An internet
connection is needed to stream songs.

1. Launch. After the splash screen the app opens our web page (see
   section 4). In this build that page has no button that leads on to
   the mixer; the steps below apply when the page is switched off.
2. Go through the three introduction screens, or tap "Skip".
3. On "Decks", tap record A and choose a song, then do the same on
   record B.
4. Press play on deck A. Touch the record to hold it and turn it to
   scratch.
5. Press play on deck B. The app blends from A to B. The crossfader
   does the same by hand.
6. Under the decks, open "Sounds" and tap the tabla, dhol, drum and
   effect pads, or switch on a rhythm loop.
7. "Explore": tap a song to listen first, or open its menu for
   "Play on Deck A", "Add to folder" and "Report song".
8. "Folders" keeps saved mixes and songs. "My Music" imports audio
   files the user owns, with "Add from device".
9. "Settings" has "How to mix", "Free up space" and
   "Delete all my data".

2. FUNCTION AND TARGET AUDIENCE

A two-deck DJ mixer for beginners who want to blend, scratch and play
percussion pads over songs.

3. EXTERNAL SERVICES

- Audius open API: song search, charts and streaming. The music is
  uploaded to Audius by its users. "Report song" hides a song on the
  device and sends us a report; we can hide songs for everyone.
- Firebase Realtime Database (Google): folders, saved mixes and song
  reports, stored under a random device ID, and the web page address.
- Firebase Remote Config (Google): settings, the song blocklist and
  the web page switch.
- Firebase App Check (Google): protects the database.
Imported audio files stay on the device. Sound pads are synthesised
in code. No ads, no analytics SDK and no AI service.

4. WEB PAGE AND REGIONAL DIFFERENCES

After the splash screen the app can show a page from our website
inside the app. We switch it on or off remotely with Firebase Remote
Config, which can be set per country. It is currently on in all
countries. Song suggestions in Explore depend on the country the user
picks there.

5. IN-APP PURCHASE

None.
```

## Fix before submitting

- The app opens a web page after the splash with no way on to the mixer, so the description can't be experienced. Fix this, then update sections 1 and 4 of the review notes.
- The privacy page covers website visitors only. It must also cover the app: the random device ID, folders and mixes in Firebase, song reports, Audius streaming, and "Delete all my data".
- Store screenshots (`asc/screenshots/`, six per locale) show the mixer, which users can't reach until the web page is fixed. They were captured from a temporary copy with that page skipped.
- `asctool all` may set every age rating answer to "none". Check the rating by hand afterwards.
- Keywords and screenshot captions have not been reviewed by native speakers.
