<p align="center"><img src="assets/logo.svg" width="140" alt="SDR Pro logo"></p>

# SDR Pro for Apple silicon

Explore the radio spectrum on a Mac with a USB RTL-SDR stick. It shows what is on the air, finds signals by itself,
says what they probably are, and lets you listen. This is the native Mac version of
[danko2609/sdr_pro](https://github.com/danko2609/sdr_pro), which was made for the M5Stack Cardputer Zero: the same
radio code, compiled for the M chips, under an interface made for a large screen.

![Listening](docs/mac/listen.png)

| | |
|---|---|
| ![The map](docs/mac/map.png) | ![A place, by street](docs/mac/streets.png) |
| ![The scanner](docs/mac/scanner.png) | ![A deep scan](docs/mac/deep.png) |
| ![Discover](docs/mac/discover.png) | ![Dual watch](docs/mac/dual.png) |

Pictures are of the simulated receiver; the callsigns and stations in them are made up.

## Download

**[Download SDR Pro for Mac](https://github.com/oalispahic/sdr_pro_arm64/releases/latest)**: take the `.dmg` file. It needs a Mac with Apple silicon
(M1 or newer) and macOS 14 or newer. Nothing else has to be installed: the driver for the dongle is inside.

1. Open the `.dmg` and drag SDR Pro onto Applications.
2. Open SDR Pro. The first time, macOS says it can't check the app, because it isn't registered with Apple. Click **Done**, not *Move to Trash*.
3. Open **System Settings**, then **Privacy & Security**, scroll down to **Security**, and click **Open Anyway** next to SDR Pro. Confirm with your password.
4. Plug in the dongle. The app starts receiving by itself.

Steps 2 and 3 are needed once for each version you download. Only do this for a copy from this page.

For callsigns on amateur DMR, open Options and click **Get the list** under *DMR callsigns*. It comes straight from RadioID.net.

> [!NOTE]
> The Mac version has not been tried with a real dongle yet, only with a simulated receiver. If something doesn't work with yours, please
> [open an issue](https://github.com/oalispahic/sdr_pro_arm64/issues) and say which dongle it is.

## Building it yourself

```bash
brew install librtlsdr
./sdr run
```

`./sdr run --sim` opens it with a simulated receiver, without a dongle. `./sdr install` puts it in Applications.
It needs Xcode's command line tools. An app built this way is made for the macOS version it is built on.

## What it does

- **Explore**: live spectrum and waterfall, with markers over the signals in view.
- **Discover**: sweeps one band, or everything the dongle reaches in a minute or two, and lists what it finds. New signals are marked,
  and each shows how often it was on the air.
- **Identify**: measures width, modulation, symbol rate and tones, then names the likely signal and says why,
  and marks it as open, coded or encrypted.
- **Reads what is open**: weather, soil, air and tyre sensors and remotes on 433 and 868 MHz, amateur positions and
  weather (APRS), ships (AIS), pager text (POCSAG), weather balloons (RS41, DFM, M10 and M20), aircraft text (ACARS), utility meters on 868.95
  (wireless M-Bus: who the meter is, and the reading when it isn't encrypted), DMR channel details and Morse
  identifiers. They collect in the log by frequency, on the J key; Enter there shows a message whole.
- **Pictures**: SSTV from radio amateurs and from the space station on 145.800 (Robot, Martin, Scottie and PD
  modes), drawn as they come in and saved in the app's pictures folder.
- **Airband**: aircraft and towers in AM, with the sound trimmed to the voice band so there is less hiss. Type
  a channel as charts print it (118.010) and the app tunes the frequency it means (118.0083).
- **DMR speech**: unencrypted DMR calls are played as speech from the first burst received, also when the signal is
  weak or a little off frequency. Each channel's colour code, tuning and openness are remembered. *Identify*, then I,
  explains what the channel says about itself. Calls are played with the caller's callsign, name and town from the
  public RadioID.net list. Encrypted calls stay silent. The panel beside the spectrum shows who is
  talking in each time slot. Tab, then Z, plays the raw buzz instead.
- **TETRA**: base stations between 380 and 470 MHz are recognised by themselves. The screen shows the network, its four
  time slots, who talks to which group, and where on its other frequencies calls are going on. Unencrypted calls are
  played as speech. Texts, status numbers, positions and sign-ins sent openly go to the messages and the map.
  Encrypted calls stay silent and are marked.
- **NXDN and dPMR**: two narrow digital radio systems, recognised by themselves. The screen shows who calls whom, and
  unencrypted calls are played as speech. Encrypted ones stay silent and are marked.
- **Ships**: both AIS channels at once, on a round chart with names, courses and speeds, and on the live map.
- **Balloons**: a weather balloon's path on the map, with a guess at where it will land.
- **Voice cleaner**: takes hiss, clicks and steady whistles out of narrow FM, AM and SSB voices. C changes how much.
- **A panel for each kind of signal**: radio stations, two-way voice, airband, DMR, TETRA, NXDN and dPMR, ships, pagers,
  sensors, balloons and position reports each show what matters there, beside the spectrum. Y hides it.
- **Live map**: everybody who sends a position, with their track, and DMR callers at the town they are registered in.
  Whoever is on the air pulses. Drag to move it, scroll or pinch to zoom, click somebody to pick them. The map comes with the app, down to
  streets and houses in Bosnia and Herzegovina. Your own place can be typed in as a street, and it stays on the Mac.
- **Places**: each town or spot you listen from has its own bookmarks, scan list, history, busy hours, Discover list and
  log, because the same frequency is something else elsewhere. Tab, then P, adds one by street or town, or goes to
  another; what belongs to it comes back as you left it, also what you were tuned to. Options, Learn and Morse are shared.
- **Screen and sound**: in Options, choose whether the display stays on while the radio runs, and whether it plays on when the display is off.
- **Last hours**: Tab, then T, shows the waterfall of the last four hours, so you can see what was on the air while you
  weren't looking, and tune to it. It is kept in memory and gone when the app closes.
- **Statistics**: Tab, then B (busy), shows the busiest channels, the busiest hours and who talks most.
- **Learn**: 79 short animated lessons with questions, and a Morse school for listening and sending. The tile Learn SDR Pro
  explains the app itself, and has the tour and all the keys.
- **Welcome guide**: a short tour the first time the app opens: the main keys, the screens, Learn, and your street or town.
  Esc skips it. Learn SDR Pro and the last row of Options open it again.
- **Two frequencies**: notices when only half of a conversation is heard, finds the frequency that answers and
  remembers it. On repeaters it says that both sides are heard already.
- **Transmission log**: keeps what is said while you are away, sorted by frequency. It is off until you turn it on with
  Tab, then X, and a red LOG mark shows whenever it is on.
- **Tells speech from music**: a VOICE or MUSIC tag on what you are listening to, and on signals in the list.
- **Remembers** what a sweep found between sessions. It sweeps only while Discover is open, never while you listen.
- **Bands**: what lives where in Europe, in plain words.
- **Listen**: FM stereo with station names (RDS), narrow FM with CTCSS tones, AM, USB, LSB and CW. Record to WAV.
- **Bookmarks with labels**: T gives a bookmark labels of your own, such as Air or Work, and each label is a list of its own at
  the top of Bookmarks. Next to them is the history of everything the app found.
- **Deep scan**: Tab, then D. Say how long it may run (5 minutes to 12 hours) and where: tick the bands you want, or let it go round
  your bookmarks, one label or a scan list. What you have saved is left out unless you say otherwise, and S in the results
  leaves a signal out for good. It sweeps, goes to each signal, works
  out what it is, and comes back to what it could not tell. K saves a find as a bookmark, A saves all it recognised, with a
  label for each kind. It can also keep what it hears: decoded messages, or messages and voices, go into the log and are listed
  with each signal in the results. That is off until you choose it. Esc leaves it running behind the other screens. There is
  one receiver, so it waits while you listen, play a recording or use Discover, and closing the app ends it.
- **Alerts**: put a talkgroup, a radio number or a callsign on a list (Tab, then A), and the app plays two notes and shows
  who it is when it comes on the air on a channel being received. Callsigns work for APRS, ships, aircraft and DMR.
  A on a bookmark does the same for a frequency.
- **Scanner**: Tab, then S goes round your bookmarks and stops wherever someone talks. W chooses what it goes round:
  all bookmarks, one label, or a scan list put together from labels and single bookmarks. It passes over DMR and
  TETRA stations that send only filler, data or encrypted calls, can stop for the groups and radios on your list alone,
  and follows a TETRA call from the main channel to its own frequency. In Bookmarks, P makes
  one the priority channel, checked every second or so between the others; S leaves one out.
- **Follows TETRA calls**: on a main channel the app goes along when an open call is announced on another channel, says so, and
  comes back when it is over. Esc goes back sooner, and Tab, then E, switches it off.
- **Weather pictures** from the Meteor-M satellites on 137 MHz: W in Bands opens a screen that waits for a pass and
  builds the picture line by line, then saves it as a PNG in `pictures`. It needs a 137 MHz antenna outdoors.
- **Busy hours**: B on a bookmark, a found signal or a history entry shows a 24-hour picture of when that channel is
  on the air, filled in by sweeps, watching, the scan and listening.
- **Stays on frequency by itself**: it measures the receiver's crystal error on a GSM phone mast when it opens and
  now and then after, never while something plays, so narrow channels stay centred as the stick warms up.
- **Find a transmitter**: I opens a finder with one big reading, the best so far, the last 12 seconds, and beeps
  that climb in pitch as you get closer. S on the map takes directions instead: turn round once in two or three places,
  with the antenna against your chest, and the app marks where the directions cross. M there
  measures only the strength where you stand; a few of those narrow it down to a street or so. Walls and hills reflect
  signals, so take more readings where the area stays large. One receiver can't place a signal without moving.

## Keys

| Key | Does | Key | Does |
|---|---|---|---|
| ◀ ▶ | Tune | M | Mode |
| ▲ ▼ | Seek the next signal | A | Filter width |
| 0-9 | Type a frequency in MHz | S | Tuning step |
| Enter | Identify this signal | W E | Zoom |
| D | Discover | V B | Volume |
| N | Bands | Space | Mute |
| L | Bookmarks and history | Q | Squelch |
| K | Save a bookmark | P | Peak hold |
| O | Options | T | Waterfall colours |
| H | Learn about what is heard | R | Record |
| J | Log of this frequency | U U | Dual watch on and off |
| Y | Waterfall, or the listening screen | U | Move between the two |
| I | Find where a signal comes from | M | Watch for traffic (Discover) |
| Tab | All keys, and the sections | Tab Z | Raw buzz of digital calls |
| Tab C | Voice cleaner | Tab X | Log on or off here |
| Tab S | Scanner | Tab A | Alerts, and your list of groups |
| Tab F | Find where a signal comes from | G | Live map |
| Tab T | The last hours as a waterfall | Tab B | Busy times (statistics) |
| Tab P | Places, each with its own lists | Tab D | Deep scan |
| Tab E | Follow TETRA calls, on or off | | |

In Bookmarks: Left and Right go from label to label, T sets the labels, A the alert, M scans the list that is open, W chooses what to scan, P sets the priority channel, S leaves one out of the scan, B shows its busy hours, and G opens the places.
B shows busy hours in Discover and History too.

Dual watch: tap U twice to turn it on, once to move between the two frequencies. On a repeater or
duplex channel the other half is filled in for you; elsewhere the app tries the likely ones in the pauses until one
answers. G picks the next guess, Y shows both spectra, and K offers to save both under one bookmark.

Dual watch and Discover's watch stay silent on DMR and TETRA, because their stations send idle filler and data most of the time.
Options has a switch, *Digital while watching*, to include it.

Esc goes back. Holding it closes the app.

On the Mac also: click the spectrum to tune to what is there, drag to tune along, scroll to step, pinch (or ⌥ scroll) to
zoom, and scroll over a digit of the frequency to change it.

## Receiver

Every RTL2832U dongle that librtlsdr knows should work: tuners R820T, R820T2, R860, R828D, E4000, FC0012, FC0013 and
FC2580, the RTL-SDR Blog V3 and V4 included. The app takes over the range of the tuner it finds.

- It only receives, and shows 2.4 MHz at a time.
- Gain is automatic, or by hand under the receiver's name at the bottom left. The FC0012 and FC2580 have no automatic
  gain of their own, so the app does it for them.
- *Short wave input* listens below 24 MHz on dongles made for it (Blog V3). A Blog V4 does that by itself.
- *Power the antenna* sends 4.5 V up the cable for an amplifier. It is always off when the app starts.
- Only one app can use the dongle at a time.
- Its crystal is a little off and drifts as it warms. The app measures that on GSM 900 phone masts (935 to 948 MHz)
  and corrects for it. Where there are none, Options can take the correction from a strong FM station.
- Only openly coded signals are decoded. Anything encrypted is labelled as such and left alone.
- Rules on what you may listen to and pass on differ by country.

**Not yet tried with a real dongle.** The USB part is tested against a pretend one. Worth checking on the first run:
that it opens, the gain, tuning quickly around, unplugging and plugging in again, and a long evening of sound.

Bookmarks, recordings, pictures and the transmission log are in `~/Library/Application Support/SDR Pro`. Callsigns
come from the RadioID.net list: `user.csv` in that folder, which Options can fetch. A copy you build yourself starts with one.

## What is different from the Cardputer

| | Cardputer | Mac |
|---|---|---|
| Spectrum and waterfall | 293 Hz steps, 320 columns | 37 Hz steps, drawn by the graphics chip |
| Range | 50 to 948 MHz | whatever the tuner reaches, up to 500 kHz to 2.2 GHz |
| Transmission log | 300 clips, 200 MB | 3000 clips, 2 GB |
| SSTV pictures | 320 wide | 640 wide |
| DMR speech | quickest setting | best setting |
| Map | 320 x 170 | as large as the window, with mouse, trackpad and more names |
| Friends and backup | through the SPKG Store | not there: they need that store |
| Bookmark scan | 320 ms a channel | 200 ms |

## Updating from the original

```bash
./sdr update --check   # what is new, and what it touches
./sdr update           # merge it, adapt, build, test, commit
```

The radio code comes over as it is; Cardputer-only files stay out. New options, help lines, bands, decoders, lessons and
listening panels show up by themselves. When a screen has changed or something clashes, Claude Code, if installed, is asked to bring the Mac
interface in line. Nothing is committed before it builds and passes every test, and nothing is pushed.

Use this instead of GitHub's *Sync fork* button, which would bring the Cardputer files back or stop at a conflict.

## Working on it

```bash
./sdr build     # build/SDR Pro.app
./sdr test      # all tests, side by side
./sdr release   # the .dmg for other people, with librtlsdr and libusb built from source
```

How it is put together is in [CLAUDE.md](CLAUDE.md), and how the radio works in [docs/DESIGN.md](docs/DESIGN.md).

## Licences

The code here is under the [MIT licence](LICENSE), with the parts below under their own. The app you download also contains librtlsdr (GPL 2 or later)
and libusb (LGPL 2.1 or later), so that app as a whole is under the GPL, version 2 or later. The source of both libraries is attached to each release, and all
the licences are inside the app, in `Contents/Resources/Licences`.

The Meteor-M picture decoding is dbdexter-dev's meteor_demod and meteor_decode (MIT), in [src/meteor](src/meteor).

The map of towns and countries is made from Natural Earth (public domain) and [GeoNames](https://www.geonames.org) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/),
names reduced to plain letters). The street map is © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, under the
[Open Database License](https://opendatacommons.org/licenses/odbl/), taken from [Overture Maps](https://overturemaps.org).

Fonts: Montserrat and DejaVu Sans Mono, with licences in [assets/fonts](assets/fonts).

The voice cleaner uses [RNNoise](https://github.com/xiph/rnnoise) (BSD licence, in [third_party/rnnoise](third_party/rnnoise)).

DMR, NXDN and dPMR speech is decoded with [mbelib](https://github.com/szechyjs/mbelib) (ISC licence, in [src/mbelib](src/mbelib)).
AMBE+2, the codec they use, was patented by DVSI. The European patents have lapsed; in the United States one runs
until 2028. Check the rules where you are.
