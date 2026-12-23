# Switchtone

[![Release](https://img.shields.io/github/v/release/gabrimatic/switchtone.svg)](https://github.com/gabrimatic/switchtone/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform: macOS 26+](https://img.shields.io/badge/platform-macOS_26+-lightgrey.svg)]()
[![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-native-blue.svg)]()
[![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg)]()
[![Sounds: CC0 and MIT](https://img.shields.io/badge/sounds-CC0%20%2B%20MIT-green.svg)](#sound-credits)

**Real mechanical keyboard sounds for every key you press, placed in 3D where each key sits on your keyboard.**

Switchtone is a free, native menu bar app for anyone who wants the sound of a mechanical keyboard on a Mac. It plays a recorded press when a key goes down and a release when it comes back up, in every app. It has no network access and no analytics.

[Website](https://gabrimatic.github.io/switchtone/) · [Download](https://github.com/gabrimatic/switchtone/releases/latest) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

<p align="center">
  <img src="assets/hero.png" width="860" alt="A drawn keyboard with one key lit on the left and one on the right, sound waves coming from each, and the three switch profiles Linear, Tactile and Clicky">
</p>

## Install

One line. It downloads the latest release, checks its SHA-256 against `SHA256SUMS.txt`, installs to `/Applications` and opens Switchtone:

```bash
curl -fsSL https://raw.githubusercontent.com/gabrimatic/switchtone/main/install.sh | bash
```

To read it first: [install.sh](install.sh). Options: `--no-open`, `SWITCHTONE_VERSION=1.0.0`, `SWITCHTONE_INSTALL_DIR=$HOME/Applications`.

Or download `Switchtone-<version>.dmg` (or the `.zip`) from [Releases](https://github.com/gabrimatic/switchtone/releases/latest) and drag Switchtone to Applications.

### First Open

Switchtone is free and open source. Releases are signed with the project's own certificate, not notarized by Apple, so macOS blocks the first open of a copy you downloaded in a browser. `install.sh` does not hit this.

1. Open Switchtone. macOS says it cannot verify the app. Choose **Done**.
2. Open **System Settings > Privacy & Security** and scroll to **Security**.
3. Next to the note that Switchtone was blocked, click **Open Anyway** and confirm.

You do this once per download. Every release from 1.1.0 on carries the same signature, so macOS knows an update as the same app and keeps its permission. Coming from 1.0.0, allow Switchtone once more: Settings > Permissions shows how.

## What It Does

Every key rings on its own from its own place, and the sounds overlap the way they do on a real board.

- **Three switch profiles**, cut from lossless recordings into 48 kHz, 24-bit stereo:
  - **Linear (creamy):** deep, short, muted.
  - **Tactile (thocky):** a rounder bump with a mid-range knock. The default.
  - **Clicky (crisp):** a bright click over a solid body.
- **3D sound.** Every key sounds from its own place on a MacBook keyboard, and the far right sits exactly as far right as the far left sits left. On speakers, each key has its own level in each channel and a short delay between them, so the stereo stage is as wide as the keyboard. On headphones and AirPods, Apple's high-quality HRTF rendering puts the keyboard half a meter in front of and below your ears, and AirPods with head tracking keep it in place when you turn. Turn 3D sound off for plain stereo.
- **It plays like a real board.**
  - Every hit rings the case under it, on its own low note, so a firm press has real weight.
  - Speed changes the touch. A slow press lands hard and rings out. At full speed a key is half as loud, darker and half as long, because fast fingers barely bottom out.
  - Each key has its own slight tuning.
  - Space, Return, Delete and Shift have a stabilizer rattle.
  - A release sounds when the spring has carried the keycap back up, a few milliseconds after you let go.
  - Holding a key down is silent after the first press, like a real switch.
  - A key released with no press heard stays silent.
- **A tick under your fingers.** Each press gives a tap on the Force Touch trackpad, ahead of the sound. Settings > Sounds > Trackpad tick, on by default.
- **Fast.** About 3 ms from the key event to the sound leaving Switchtone, measured on an M5 MacBook Pro. The output adds its own delay after that: see [Limits](#limits).
- **Every key.** The top row sounds too while it controls the Mac: brightness, Mission Control, Spotlight, Dictation, Do Not Disturb, keyboard light, playback and volume, each from its own cap.
- **Quiet when it should be.**
  - **Mute when typing passwords** (on by default) skips every sound while macOS secure keyboard entry is on: a focused password field, Terminal's Secure Keyboard Entry and the like. macOS already hides keystrokes from all apps while it is on; this setting also keeps the modifier keys silent.
  - **Mute while the microphone is on** (off by default) keeps your typing out of calls and recordings, whichever app they are in, and comes back when the microphone is free. Switchtone sees only that a microphone is in use. It never opens one.
  - A **Focus filter** mutes the sounds while a Focus you choose is on.
- **It says why it is silent.** No permission, no sound output, a Focus, the microphone, a muted Mac, or another app that hides the keys: the panel and Settings name the one thing in the way, and what to do about it.
- **Quiet at rest.** After a minute without a key the audio output pauses, so the Mac can sleep and Switchtone sits at about 0% CPU. While the output runs it costs about 1 to 2% of one core. Unlocking the Mac or pressing any key starts it again, and so does a left click within two minutes of the last key, outside Low Power Mode. At volume 0, or while Switchtone is off, paused or not allowed, the output stays off. Memory is about 25 MB on the speakers with the output running.
- **The panel** (click the menu bar icon):
  - On/off switch, also **Control-Option-Command-K** from any app, or Option-click the icon.
  - Switch cards that play a short phrase when the pointer rests on them.
  - Volume, 3D sound with the current output, and Follow head movement on headphones.
  - Keys: 1, 2 and 3 choose the switch, up and down change the volume, Space turns the sounds on or off, Esc closes.
- **Settings.** Sounds has a drawn keyboard you can play: click a key and hear it from its place. Below it are the switches, the volume, 3D sound and the trackpad tick. General has both mute settings, the shortcut, Launch at login and Show menu bar icon. Permissions shows the live state.
- **The menu bar icon is optional.** Turn it off in Settings > General when the bar is full, for example next to the notch, and open Switchtone again from Finder or Spotlight to reach Settings.
- **Behaves like a Mac app.** While Settings or another Switchtone window is open, Switchtone has a Dock icon, a menu bar and a place in Command-Tab. Close the window and it goes back to the menu bar.
- **Shortcuts and Siri:** Toggle Switchtone Sounds, Turn Switchtone Sounds Off ("Mute Switchtone"), Turn Switchtone Sounds On ("Unmute Switchtone"), Set Switchtone Switches, Set Switchtone Volume.
- **Focus filter:** System Settings > Focus > (a Focus) > Focus Filters > Switchtone.
- **Control Center:** add the Switchtone switch to Control Center or the menu bar. It shows whether the sounds are on and turns them on or off.

<p align="center">
  <img src="assets/panel.png" width="420" alt="Switchtone's panel: the Linear, Tactile and Clicky switch cards with Tactile selected, the volume slider and the 3D sound switch">
</p>

<p align="center">
  <img src="assets/settings-sounds.png" width="420" alt="Switchtone's Settings window on the Sounds pane: a drawn keyboard with one key down and its sound rising, and three switch cards with Tactile selected">
</p>

## Requirements

- Apple silicon Mac.
- macOS 26 or later.
- The Input Monitoring permission.
- Optional: a Force Touch trackpad for the tick, and AirPods or Beats with head tracking for Follow head movement.

## Permissions

Switchtone needs one permission, **Input Monitoring**, to hear key presses. It learns only which key went down or up, to pick the sound and its place. The tap also receives left clicks, used only as a signal that you are about to type, so the output can start ahead of the first key; where you click and what you click is never read. Scrolls and the pointer's movement are not received.

The welcome window asks for it with an **Allow…** button, and Settings > Permissions shows it at any time:

1. macOS asks whether Switchtone may monitor your keyboard. Choose **Open System Settings**. When macOS shows no question, Switchtone opens the list itself.
2. Turn on **Switchtone** in the list. If it is not there, add it with **+**.

Switchtone's window stays beside System Settings, says what to press, and shows a check mark the moment it is done. The sounds start without a restart. Until then the menu bar icon shows an exclamation mark, and the panel has the same button.

If macOS allows Switchtone and still sends it no keys, the permission belongs to an older copy. Switchtone restarts itself once, which usually cures it. When it does not, the panel says **Allow Switchtone once more**, and its button clears the old entry and asks again.

If you hear nothing, look at the panel's state line first: **Off**, **Needs your permission**, **No sound**, **Paused by Focus**, **Paused by the microphone** and **On, at volume 0** each say why, and a notice under it says what to do. A muted Mac and hidden keys have a notice of their own.

Switchtone asks for nothing else: no microphone, camera, screen recording, Accessibility, location or network. **Launch at login** uses macOS Login Items and starts on. To turn it off, use Settings > General, or System Settings > General > Login Items.

## Privacy

Everything stays on your Mac.

| What | Where it goes |
|------|---------------|
| Which key went down or up | Read in memory to pick a sound. Never characters, never stored, never logged |
| Whether a microphone is in use | Read from Core Audio only while **Mute while the microphone is on** is on. No microphone is opened |
| Left clicks | A signal to warm up the audio output. No position, no target |
| Sounds | Decoded from files inside the app |
| Settings | Switchtone's defaults domain, `info.gabrimatic.switchtone` |
| On/off state for the Control Center switch | `~/Library/Application Support/info.gabrimatic.switchtone/state.json` |
| Network | Not used. No analytics, no telemetry, no accounts, no update check |

The log carries counters only. Read it with `log stream --predicate 'subsystem == "info.gabrimatic.switchtone"' --info`. To write the counters on demand, run `kill -USR1 $(pgrep -x Switchtone)`. Details: [docs/PLATFORM.md](docs/PLATFORM.md).

## Limits

- Key positions assume a MacBook ANSI layout. Other layouts play the right sounds, with slightly different positions.
- Bluetooth output counts as headphones unless its name marks a speaker (speaker, soundbar, HomePod, TV and the like). Core Audio does not say whether a Bluetooth device is worn.
- Head tracking needs AirPods or Beats that support it. Elsewhere the keyboard stays fixed in front of you.
- No custom sound packs or per-app rules.
- macOS 27.3 runs an app's Shortcuts actions, Focus filter and Control Center control only when the app is signed by a developer team, so in these releases they do not run there yet.
- **Delay on the built-in speakers.** macOS's own speaker processing holds every sound for 15.6 ms, at every sample rate, plus a 1 ms safety offset. Core Audio reports both and no app can skip them. On a MacBook's speakers a key takes about 20 ms to reach the air, and about 3 ms of that is Switchtone. Under 10 ms needs an output with a shorter path of its own.
- **The first press after a pause.** It restarts the output, which takes 35 to 70 ms on the built-in speakers. That press still plays if the output is ready within 120 ms, so it arrives up to about 70 ms late. On a slower output, such as some Bluetooth devices, it stays silent. Unlocking the Mac warms the output ahead of the first key.
- **The trackpad tick uses a private framework.** There is no public API for a tick of this size, so Switchtone loads Apple's private `MultitouchSupport` framework at run time (`dlopen`) and calls `MTActuatorCreateFromDeviceID`, `MTActuatorOpen` and `MTActuatorActuate`. It checks that the functions and an actuator are there first. Without them there is no tick, Settings says what it needs, and nothing else changes. A macOS update can take it away at any time. The tick has one fixed strength. A private framework also rules out the Mac App Store, which Switchtone does not use.

Platform choices, measurements and what was left out on purpose are in [docs/PLATFORM.md](docs/PLATFORM.md). What must stay true is in [docs/SPEC.md](docs/SPEC.md).

## Build from Source

Requirements: Xcode 27 or later (Swift 6).

```bash
git clone https://github.com/gabrimatic/switchtone.git
cd switchtone
./build.sh --install
```

`scripts/package.sh` builds the release files into `dist/`. Details: [CONTRIBUTING.md](CONTRIBUTING.md).

## Uninstall

Quit Switchtone from its panel, or with Command-Q while one of its windows is in front. Delete it from Applications, then remove its settings and its state file:

```bash
defaults delete info.gabrimatic.switchtone
rm -rf ~/Library/Application\ Support/info.gabrimatic.switchtone
```

The login item goes with the app. To clear the rest, select Switchtone in **Privacy & Security > Input Monitoring** and press the minus button, and remove the Switchtone switch from Control Center or the menu bar if you added it.

## Sound Credits

Both sources are lossless, and both licenses were checked on the source's own page. The samples in `Resources/Sounds` are edited from them.

| Profile | Source | Author | Format | License |
|---|---|---|---|---|
| Linear, Clicky | [Keyboard Sound Dataset](https://zenodo.org/records/16564409), red and blue switches | Sony Corporation | 44.1 kHz, 16-bit | MIT, Copyright 2020 Sony Corporation. The full notice ships in `Resources/Sounds/NOTICE.txt` and inside the app |
| Tactile | [typing.wav](https://commons.wikimedia.org/wiki/File:399603_dustin-davis_typing.wav) (also on [Freesound](https://freesound.org/people/Dustin_Davis/sounds/399603/)), a large-diaphragm condenser over a keyboard | Dustin_Davis | 44.1 kHz, 32-bit float | CC0 1.0 |

The windows, cards and labels Switchtone draws itself are set in [IBM Plex Sans](https://github.com/IBM/plex), Copyright © 2017 IBM Corp. with Reserved Font Name "Plex", under the SIL Open Font License 1.1. The license text is `Resources/Fonts/OFL.txt`, copied into the app with the font.

### How the Samples Were Made

`Resources/Sounds/<profile>/<family>-<down|up>-<n>.wav` holds 58 files per profile, in 48 kHz, 24-bit stereo. `scripts/make-sounds.swift` generates them once and they are committed; the build only copies them.

The script reads each recording as mono at 48 kHz and picks 16 clean strokes, spread from dark to bright. For each stroke it cuts the press and its release out of the recording, starting right on the hit, then adds:

- a minimum-phase voicing EQ, so nothing rings ahead of the transient,
- a body: three damped modes between 128 and 296 Hz, rung by the stroke's own hit, so the low end starts with the transient and leaves it untouched,
- stereo: short reflections from about 1.9 ms on, above 280 Hz, added to one channel and taken from the other, so the hit is the same in both and the channels sum back to the stroke,
- a tail that fades into silence, and one gain for a press and its release, so they keep their recorded balance.

Space, Return, Delete and the modifier keys use the same profile's strokes, pitched down: the bigger the key, the lower.

To regenerate them, put the two sources in one folder and run the script. With the same Xcode, a run reproduces the committed files to the byte.

```bash
mkdir sources && cd sources
curl -L -o dataset.zip https://zenodo.org/api/records/16564409/files/keyboard_sound_dataset.zip/content
unzip -q dataset.zip -d keyboard_sound_dataset
curl -L -o 399603-typing.wav https://upload.wikimedia.org/wikipedia/commons/4/4f/399603_dustin-davis_typing.wav
cd ..
swiftc -O scripts/make-sounds.swift -o make-sounds -framework AVFoundation -framework Accelerate
./make-sounds sources Resources/Sounds
./make-sounds --analyze Resources/Sounds     # spectrum, stereo and attack per profile
```

## Contributing

Bug reports, ideas and pull requests are welcome: [CONTRIBUTING.md](CONTRIBUTING.md). Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md). Security reports go through [SECURITY.md](SECURITY.md).

## License

MIT. See [LICENSE](LICENSE).

## Trademarks

Apple, Mac, macOS, MacBook, AirPods, HomePod, Force Touch, Core Audio, Siri, Shortcuts, Spotlight, Finder, Terminal, Control Center, App Store, Xcode and Swift are trademarks of Apple Inc., Beats is a trademark of Beats Electronics LLC, Bluetooth is a registered trademark of Bluetooth SIG, Inc., and Sony, IBM, Plex, Zenodo, Wikimedia Commons, Freesound, GitHub and Buy Me a Coffee belong to their owners; Switchtone is independent and is not affiliated with or endorsed by any of them.

---

Created by [Soroush Yousefpour](https://gabrimatic.info)

[!["Buy Me A Coffee"](https://www.buymeacoffee.com/assets/img/custom_images/orange_img.png)](https://www.buymeacoffee.com/gabrimatic)
