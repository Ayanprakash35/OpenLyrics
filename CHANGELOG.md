# Changelog

## 0.18.1 — 2026-12-15

- **OpenLyrics no longer keeps your Mac or its display awake.** Keep the screen awake, under Screen,
  was on unless you turned it off, so lyrics on the lock screen held the display on, and the Mac with
  it. It's off now unless you turn it on.

## 0.18.0 — 2026-12-15

- **Much easier on the battery.** With React to the music on, OpenLyrics listened to your Mac's sound
  for as long as a song was loaded, even paused with nothing on screen — and macOS doesn't let a Mac
  or its display sleep while an app does that. Now it listens only while lyrics are showing, and never
  holds off sleep. To keep the lock screen lit while music plays, use **Keep the screen awake** under
  Screen.
- With nothing on screen it also asks the player where the song is every 30 seconds, not every 1.25.
- **Cascade takes about half the processor power**, and less of the graphics chip. Each word is drawn
  once and then moved, rather than set again 60 times a second. It looks the same.
- The window's live preview stops while other windows cover it.
- **Songs without lyrics show their album cover too**, as instrumentals do: when none are found, when
  they have no timing, or when the lyrics services can't be reached. **Album cover when there are no
  lyrics** under Look turns it off.

## 0.17.0 — 2026-12-13

- **Instrumentals show their album cover.** A track without vocals used to show nothing. Now its cover
  fills the lock screen or a second display, whole and with no words over it, and the light runs round
  the edge. Any style does this, and it fades in and out between songs. Over your windows, it takes
  the place of a poster's card. **Album cover for instrumentals** under Look turns it off.
- Songs titled "(Instrumental)" no longer show the sung version's lyrics.
- On a pale cover, the clock and your name turn dark, so they read without a smudge behind them.
- A poster's card on the main display stays up between songs, as a full-screen one does, and plays
  moving covers too.

## 0.16.0 — 2026-12-13

- **Moving album covers in Cascade.** Albums whose cover moves in Apple Music move here too, like the
  spinning globe on *Parachutes*. The still cover shows first and the moving one comes up over it.
  Each is downloaded once (about 7 MB). It's still with Save Energy, Low Power Mode or Reduce Motion
  on, and **Moving album covers** under Look turns it off.
- **Songs melt into each other.** A poster used to disappear and come back when the song changed. Now
  its page stays up: the old words fade, the old cover melts into the new one, and songs off the same
  album keep their cover without a blink.
- **The light round the screen always moves.** It stood still unless React to the Music was on, and
  kept the last song's colors.
- A soft shade behind the clock in Cascade, so a title at the top of a cover doesn't fight with it.

## 0.15.1 — 2026-12-13

- **Posters fill a second display.** With an extra display picked, such as an iPad over Sidecar,
  posters now cover its whole screen while your Mac is unlocked too, with the date and clock on top
  (they stay a card on the main display). **Posters fill a second display** under Screen turns it
  off.
- The picked display is remembered when it's disconnected and connected again.
- The clock over posters is sized for the display it's on.

## 0.15.0 — 2026-12-13

- **The whole cover in Cascade.** The album cover now stands as tall as the screen with nothing cut
  off, sharp, its sides melting into a blurred reflection that carries its colors to the edges.
  When the player only has a small copy, a larger one of the same picture is looked up.
- **Open Glow's light round the screen** in place of the white band: the cover's own colors flowing
  round the edge and the notch, and swelling with the music when **React to the Music** is on. If
  you use Open Glow, it takes your brightness, thickness, softness and speed from there.
- **The real lock-screen clock over posters.** The time is drawn with macOS's own glass digits in
  the typeface and weight you picked for your lock screen, and the date, your picture, your name
  and the line under it sit at the sizes and places macOS gives them.
- The small floating cover is gone, and Cascade's strands of light are softer.

## 0.14.0 — 2026-12-13

- **Cascade stands on the album cover.** The playing song's cover fills the whole screen, its
  colors soft, with parts of it drifting in and out of focus. Words come out of the distance one
  behind another, and each flies past you in a streak of blur as the next takes its place. Sparks
  rush outward as they go, faint strands of light drift by, and a band of light travels round the
  edge of the screen. Pale covers are dimmed so the words read; a song with no cover gets its
  colors instead.
