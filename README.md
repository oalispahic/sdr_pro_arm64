<p align="center"><img src="assets/logo.svg" width="140" alt="SDR Pro logo"></p>

# SDR Pro for Apple silicon

Explore the radio spectrum on a Mac with a USB RTL-SDR stick. It shows what is on the air, finds signals by itself,
says what they probably are, and lets you listen. This is the native Mac version of
[danko2609/sdr_pro](https://github.com/danko2609/sdr_pro), which was made for the M5Stack Cardputer Zero: the same
radio code, compiled for the M chips, under an interface made for a large screen.

![Listening](docs/mac/listen.png)

| | |
|---|---|
| ![Discover](docs/mac/discover.png) | ![Dual watch](docs/mac/dual.png) |

Pictures are of the simulated receiver.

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
- **Reads what is open**: weather sensors and remotes on 433 MHz, amateur positions and weather (APRS), ship
  reports (AIS), pager text (POCSAG), weather balloons (RS41), aircraft text (ACARS), utility meters on 868.95
  (wireless M-Bus: who the meter is, and the reading when it isn't encrypted), DMR channel details and Morse
  identifiers. They collect in Messages, on the J key; I there shows a message whole.
- **Pictures**: SSTV from radio amateurs and from the space station on 145.800 (Robot, Martin, Scottie and PD
  modes), drawn as they come in and saved in the app's pictures folder.
- **Airband**: aircraft and towers in AM, with the sound trimmed to the voice band so there is less hiss. Type
  a channel as charts print it (118.010) and the app tunes the frequency it means (118.0083).
- **DMR speech**: unencrypted DMR calls are played as speech from the first burst received, also when the signal is
  weak or a little off frequency. Each channel's colour code, tuning and openness are remembered. *Identify*, then I,
  explains what the channel says about itself. Calls are played with the caller's callsign, name and town from the
  public RadioID.net list. Encrypted calls stay silent. Each call is noted in Messages.
- **Voice cleaner**: takes hiss, clicks and steady whistles out of narrow FM, AM and SSB voices. C changes how much.
- **Transmission log**: keeps what is said while you are away, to play back with X.
- **Tells speech from music**: a VOICE or MUSIC tag on what you are listening to, and on signals in the list.
- **Remembers** what a sweep found between sessions. It sweeps only while Discover is open, never while you listen.
- **Bands**: what lives where in Europe, in plain words.
- **Listen**: FM stereo with station names (RDS), narrow FM with CTCSS tones, AM, USB, LSB and CW. Record to WAV.
- **Bookmarks and history** of everything it found.
- **Scan your bookmarks** like a scanner: M in Bookmarks goes round them and stops wherever someone talks. P makes
  one the priority channel, checked every second or so between the others; S leaves one out.
- **Weather pictures** from the Meteor-M satellites on 137 MHz: W in Bands opens a screen that waits for a pass and
  builds the picture line by line, then saves it as a PNG in `pictures`. It needs a 137 MHz antenna outdoors.
- **Busy hours**: B on a bookmark, a found signal or a history entry shows a 24-hour picture of when that channel is
  on the air, filled in by sweeps, watching, the scan and listening.
- **Stays on frequency by itself**: it measures the receiver's crystal error on a GSM phone mast when it opens and
  now and then after, never while something plays, so narrow channels stay centred as the stick warms up.
- **Find a transmitter**: I opens a finder with one big reading, the best so far, the last 12 seconds, and beeps
  that climb in pitch as you get closer.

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
| H | Help | R | Record |
| J | Messages | U U | Dual watch on and off |
| Y | The data itself | U | Move between the two |
| I | Find where a signal comes from | M | Watch for traffic (Discover) |
| C | Voice cleaner | X | Transmission log |

In Bookmarks: M scans them, P sets the priority channel, S leaves one out of the scan, and B shows its busy hours.
B shows busy hours in Discover and History too.

Dual watch: tap U twice to turn it on, once to move between the two frequencies. On a
repeater or duplex channel the other half is filled in for you. Each frequency gets its own
pane, and K offers to save both under one bookmark.

Dual watch and Discover's watch stay silent on DMR, because its repeaters send idle filler and data most of the time.
Options has a switch, *DMR while watching*, to include it.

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
| Bookmark scan | 320 ms a channel | 200 ms |

## Updating from the original

```bash
./sdr update --check   # what is new, and what it touches
./sdr update           # merge it, adapt, build, test, commit
```

The radio code comes over as it is; Cardputer-only files stay out. New options, help lines, bands and decoders show up by
themselves. When a screen has changed or something clashes, Claude Code, if installed, is asked to bring the Mac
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

Fonts: Montserrat and DejaVu Sans Mono, with licences in [assets/fonts](assets/fonts).

The voice cleaner uses [RNNoise](https://github.com/xiph/rnnoise) (BSD licence, in [third_party/rnnoise](third_party/rnnoise)).

DMR speech is decoded with [mbelib](https://github.com/szechyjs/mbelib) (ISC licence, in [src/mbelib](src/mbelib)).
AMBE+2, the codec DMR uses, was patented by DVSI. The European patents have lapsed; in the United States one runs
until 2028. Check the rules where you are.
