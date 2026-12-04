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
over your wallpaper, with the display kept awake until the song's done.

- **Sixteen styles** — kinetic type, motion scenes, phone screens and more, each previewed live in OpenLyrics' window.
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

Sixteen styles in four groups. Open the window from the menu bar to watch each one play on a
built-in track before you pick it.

<img src="docs/images/window.png" alt="The OpenLyrics window" width="720">

### Kinetic type — the words themselves move

| Ship | Fisheye | Visual | Fisheye Visual |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/stack-per-word-2.png" width="200"> | <img src="docs/images/lens.png" width="200"> | <img src="docs/images/visual.png" width="200"> | <img src="docs/images/fisheye-visual.png" width="200"> |
| Words land one by one on a wall that drifts in 3D. | A tight stack of three words bulging through a lens — the letters themselves bend. | A centred stack, with an icon for every word that has one. | Fisheye, with icons beside the words that have one. |

### Motion scenes — the words draw a picture as they go

| Codestyle | Codestyle Visual | Branches | Web | Constellation |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/images/codestyle.png" width="160"> | <img src="docs/images/codestyle-visual.png" width="160"> | <img src="docs/images/branches.png" width="160"> | <img src="docs/images/web.png" width="160"> | <img src="docs/images/constellation.png" width="160"> |
| The lyric typed out as code, under a blinking red cursor. | Codestyle, with icons beside the words. | A line draws itself, and each word lights a node on it. | Each line spun into a spider's web, a strand for every word. | Each line traced as a constellation, star by star. |

### Native Design — the song as screens on a phone

| Native Design | Money | Map | Notifications |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/imessage.png" width="200"> | <img src="docs/images/money.png" width="200"> | <img src="docs/images/map.png" width="200"> | <img src="docs/images/notifications.png" width="200"> |
| A Messages thread: their lines type into gray bubbles after a "•••", yours into the field and up in blue. Runs group with one tail, the sung word swells, the screen clears every few messages, and places become real Maps cards. Tapbacks, replies, Slam, Loud, Gentle and Invisible Ink. | A run of payments under a Cash card, one for every line, with Apple Pay ticking some through. | A walk across San Francisco on a real map, a pin and a callout for every line. | Lines arrive as lock-screen notifications from different apps, collapsing into stacks, with a Now Playing widget now and then. |

These keep Apple's own colors and typeface, whatever you set in Aesthetics.

### More styles

| Globe | Wave | Spotlight | Lines |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/globe.png" width="200"> | <img src="docs/images/wave.png" width="200"> | <img src="docs/images/spotlight.png" width="200"> | *one line at a time* |
| The whole song printed on a ball that turns to the sung word. | The line on a rippling ribbon. | One huge word at a time. | The classic look: a line fills word by word, with the next underneath. |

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
all off with **Effects & Easter Eggs** in the menu.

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

Choose **Open OpenLyrics…** in the menu bar menu (`⌘,`). While the window is open, OpenLyrics
shows in the Dock.

- **Live preview** — the style plays on a built-in track; the arrows step through every style,
  and the tiles below jump to one.
- **Select** puts the style on screen; **Pin** adds it to the menu bar menu.
- **Size** — a slider on top of Text Size, and Reset.
- **Font** — SF Pro, SF Rounded, New York, Helvetica Neue, Avenir Next, Futura or Didot.
- **Lock Screen** — lyrics on the lock screen, show them while unlocked, keep the screen awake,
  the track name, where on the desktop, and which display.
- **Aesthetics** — match the album cover or pick the lyric, highlight and secondary colors;
  each word its own color or blended; icons, effects and easter eggs, bounce to the beat, react
  to the music, save energy.
- **Player status** — a dot each for Music and Spotify. Click one for a checklist (open, allowed,
  what's playing, lyrics found), timing nudges and Reload.

### The menu bar

The menu keeps what you reach for mid-song: the now-playing card, **Open OpenLyrics…**, your
pinned styles, **Keep Screen Awake**, **Lyrics on Lock Screen**, **Show While Unlocked**,
**Text Size** and **Display**, then timing (`⌘[` / `⌘]`), **Reload Lyrics** (`⌘R`), Preview
Lock Screen, sources, players, Open at Login and Quit.

## Troubleshooting

**No lyrics appear.** The card's status line says why:

- *No access to Music/Spotify* — choose **Allow Access in System Settings…**, turn on your player
  under OpenLyrics in **Automation**, then **Try Again**.
- *No lyrics found* — neither source has synced lyrics for this recording; live and alternate
  versions often don't.
- *Lyrics services unreachable* — OpenLyrics retries every 30 seconds. Some networks block
  `lrclib.net`; NetEase usually still works, and OpenLyrics stops waiting for a blocked source.

**Lyrics run early or late.** Use **Timing › Show Lyrics Sooner / Later**. The offset stays until
you reset it.

**Apple Music pauses for a moment when I lock or unlock.** Apple Music does that whenever an app
is *recording the screen*: it re-checks its copy protection as the recording stops at lock and
starts at unlock. OpenLyrics never records the screen — React to the Music uses a Core Audio
process tap, which isn't a screen recording (on macOS 14.2 and later). If it still happens, look
for another app recording the screen: the purple indicator in the menu bar, or **System Settings ›
Privacy & Security › Screen & System Audio Recording**.

**Nothing on the lock screen.** The lock-screen overlay uses a private macOS window-server
feature. If a macOS update removes it, the menu says *Lock Screen (unavailable)* and the desktop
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
   the player over AppleScript for the track, its artwork, and — every 1¼ seconds while playing —
   the position and length. A clock carries the position forward smoothly between samples.
2. **Finding lyrics.** LRCLIB and NetEase are asked at once, and the lookup ends as soon as a
   word-timed exact match arrives (or 1.5 s after any synced one). Results are matched by title —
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
  Support/      color extraction, session monitoring, display sleep
```

## Privacy

OpenLyrics sends a track's title, artist, album and length to the lyrics sources you have turned
on, and — only when the player gives no cover art — its title, artist and album to the iTunes
Search API (`itunes.apple.com`) to find the cover for the colors. The Map style and Maps cards load maps from Apple Maps, sending only the place names (San Francisco landmarks, places a song mentions). Nothing else leaves your Mac. No accounts, analytics or tracking. With React to the Music
on, the Mac's sound is analyzed on the Mac and never recorded or sent; the microphone is never
used. Lyrics are cached in `~/Library/Caches/com.openlyrics.app` (**Clear Lyrics Cache** empties
it).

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
- Lyrics from [LRCLIB](https://lrclib.net) and NetEase Cloud Music.
- Icons are Apple's SF Symbols and emoji.

## License

MIT — see [LICENSE](LICENSE). Lyrics belong to their rights holders; OpenLyrics fetches them at
playback time for personal display and doesn't redistribute them.