- Telling words in Cascade get a small white picture beside them, when **Icons** is on.
- Cascade's size now changes only its words: the cover always fills the screen.
- Covers looked up for streamed songs are fetched at a size fit for a whole screen.

## 0.13.0 — 2026-12-12

- **Lyrics land with what you hear.** OpenLyrics now waits out your output's delay, read from
  macOS: about a fifth of a second on Bluetooth headphones, more on AirPlay. Before, lyrics ran
  that much early on every song. **Match headphone delay** under Lyrics turns it off.
- **Word timing for far more songs.** A new source, Kugou Music, has word-by-word timing for
  many songs NetEase only times by the line, so words no longer run on a guess. A line-timed
  answer now waits a little longer in case a word-timed one is on its way. Saved lyrics are looked
  up again once to pick this up.
- **A nudge for one song.** **This song** under Lyrics › Timing sets one song sooner or later and
  remembers it for that song alone; **Every song** still shifts them all. Steps are 0.1 s now.

## 0.12.1 — 2026-12-11

- **The lock screen's clock over posters.** A poster that fills the lock screen now draws the date
  and time back on top, with the track name under them if that's on, and your picture and name at
  the bottom, light on the dark posters and dark on the pale ones. **Clock and name over posters**
  under Screen turns it off.

## 0.12.0 — 2026-12-11

