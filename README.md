<div align="center">

# OpenLyrics

**Word-by-word lyrics that move with your music — on your Mac's lock screen and desktop.**

For Apple Music and Spotify. Kinetic typography in your album's colors, with icons for the words
that have one. Free, open, no account.

[![Release](https://img.shields.io/github/v/release/Ayanprakash35/OpenLyrics?label=release)](https://github.com/Ayanprakash35/OpenLyrics/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

### [⬇ Download OpenLyrics](https://github.com/Ayanprakash35/OpenLyrics/releases/latest/download/OpenLyrics.dmg)

<!-- DEMO VIDEO: on github.com, edit this file and drag the .mp4 right here — GitHub uploads it and
     inserts a player link. See docs/media/README.md for the recordings planned. -->

<img src="docs/images/stack-per-word.png" alt="Stack style: the word being sung in a green box, the word before it big above in teal, icons beside them" width="720">

</div>

---

## Contents

- [What it does](#what-it-does)
- [Styles](#styles)
- [Colors](#colors)
- [Effects and easter eggs](#effects-and-easter-eggs)
- [Install](#install)
- [Using OpenLyrics](#using-openlyrics)
- [Troubleshooting](#troubleshooting)
- [How it works](#how-it-works)
- [Privacy](#privacy)
- [Building from source](#building-from-source)
- [Credits](#credits)

## What it does

OpenLyrics sits in your menu bar and watches what Apple Music or Spotify is playing. It finds the
song's time-synced lyrics and sets them in motion one word at a time: the word being sung lands in
a highlight box that fills as it's sung, the words before it rise, shrink and fade, and everyday
words — *you, love, call, rain, fire, night, angels, pizza…* — get a little animated icon. The
colors come from the album cover, and everything bounces gently on the beat.

It's at its best on the **lock screen**: lock your Mac with music playing and the lyrics keep going
over your wallpaper. Your display still dims and your Mac still sleeps as usual, unless you turn on
**Keep the screen awake**.

- **Twenty-one styles, or a mix** — Kinetic, Scenes, Screens and Posters, previewed live in OpenLyrics' window; Mix switches between your picks as the song plays.
- **Over 1,400 icon words** — SF Symbols in the album's colors, plus emoji where no symbol fits.
- **Colors from the cover** — every word its own color, or blended gradients; or pick your own.
- **Bounces to the beat** — from the singing's timing, or from your Mac's sound output.
- **Effects and easter eggs** — rain when it rains, a car driving by when one's sung about, the
  lyrics branching into a constellation at a bridge, and surprises for particular songs.
- **Many languages** — Hindi, Spanish, Korean, Japanese, Chinese and more, with icon words in
  those languages (romanized Hindi and Devanagari included).
- **Fast, accurate lyrics** — word-timed where available, cached for offline replays.
- **Out of the way** — click-through, on every Space, alongside full-screen apps, hidden while
  paused, nothing in the Dock.

<!-- SCREENSHOTS: add lock-screen photos here, one per song, e.g.
     <img src="docs/media/screenshots/<song>-lockscreen.png" width="360"> -->

## Styles

Twenty-one styles in four groups, or several at once with **Mix**. Open the window from the menu bar
to watch each one play before you use it.

<img src="docs/images/window.png" alt="The OpenLyrics window" width="720">

### Kinetic — words that move

| Stack | Fisheye | Icon Stack | Fisheye Icons |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/stack-per-word-2.png" width="200"> | <img src="docs/images/lens.png" width="200"> | <img src="docs/images/visual.png" width="200"> | <img src="docs/images/fisheye-visual.png" width="200"> |
| Each sung word drops onto a tilted pile that sways in 3D. | Three words under a magnifier: the sung one swells, its neighbours curl away. | A straight stack of words, each with its own little picture. | The magnifier, with pictures beside the words. |

| Globe | Wave | Spotlight | Lines |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/globe.png" width="200"> | <img src="docs/images/wave.png" width="200"> | <img src="docs/images/spotlight.png" width="200"> | *one line at a time* |
| The whole song wrapped round a ball that turns to the sung word. | The line rides a slow ripple. | One giant word at a time. | The plain one: a line fills in word by word, the next waiting underneath. |

### Scenes — words that draw

| Code | Code Icons | Branches | Web | Constellation |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/images/codestyle.png" width="160"> | <img src="docs/images/codestyle-visual.png" width="160"> | <img src="docs/images/branches.png" width="160"> | <img src="docs/images/web.png" width="160"> | <img src="docs/images/constellation.png" width="160"> |
| Lines typed into an editor, syntax colours and all, with a red caret. | The editor, with pictures beside the words. | A path grows across the screen, lighting a dot for every word. | Each line strings itself into a web, one thread per word. | Each line becomes a little star map, word by word. |

### Screens — words on a phone

| Messages | Wallet | Map Walk | Notifications |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/imessage.png" width="200"> | <img src="docs/images/money.png" width="200"> | <img src="docs/images/map.png" width="200"> | <img src="docs/images/notifications.png" width="200"> |
| A chat thread: their lines type in grey after a "•••", yours into the field and up in blue, turn about. Runs share one tail, the sung word swells, the screen clears every few messages, and places become real Maps cards, with tapbacks, replies and bubble effects. | Every line a payment under a Cash card, with a balance that rises and falls and Apple Pay ticking some through. | A stroll through San Francisco on a real map, dropping a pin and a callout for each line. | Lines pile up as alerts from different apps, collapsing into stacks, with a Now Playing widget now and then. |

Screens keep Apple's own colors and typeface, whatever you set under Look.

### Posters — words on a whole page

Bigger than the rest: on the lock screen each fills the whole screen, edge to edge, with its own
background, type and colors. They fill a second display too, such as an iPad over Sidecar, while
you work on the first. (On the main display, where they'd cover your windows, they stay a card.)
The lock screen's date and time (in your own clock style), and your picture and name, are drawn
back on top just where macOS has them, in ink that suits each poster (**Clock and name over posters** under Screen turns that off).

| Cascade | Cascade Night | Marker |
| :---: | :---: | :---: |
| <img src="docs/images/cascade.png" width="260"> | <img src="docs/images/cascade-night.png" width="260"> | <img src="docs/images/marker.png" width="260"> |
| The song's whole album cover, as tall as the screen, its sides melting into its own blurred colors. If Apple Music has a moving version of the cover, it plays. Instrumentals, and songs whose lyrics can't be found, show just their cover, whatever the style. Words come out of the distance one behind another, and each flies past you in a streak of blur as the next takes its place, with sparks, and [Open Glow](https://github.com/Ayanprakash35/Open-glow)'s light in the cover's colors flowing round the screen's edge. | Lavender white and mint on black: the next few words wait in a little stair above the sung one, which drops out of sight when it's done. | A page of invented prose, zoomed right in, with the line set into it in bold. A highlighter sweeps along it letter by letter as it's sung while the page pans to keep up, then the camera sweeps across to the next phrase, both pages on screen as it passes — a different way each time, sometimes a zoom. |

| Ticker | Billboard |
| :---: | :---: |
| <img src="docs/images/ticker.png" width="260"> | <img src="docs/images/billboard.png" width="260"> |
| The sung pair of words in a yellow box, the row running on to both edges, and the whole page filled with the rest of the song racing past — sharp next to the row, blurrier further out. | Huge slanted words on black, a phrase at a time: each pops in as it's sung, the newest pink, the rest of its phrase white, earlier phrases blue, the whole block set as big as it'll go. |

Posters keep their own look too.

### Mix

Tick the styles you want with the circles in the window's list (or **Mix** on a style), switch Mix on,
and OpenLyrics moves between them as the song plays — every line, every 2 or 4 lines, every verse
(at a pause or an instrumental break) or every song — cross-fading at each change. **Shuffle** gives
each song its own order.

Keep as many mixes as you like: **+** beside **Mixes** in the list makes a new one, each with its own
styles, pace and order. Click a mix to edit it (click its name to rename it) and flip its switch to
play it. With more than one, the menu bar lists them by name.

### A size for each style

Some styles feel right bigger, some smaller. Pick a style in the list and set **<Style> size** under
Look; it sticks to that style alone, in a mix too. **Scale** still sizes every style at once. For a
poster, 1 fills the screen and more zooms in.

## Colors

With **Auto Sync with Album** on, OpenLyrics reads up to four distinct colors from the cover art:
a green and blue cover gives green and blue lyrics, and a black-and-white one white, silver and
gray. Two ways to use them:

| Each Word Its Own Color (default) | Blend Colors Within Words |
| :---: | :---: |
| <img src="docs/images/stack-per-word.png" width="340"> | <img src="docs/images/stack-blended.png" width="340"> |
| Every word's box, text and icon takes the next of the cover's colors. | Every word blends the same gradients: text from one cover color to another, the box from a third. |

Or turn Auto Sync off and pick the **Lyric Text**, **Highlight** and **Secondary Text** colors
yourself.

## Effects and easter eggs

Some words set something off around the lyrics:

| Rain, snow, fire… | Cars and other vehicles |
| :---: | :---: |
| <img src="docs/images/effect-rain.png" width="340"> | <img src="docs/images/effect-car.png" width="340"> |
| *rain, storm, snow, fire, stars, hearts, money, party, thunder* — in several languages | *car, truck, train, plane, boat…* and makes and models: a Cadillac, a Rover, a Range Rover, a Lambo |

| A bridge | Easter eggs |
| :---: | :---: |
| <img src="docs/images/effect-bridge.png" width="340"> | <img src="docs/images/effect-flag.png" width="340"> |
| When a song mentions a bridge, the lyrics branch out into a constellation for a few lines: each word a star, joined to the last. | Particular songs get their own touch — it rains all through *Iris*, and a French flag pops up in *Viva la Vida*, in any version. There are a few more to find. |

Effects are spaced out, so a chorus that says "rain" ten times doesn't drizzle nonstop. Turn them
all off with **Effects and easter eggs** in the window's Look tab.

## Install

**1. Download** — [**OpenLyrics.dmg**](https://github.com/Ayanprakash35/OpenLyrics/releases/latest/download/OpenLyrics.dmg),
open it and drag **OpenLyrics** onto **Applications**.

**2. Approve it (first time only)** — OpenLyrics isn't from the App Store, so macOS blocks it the
first time. Open it from Applications, click **Done** when macOS says it was blocked, then go to
**System Settings › Privacy & Security**, scroll to **Security** and click **Open Anyway**.

<details>
<summary>Comfortable with Terminal? Step 2 in one line</summary>

```bash
xattr -dr com.apple.quarantine /Applications/OpenLyrics.app
```

</details>

**3. Allow access to your player** — play a song. macOS asks whether OpenLyrics may access Music
or Spotify: click **OK**. OpenLyrics only reads the track, its position and its artwork; it never
controls playback.

**4. Lock your Mac** with the music playing.

**Updating:** download the new version and replace the app. Older versions are on the
[Releases](https://github.com/Ayanprakash35/OpenLyrics/releases) page.

Requires macOS 14 or later (14.2 or later for React to the Music without a screen recording), and
the Apple Music or Spotify desktop app.

## Using OpenLyrics

### The window

Choose **Open OpenLyrics…** in the menu bar menu (`⌘,`). While the window is open, OpenLyrics shows
in the Dock.

- **The list** on the left has your mixes at the top, then every style in its group. Click one to preview
  it; the green **ON** marks the one in use.
- **The preview** plays the style (or the mix) on a built-in track, over a lock screen. Under it:
  **Use Style**, **Mix** (add it to the mix) and the pin (show it in the menu bar menu).
- **Now playing** across the top, with a dot each for Music and Spotify — click one for a checklist
  of what's needed before lyrics appear.
- **The inspector** on the right:
  - **Look** — font (SF Pro, SF Rounded, New York, Helvetica Neue, Avenir Next, Futura, Didot),
    size, scale and the selected style's own size; album colors or your own; icons, effects, bounce, react to the music, save energy.
  - **Screen** — lyrics on the lock screen, the track name, keeping the screen awake, showing them
    while unlocked, position, display, and a lock-screen preview.
  - **Lyrics** — timing, reload, sources, players, open at login, clear the cache.

### The menu bar

The menu is just the quick stuff: the now-playing card, **Open OpenLyrics…** (`⌘,`), your pinned
styles, **Mix** on or off (or each of your mixes by name), **Lyrics on Lock Screen**, **Show While Unlocked**, **Reload Lyrics**
(`⌘R`) and Quit. Everything else (size, display, timing, sources, players, open at login) is in the
window.

## Troubleshooting

**No lyrics appear.** The card's status line says why:

- *No access to Music/Spotify* — choose **Allow Access in System Settings…**, turn on your player
  under OpenLyrics in **Automation**, then **Try Again**.
- *No lyrics found* — no source has synced lyrics for this recording; live and alternate
  versions often don't.
- *Lyrics services unreachable* — OpenLyrics retries every 30 seconds. Some networks block
  `lrclib.net`; NetEase and Kugou usually still work, and OpenLyrics stops waiting for a blocked source.

**Lyrics run early or late.** OpenLyrics already waits out your headphones' or speakers' delay
(Bluetooth adds about a fifth of a second; **Match headphone delay** under Lyrics). If one song is
still off, set **This song** sooner or later under **Lyrics › Timing**: it's remembered for that
song alone. **Every song** shifts them all.

**Apple Music pauses for a moment when I lock or unlock.** Apple Music does that whenever an app
is *recording the screen*: it re-checks its copy protection as the recording stops at lock and
starts at unlock. OpenLyrics never records the screen — React to the Music uses a Core Audio
process tap, which isn't a screen recording (on macOS 14.2 and later). If it still happens, look
for another app recording the screen: the purple indicator in the menu bar, or **System Settings ›
Privacy & Security › Screen & System Audio Recording**.

**Nothing on the lock screen.** The lock-screen overlay uses a private macOS window-server
feature. If a macOS update removes it, **Lyrics on Lock Screen** is greyed out in the menu and the desktop
overlay keeps working. If lyrics don't appear above your lock screen, try a higher level and
relaunch:

```bash
defaults write com.openlyrics.app lockScreenSpaceLevel -int 500
```

**Check the lyrics sources from Terminal** — prints what each source finds, never the lyrics:

```bash
/Applications/OpenLyrics.app/Contents/MacOS/OpenLyrics --lookup "Song Title" "Artist" 215
```

**Watch the log:**

```bash
log stream --level info --predicate 'subsystem == "com.openlyrics.app"'
```

## How it works

1. **What's playing.** Music and Spotify announce playback changes; OpenLyrics listens, and asks
   the player over AppleScript for the track, its artwork, and — every 1¼ seconds while lyrics
   show, every 30 otherwise — the position and length. A clock carries the position forward smoothly between samples.
2. **Finding lyrics.** LRCLIB, NetEase and Kugou are asked at once, and the lookup ends as soon as
   a word-timed exact match arrives (or 1.5 s after one that's word-timed, 3.5 s after one that only
   times lines, since guessed word times run early or late). Results are matched by title —
   with "Remastered", "Radio Edit" and the like removed — artist and length, then cached.
3. **Colors.** The cover is shrunk, converted to CIELAB and clustered; distinct, vivid color
   families become the palette. Apple Music doesn't hand over the artwork of streamed songs, so
   for those the cover comes from the iTunes catalog.
4. **Drawing.** A transparent, click-through window per surface hosts SwiftUI views. Each style
   is a pure function from the song's timing and the playback position to every word's place,
   size, tilt and color — so any frame can be computed (and tested) on its own. Frames come at
   60 fps around word changes and 20 otherwise (half that with Save Energy); nothing draws while hidden or paused.
5. **The lock screen.** macOS's window server stacks *spaces* by level, and the lock screen sits
   at level 300. OpenLyrics creates a space at level 400 — where notifications show over the lock
   screen — and moves its lock-screen window there.
6. **Effects.** When lyrics arrive, the song's title, artist and words are turned into a timeline
   of scenes — weather, vehicles, flags, constellations — each drawn as a pure function of time
   into a single canvas behind or in front of the words.
7. **The beat.** Each sung word is a hit; with React to the Music, a Core Audio tap feeds an onset
   detector (from Open Glow) that finds kicks and snares in the Mac's sound.

```
Sources/OpenLyrics/
  App/          menu, settings, coordinator, diagnostics
  NowPlaying/   player monitoring, AppleScript, playback clock
  Lyrics/       LRC/YRC parsing, providers, matching, cache
  Overlay/      windows, lock-screen space, styles, icons, colors
  Audio/        process tap, beat detection
  Glow/         Open Glow's light round the screen's edge
  Support/      color extraction, session monitoring, display sleep
```

## Privacy

OpenLyrics sends a track's title, artist, album and length to the lyrics sources you have turned
on, and — only when the player gives no cover art, or only a small copy while Cascade is in use or a cover stands in for lyrics — its title, artist and album to the iTunes
Search API (`itunes.apple.com`) to find the cover. With **Moving album covers** on and Cascade in use, or a cover standing in for lyrics, it also opens the album's public page on `music.apple.com` and downloads its moving cover from Apple, if it has one. The Map style and Maps cards load maps from Apple Maps, sending only the place names (San Francisco landmarks, places a song mentions). Nothing else leaves your Mac. No accounts, analytics or tracking. With React to the Music
on, the Mac's sound is analyzed on the Mac and never recorded or sent; the microphone is never
used. Lyrics and moving covers are cached in `~/Library/Caches/com.openlyrics.app` (**Clear Lyrics Cache**
empties it).

## Building from source

```bash
git clone https://github.com/Ayanprakash35/OpenLyrics.git
cd OpenLyrics
./Scripts/setup_signing.sh      # once: a local signing identity, so macOS remembers permissions
./Scripts/build_app.sh          # builds and signs build/OpenLyrics.app
open build/OpenLyrics.app
./Scripts/test.sh               # the test suite
```

Works with the Command Line Tools alone. See [CONTRIBUTING.md](CONTRIBUTING.md) for the
diagnostics flags (`--snapshot`, `--lookup`, `--demo`) and the ground rules.

## Credits

- Inspired by [Verci](https://verci.xyz).
- Now-playing detection, album colors and beat detection come from
  [Open Glow](https://github.com/Ayanprakash35/Open-glow).
- Lyrics from [LRCLIB](https://lrclib.net), NetEase Cloud Music and Kugou Music.
- Icons are Apple's SF Symbols and emoji.

## License

MIT — see [LICENSE](LICENSE). Lyrics belong to their rights holders; OpenLyrics fetches them at
playback time for personal display and doesn't redistribute them.
