# SDR Pro for Apple silicon

A native Mac app around the radio code of https://github.com/danko2609/sdr_pro, which is made for a small handheld (the
Cardputer Zero). New work there is taken over with `./sdr update`, so the first rule is: **change `src/` as little as
possible**, and put Mac things in `mac/`.

## Commands

- `./sdr build`, `./sdr run [--sim]`, `./sdr install`, `./sdr test [part of a name]`, `./sdr update [--check]`, `./sdr release`
- A release: set `mac/VERSION`, `./sdr release`, tag `mac-vVERSION` (the original may use `vVERSION`), and attach the `.dmg` and both library archives from
  `build/release/libs` (their licences ask for it). The RadioID.net list is not in it: their terms give no leave to pass it on.
- To look at a screen without a dongle, let the app take its own picture:
  `"build/SDR Pro.app/Contents/MacOS/SDR Pro" --sim --silent --data /tmp/x --size 1280x800 --script "tune 96.5; wait 4000; key d; wait 3000; shot /tmp/x.png; say; quit"`
  Steps: wait MS, key/type TEXT, up/down/left/right/enter/esc/tab, tune MHZ, view N (SDRView), sweep ROW, band ROW, click X Y,
  drag X Y X Y, scroll X Y LINES, shot FILE, say (prints the state), quit. The simulated stations are in `src/source_sim.cpp`.

## How it is put together

- `src/`, `third_party/`, `tests/`: the original. `src/ui.cpp` is still in charge of what every key does, the scan, the watch and so on;
  only its drawing is replaced. The Mac changes in `src/` are higher limits, `Source::kMin/kMax` set by the dongle, `Engine::tap_to`,
  `AudioOut::native`, and 640-wide SSTV pictures.
- `mac/core/`: the dongle through librtlsdr, sound through CoreAudio, the fine spectrum (`display_tap`), extra bands.
- `mac/app/Radio.mm`: includes `src/ui.cpp` and gives Swift everything it shows (`Radio.h`). It says which original
  drawing function each block follows. Main thread only. `More.mm` does the same for the map, scanner, alerts, deep scan, past hours,
  busy times and places; `Inside.h` is what the two share.
- `mac/core/sharp.*`: takes the original's drawing (`Canvas::finer`) and draws it again at full resolution. The listening panel, Learn, the tour, the
  Tab key list and any screen without a native one are shown this way, so they follow the original by themselves.
- `mac/core/big_map.*`: the map for a large window. It includes `src/geo.cpp` and `src/streets.cpp` in a namespace of its own to read their files.
- `mac/app/*.swift`: the interface. `Model.swift` moves the radio on 60 times a second and redraws at most 13 times a second;
  the spectrum and waterfall draw themselves.
- `mac/tools/ui_tables.py` takes the texts of Options and Help out of `src/ui.cpp` at build time. `mac/tools/upstream.py` is the update.
- Sources in `src/` and `mac/core/` are found by themselves; there is no list to keep.

## Mind

- Everything C++ is built with `-ffast-math`: no NaN or infinity as a marker.
- The app and the original share the same selection state (`hit_id_`, `band_row_`...): set it, then send the key, so mouse and keys agree.
- A new screen in the original's `View` list appears drawn as on the handheld (`Original` in `Screens.swift`) until it has a native one. Learn stays that way. Friends is
  left out of the sidebar: it needs the SPKG Store.
- Wording: short, plain sentences for people who are new to radio. Colour never carries meaning alone.
- The dongle code has only been run against the pretend one in `mac/tests/test_mac.cpp` so far.