- **Posters fill the screen.** On the lock screen (and in the window's preview) each poster now
  covers the whole screen, edge to edge. A poster's own size zooms in from there; sizes picked for
  the old, smaller card are reset once.
- **Smoother Marker.** The move to the next phrase is one continuous sweep, the old page sliding off
  as the new one slides in beside it, with a light motion blur instead of a heavy smear.
- **Less lag.** The Ticker draws each racing page once and reuses it (about a third of the work it
  took), Marker lays out its prose once per page, and the window no longer re-measures its whole
  layout on every preview frame.

## 0.11.0 — 2026-12-11

- **Several mixes.** Keep as many as you like, each with its own styles, pace and order: **+** beside
  Mixes in the window's list makes one, click its name to rename it, and its switch plays it. With
  more than one, the menu bar lists them by name.
- **A size for each style.** Pick a style and set its own size under Look; it keeps it everywhere,
  in a mix too. Scale still sizes them all at once.
- **Ticker fills the page.** The row runs on to both edges and the whole card is full of the song
  racing past, sharp next to the row and blurrier further out. It also draws more lightly between
  words.
- **Marker moves around.** Each jump to the next phrase goes a different way from the last, now and
  then it zooms instead, and the phrase lands somewhere new on the page.

## 0.10.0 — 2026-12-11

- **Posters: five new full-page styles**, in a new group of their own, each on a big card with its
  own background, type and colors:
  - **Cascade** — lime on royal blue. The next few words wait in a little stair above the sung
    one; each finished word drops away in a streak of motion blur and the next grows down into
    its place, turning from cyan to lime.
  - **Cascade Night** — the same in lavender white and mint on black.
  - **Marker** — the line set in bold into a zoomed-in page of invented prose, swept by a
    highlighter letter by letter while the page pans along, then a whip to the next phrase.
  - **Ticker** — the sung pair in a yellow box with its neighbors either side, the rest of the
    song racing past above and below in a blur.
  - **Billboard** — huge slanted words on black, a phrase at a time: the newest pink, the rest of
    its phrase white, earlier phrases blue.

## 0.9.2 — 2026-12-04

- **A much shorter menu.** Now that the window has every setting, the menu bar keeps only the quick
  things: the now-playing card, Open OpenLyrics…, your pinned styles, Mix on or off, Lyrics on Lock
  Screen, Show While Unlocked, Reload Lyrics and Quit.

## 0.9.1 — 2026-12-04

- **A new app icon.** A stack of word slabs with the newest still dropping onto the pile, made in
  Icon Composer with Liquid Glass, and its own deeper lilac in dark mode. It's in the Dock while
  the window is open, in Finder and in the DMG.

## 0.9.0 — 2026-12-04

- **Mix.** Pick several styles and OpenLyrics switches between them as the song plays: every line,
  every 2 or 4 lines, every verse, or every song, cross-fading at each change, in order or
  shuffled per song. In the window (Mix at the top of the list, the circles beside each style) and
  in the menu bar.
- **A new window.** The styles down the left in three groups — Kinetic, Scenes and Screens — the
  selected style or the mix playing over a lock screen in the middle with the now-playing strip
  and player status above, and the settings on the right in three tabs: Look, Screen and Lyrics.
- **Own names**: Stack, Fisheye, Icon Stack, Fisheye Icons, Globe, Wave, Spotlight and Lines;
  Code, Code Icons, Branches, Web and Constellation; Messages, Wallet, Map Walk and Notifications.

## 0.8.0 — 2026-12-04

- **A window.** Open OpenLyrics… in the menu bar opens it: every style plays on a built-in track,
  arrows and tiles to browse, Select and Pin, four panels along the top (Size, Font, Lock Screen,
  Aesthetics), and a status dot for Music and Spotify with a checklist, timing nudges and Reload.
  OpenLyrics shows in the Dock while it's open.
- **A shorter menu**: the now-playing card, Open OpenLyrics…, your pinned styles, Keep Screen
  Awake, Lyrics on Lock Screen, Show While Unlocked, Text Size and Display, then the lyrics items.
- **Sixteen styles in four groups.** New: **Visual** (a centred stack with icons), **Fisheye
  Visual**, **Codestyle** and **Codestyle Visual** (each line typed as code under a red cursor),
  **Branches** (a line draws itself, a node per word), **Web** (a strand per word),
  **Native Design Money** (payments under a Cash card, Apple Pay ticks), **Native Design Map**
  (a walk across San Francisco on a real map) and **Native Design Notifications** (lock-screen
  notifications, stacks and a widget). Stack is now **Ship**, Lens is now **Fisheye** — a tight
  stack of three words, more strongly bent — and **Constellation** draws each line.
- **Native Design** (iMessage) reworked: iMessage's own blue and gray; the two sides take turns;
  bubbles from one person group with a single tail; each bubble has its full size from the start
  and the sung word swells as it types in; a "Today" stamp and a blurred hand-over every few
  messages; Maps cards show the real place with a route and a pin; your lines type into the
  field letter by letter with a blinking caret.
- **Bridges** turn whole lines into a constellation — from the start of the bridge's line to where
  the next line after begins — and hand back with a slow zoom instead of cutting off.
- **Seven typefaces** for the word styles, and a Size slider.

## 0.7.1 — 2026-12-04

- Easter eggs now match titles that repeat themselves, such as "Let It Snow! Let It Snow! Let It
  Snow!", so snow falls through it.
- `--features` reads "Title<TAB>Artist" lines and prints which effects, vehicles, easter eggs,
  iMessage places, tapbacks and bubble effects each song sets off (never the lyrics).

## 0.7.0 — 2026-12-04

- **iMessage style.** The song as a text conversation:
  - Their lines arrive as gray bubbles that type in word by word after a "•••".
  - Lines the song repeats (its chorus) are yours: typed into the message field at the bottom,
    then sent up in the album's color, marked Delivered and then Read.
  - A place in the lyrics becomes a Maps card with the place under the line; a song that names
    nowhere still shares one location.
  - A repeated line far enough from its first appearance quotes it, as an inline reply.
  - Tapbacks from the words: ❤️ for love, HA HA, ‼ and ? for lines ending in them, 👍 for yeah.
  - Bubble effects: Slam when your chorus answers theirs, Loud for shouted lines, Gentle for
    whispers, Invisible Ink for secrets (the words show through the specks as they're sung).
- **Balloons** float up when a song says "birthday", in every style.

## 0.6.0 — 2026-12-03

- **Lens is a real fisheye.** It used to scale and tilt whole words. Now the letters themselves
  bend: the middle of the sung word swells, its ends and its box curl away, and the neighboring
  words are squeezed against the rim. It's bigger on screen too, and uses no more CPU.
- **Four new styles**, in the menu under Style:
  - **Constellation** — the bridge effect as a style of its own, for the whole song: every word a
    star joined to the ones before, a new constellation every few lines.
  - **Globe** — the lyrics printed on a ball that turns to the sung word.
  - **Wave** — the line on a rippling ribbon.
  - **Spotlight** — one huge word at a time. The lightest on the CPU.
- Bridges still turn into a constellation in the other moving styles.

## 0.5.2 — 2026-11-30

- **Less CPU.** Each word's icon was looked up again on every frame, rebuilding character
  tables each time; answers are now kept. Words in a single color are drawn as plain text
  rather than a gradient masked by the letters, and between word changes the overlay draws 20
  frames a second instead of 30. About a tenth less CPU while lyrics play.
- **Save Energy** in the menu halves the frame rate (30 frames a second around word changes,
  15 otherwise): a little less smooth, about a third less CPU.

## 0.5.1 — 2026-11-20

- **Album colors for black-and-white covers.** Only vivid colors were taken from a cover, so a
  black-and-white one — *Sweater Weather*, say — fell back to the standard pink and colors
  seemed not to sync. Those covers now give white, silver and gray lyrics, with the sung word
  dark on a pale box. Songs with no cover at all keep the standard colors.
- **Auto Sync with Album no longer switches itself off.** Opening one of the colors in Colors
  could report the color it opened with as a change, which turned Auto Sync off; now only
  picking a different color does.
- `--colors "Title" "Artist"` prints the colors a song's cover gives the lyrics.

## 0.5.0 — 2026-10-28

- **Effects.** Words set things off around the lyrics: rain streaking past on *rain* or *storm*,
  snow, rising embers on *fire*, twinkling stars, hearts, falling bills, a confetti burst on
  *party*, a lightning flash on *thunder* — with Hindi, Spanish, French and other words too.
  Each effect waits a while before it can come back.
- **Vehicles drive by** when one is sung about — cars, trucks, taxis, trains, bikes, planes,
  helicopters, boats, rockets — including makes and models: a Cadillac or a Mercedes is a car,
  a Rover, a Range Rover or a Jeep an SUV, a Lambo or a Porsche a race car.
- **Bridges branch out.** When a song mentions a bridge, the lyrics turn into a constellation for
  the next few lines: each word becomes a star, joined to the one before it or branching off an
  earlier one, the sung word large with a glowing ring.
- **Easter eggs** for particular songs, in any version (live, acoustic, remastered, covers): rain
  all through *Iris* by the Goo Goo Dolls, a French flag in *Viva la Vida*, and more to find.
- **Effects & Easter Eggs** in the menu turns all of it off.
- **Album colors for streamed Apple Music songs.** Music gives no artwork for songs streamed from
  Apple Music, so their lyrics fell back to the standard colors. The cover now comes from the
  iTunes catalog when the player has none.
- **More songs in other languages.** NetEase often lists a song several times with lyrics on only
  one of the uploads; OpenLyrics now tries the best four matches, so far more Hindi songs are
  found. Nearly 400 icon words added in romanized Hindi, Devanagari, Spanish, Portuguese, French,
  Korean, Japanese and Chinese, and single-character words in Chinese and Japanese get icons too.

## 0.4.1 — 2026-10-27

- **Lyrics stopped showing when macOS's privacy check hung.** Before each query to Music or
  Spotify, OpenLyrics asked macOS whether it had permission — about once a second. That check can
  hang indefinitely, and since queries run one at a time, every later one (the play state, the
  playback position) waited behind it: OpenLyrics never saw the song start, and the lyrics never
  moved. Now a player that has answered once isn't checked again, the check gets 1.5 seconds,
  and when it doesn't answer the query goes ahead (a refusal still comes back as one).
- Quitting — including a logout or `kill` — now removes the audio tap before the app exits.

## 0.4.0 — 2026-10-27

- **Apple Music no longer stalls when you lock or unlock.** React to the Music used to listen
  through ScreenCaptureKit, which macOS counts as recording the screen, and Apple Music re-checks
  its copy protection — pausing for a moment — every time a screen recording stops (at lock) and
  starts (at unlock). It now listens through a Core Audio process tap, which isn't a screen
  recording, on macOS 14.2 and later. macOS asks once for System Audio Recording access.
- **Lyrics were not showing.** In 0.2.0 and later, a hidden overlay drew nothing, and SwiftUI then
  shrank its window to nothing; showing it again restored the window but not the view inside, so
  lyrics could stay invisible. The overlay windows now always keep their screen's size.
- **Each Word Its Own Color** (new default): every word's box, text and icon takes the next of the
  cover's colors. **Blend Colors Within Words** keeps the gradients. Both in Colors.
- **Redesigned menu**: a now-playing card with the album cover, title, artist and a status dot;
  settings grouped under Look, Where and Lyrics, each with an icon; color swatches showing the
  album colors.
- README, contributing guide, issue and pull-request templates, and room for demo videos and
  screenshots (`docs/media`).

## 0.3.0 — 2026-10-27

- **Gradients from the album cover.** Up to four distinct colors are read from the artwork (they
  used to be two, and only one was used). Lyric text runs from a tint of the leading color to one
  of the second, the highlight box from the second to the leading one, and secondary text is a
  deep shade of the third — a green and blue cover gives green-to-blue words in a blue-to-green
  box. Icons take the highlight gradient. One-color covers get neighboring shades; custom colors
  get gentle gradients of their own.
- **Bounce to the Beat** (on by default): each sung word gives the words a small swell and a hop,
  icons a touch more, the box a hint of brightness; a line's first word and held notes hit a
  little harder. No permission needed — it follows the lyrics' timing. With React to the Music on,
  the audio beat adds in.
- **Track name** on the lock screen is now small, faint and in spaced capitals — and off unless
  you turn on Show Track Name on Lock Screen.

## 0.2.1 — 2026-10-27

- **Four times the word icons**: over 1,000 words (from 266), now including the words songs use
  most — you, me, we, tell, call, wait, need, see, start, life, good, beautiful, numbers — plus
  animals, food, places and more. A typical song now has an icon on 25–40% of its words.
- **Emoji** for things SF Symbols doesn't draw (angels, ghosts, roses, pizza, rockets, diamonds…),
  shown in their own colors.
- Two-letter words (me, we, us, up, go, no) can have icons; endings are never stripped down to two
  letters, so "uses" doesn't match "us".

## 0.2.0 — 2026-10-27

- **Kinetic styles, after Verci.** *Stack*: a word wall that drifts in 3D — the word being sung in
  a highlight box at the bottom, filling as it's sung, springing up into a big middle slot when the
  next word starts while older words dim and drift away. *Lens*: the song's words on a curved
  column, the sung word rolling to the middle, closest to the glass. The previous look stays as
  *Lines*.
- **Word icons**: over 260 lyric words (and their plural, -ing and -ed forms) get an animated SF
  Symbol beside them.
- **Three colors from the album** (lyric text, highlight, secondary text), or custom ones.
- **React to the Music** (opt-in): words and icons swell on the beat, using Open Glow's audio
  analysis.
- **Display** picker for which screen the lyrics show on.
- Hidden overlays no longer draw: an overlay that was turned off or waiting for the lock screen
  kept rendering 60 frames a second in the background (about 40% CPU).
- Visible overlays draw at 60 fps only around word changes and 30 fps otherwise, and lay words out
  once instead of every frame: about 12% CPU for the Stack style instead of 35–45%.

## 0.1.1 — 2026-10-26

- Lyrics show about as soon as the fastest source answers (around 1.5 s instead of up to 9 s): a
  word-timed exact match is taken at once, any other synced match after a 1.5 s grace period, and a
  source that couldn't be reached (such as a blocked lrclib.net) sits out for 5 minutes.
- No background behind the lyrics on the desktop.
- The overlay windows put their frame back if macOS resized them (the lock-screen window could
  come out taller than the screen, pushing the lyrics off center).

## 0.1.0 — 2026-10-26

First release.

- Word-by-word synced lyrics for Apple Music and Spotify, as a click-through overlay on the
  desktop (top, center or bottom) and on the lock screen.
- Lyrics from LRCLIB and NetEase Cloud Music, asked in parallel; the best match by title, artist
  and length wins, with word-timed lyrics preferred. Results are cached on disk.
- Karaoke fill with a soft edge, a lift and a glow; next-line preview; dots through instrumental
  breaks; highlight color from the album artwork, or white.
- Keeps the display awake while lyrics show on the lock screen.
- Timing nudges in quarter seconds, four text sizes, per-source and per-player switches, open at
  login, lock-screen layout preview.
- `--lookup`, `--demo` and `--snapshot` diagnostics.
