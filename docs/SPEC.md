# Switchtone specification

Single source of truth. README and PLATFORM.md describe what ships; this file says what must be true. A change that breaks a line here is a bug, or this file changes first.

Target: macOS 26 and later, Apple silicon, Xcode 27 or later (Swift 6). Bundle id `info.gabrimatic.switchtone`. Free, native Swift. It lives in the menu bar, and is a regular app with a Dock icon only while one of its windows is open.

Windows, permissions, menus, login item, launch and icon code live in Sources/Kit, the same files in every app of this family.

## 1. Sound

1. Real recorded samples only, from lossless sources under CC0 or MIT, credited in the README, with the license notice shipped next to them. 48 kHz, 24-bit stereo, a real low end around 120 to 300 Hz, and the hit within 2.5 ms of the sample's start. Three profiles: Linear (creamy), Tactile (thocky, default), Clicky (crisp). Press on key down, release on key up, for every key in every app. That includes the top row while it controls the Mac (brightness, Mission Control, Spotlight, Dictation, Do Not Disturb, keyboard light, playback, volume): each sounds from its own cap. The extra key event macOS sends after the Globe key is not a second key.
2. Hold a key: silent after the first press (no auto-repeat sound). A release with no press heard is silent.
3. Per-key tuning, random sample and pitch variation per press.
4. Speed dynamics, continuous: a slow press lands hard (full level, bright, rings out over about 80 ms); at full speed, about 110 words a minute, a key is half as loud, darker and rings out in half the time. Each strike varies slightly in length.
5. Natural key-up timing: release plays 6 to 13 ms after the key-up event, never closer than 22 ms to its own press, scheduled on the host clock. Its level falls with typing speed but it never stops.
6. Strikes are independent: none cuts another off while a voice is free, each sounds from its own key, and they overlap freely. Each rings out on an exponential decay to -40 dB, and a new strike makes equal-power room for what is still ringing, so a flurry never piles up.
6a. A strike ends without a click, however it ends. When all eight voices are busy the oldest gives way and its last level falls away under the new hit. When the sounds go off, what is ringing fades over 2 ms before the output stops.
6b. Depth: every recording plays 7% slower, like a heavier cap, and each strike excites a case resonance on its own low note (105 to 175 Hz, long keys lowest). The harder the touch, the more the case rings; fast keys and releases barely move it.
7. Stabilizer character on big keys (Space, Return, Delete, Shift): short metallic ticks after the hit, hit itself untouched.
8. Volume 0 plays nothing and lets the output sleep; the state line says "On, at volume 0".

## 2. True 3D sound

1. Every key has its place on a MacBook ANSI layout, from its column and row. The middle of the image is where the hands meet, between F and J: the home row is a mirror image around it, and the keys at the edges (the key left of 1, Delete) sit equally far out. Other layouts play correctly with approximate positions. The drawn keyboard and the 3D scene read the same table, so a key is seen where it is heard.
2. Headphones and AirPods: `AVAudioEnvironmentNode`, each key a point source about 30 cm below and 40 cm in front of the ears, `HRTFHQ`, `outputType = .headphones`. Edge keys about 36 degrees out. Under Low Power Mode or serious/critical thermal state: plain `HRTF`. If the output offers no HRTF, the stereo stage.
3. Speakers (built-in and external): the stereo stage. Each voice has an equal-power gain per channel and a short inter-channel delay, the near channel first: 12 dB and 0.35 ms at the edge by design, with a curve that opens up the middle of the board. Mirror-image keys differ by under 1.25 dB. The environment node is out of the graph. With 3D off: plain stereo, 4.5 dB at the edge, no delay.
4. Head tracking on supporting AirPods/Beats: `listenerHeadTrackingEnabled`, switchable in the panel and in Settings (Follow head movement, shown only on headphones with 3D on). Decision on record: `CMHeadphoneMotionManager` is not used because the engine's own tracking needs no motion permission or update loop; if a device needs it, reopen the decision here first.
5. Dry on every path: no reverb, nothing rings past the strike.
6. Near and far rows differ by about 1 dB on both paths.
7. Route changes (headphones in/out, default device, jack data source) re-pick the rendering live and restart output. A start that failed for want of an output is tried again on the next key and when an output is back. Every Core Audio listener is let go with the device it watched. Bluetooth counts as headphones unless the name marks a speaker (speaker, soundbar, HomePod, TV and the like).
8. 3D off means plain stereo, no environment cost, spatial data never loaded. The same holds for speakers: the HRTF data loads only when headphones first play.

## 3. Latency and real-time safety

1. 64-frame output buffer (1.3 ms at 48 kHz). What Switchtone controls, from the tap callback to the sample leaving for the device, stays under 10 ms with a target of about 2 ms. The output device's own path comes on top and is reported as read from Core Audio (`OutputPath`): device latency, stream latency and safety offset, never `presentationLatency` alone. On the built-in speakers that is 16.6 ms and no app can shorten it. The counters report the delay from the key event's timestamp to the tap callback as median, 95th percentile, average and maximum, and the first key after five quiet seconds on its own: the median is the figure that judges Switchtone, because one press delayed by a busy Mac or a waking core moves the average and the maximum but not the median.
2. Every sample starts on its hit: no finger noise ahead of the bottom-out, and leading silence trimmed at load.
3. No lock, allocation, system RNG, or main-thread/hardware wait on the event-tap thread. Settings are atomics; the bank is an atomically swapped pointer; the tap thread owns its voices' bookkeeping and reaches the render thread through a single-producer ring. The render thread takes no lock and allocates nothing.
4. Previews and wake presses play on their own voices; hover-out never cuts off typing.
5. After the output pauses, the first press restarts it and plays if ready within 120 ms. Unlocking the Mac, waking to an unlocked screen and coming back from another user warm the output ahead of the first key; a locked screen, a sleeping display and another user stop it. A left click warms it only within two minutes of the last key and never in Low Power Mode or under thermal pressure; a scroll never does; turning Switchtone on warms it only when a key would sound (on, allowed, not paused by a Focus or the microphone, volume above 0).
6. The event-tap and render threads never wait for the main thread, so a permission check there (about 8 ms) can never delay a sound. The panel is on screen before anything is checked or decoded for it.

## 4. Panel (SwiftUI)

1. A click on the menu bar icon opens the panel under it, centered on the icon and fully on screen. On macOS 27 the menu bar itself says when to open and close (`NSStatusItemExpandedInterfaceDelegate`), so the icon stays lit while the panel is up and left and right move to the next icon, as from any menu. Option-click turns the sounds on or off with a haptic and opens nothing.
2. The panel takes the keyboard without making Switchtone the active app, so the app in use keeps its place. Esc, Command-W, a click anywhere else, a second click on the icon, a change of Space or of displays close it. It fades out, and the keyboard is back with the app in use before the fade.
3. Keys: 1, 2 and 3 choose the switch and play it once, up and down change the volume by 5%, Space turns the sounds on or off, Command-comma opens Settings, Command-Q quits. With Keyboard navigation on, Tab moves through the controls.
4. Header: the mark, the app's name, the state line and the Keyboard sounds switch. The mark's sound sinks into the keyboard when nothing would sound.
5. One notice at a time says what is in the way, most basic first: Input Monitoring, a deaf permission, no sound output, a Focus, the microphone, a muted Mac, hidden keys. The first two carry the Allow… button. The state line, the same in the panel and on the icon, says it in a few words: "On · Tactile", "On, at volume 0", "Off", "Needs your permission", "No sound", "Paused by Focus", "Paused by the microphone". A muted Mac and hidden keys leave it at On, since Switchtone is.
6. Three switch cards in one `GlassEffectContainer`, interactive glass, the chosen one washed in the accent with an edge and a check mark that hand over without overlapping. Keyboard focus is a thin neutral outline outside the card. Each card has the keycap with a wave that tells the switch's character. Resting on a card for 280 ms plays a short phrase in that switch while its wave draws itself; leaving stops it. Choosing decodes in the background.
7. Nothing plays while the sounds are off, paused or at volume 0, previews included. Without the permission previews still play.
8. Volume slider with a variable-value symbol and percentage; haptic at 0 and 100; letting go plays the new level once.
9. 3D sound with the current output named, and Follow head movement (headphones, 3D on).
10. The shortcut, Settings… and Quit. What is set once and left alone (passwords, microphone, login, menu bar icon, trackpad tick) lives in Settings.
11. IBM Plex Sans and line SF Symbols per docs/DESIGN.md. A notice opens and closes inside the panel at the display's rate, and nothing is clipped at any state. Perfect light and dark.

## 5. Input Monitoring UX

1. The permission is one row, the same in the welcome window and in Settings > Permissions, with one button and a live state:
   - Allow… clears Switchtone's own old entry, asks macOS, and opens the Input Monitoring list in System Settings when macOS shows no prompt.
   - While it waits, the row says what to turn on there, and the window stays in view beside System Settings.
   - Allowed appears by itself, the tap starts without a restart, and Switchtone's window comes back to the front. A refusal, or closing System Settings, brings Allow… back.
2. The panel's notice and Settings > Sounds carry the same button: it opens the window with the row and asks.
3. The menu bar icon shows an exclamation mark while the permission is missing or deaf, and while there is no sound output. A permission taken away shows at once.
4. macOS can hand out a tap that stays deaf, when the permission belongs to an older copy. Until the first key arrives, the system's clock of the last key press is compared with what the tap has heard: every 3 s for the first two minutes, then only when the user switches apps. Keys missed in two looks mean a deaf tap. Keys typed under secure keyboard entry, on a locked screen or by another user do not count.
5. A deaf tap restarts Switchtone once, at most every 10 minutes. Still deaf, it says "Allow Switchtone once more", and restarts once more when that is done. A later launch with the permission missing opens Settings > Permissions.
6. At rest nothing polls: the state is read when an app comes forward, and more than once a second only while an answer is on its way or the row is on screen.
7. Never stores, logs or sends what is typed; the log carries counters only.

## 6. System integration

1. App Intents: Toggle Switchtone Sounds, Turn Switchtone Sounds Off ("Mute Switchtone"), Turn Switchtone Sounds On ("Unmute Switchtone"), Set Switchtone Switches, Set Switchtone Volume; Siri phrases via App Shortcuts. Fixed-state intents set, never toggle. Set Switchtone Sounds (on or off) is hidden from the Shortcuts library.
2. Focus filter mutes while a chosen Focus is on; the panel says so. A Focus that ended while Switchtone was not running does not leave it muted.
2a. Mute while the microphone is on (Settings > General, off by default, `muteWithMicrophone`): quiet while any app records, back when none does. It reads from Core Audio whether a process is recording, by notification, only while the setting is on. No microphone permission, no microphone opened. The system's own wake-word listeners do not count.
2b. Control-Option-Command-K turns the sounds on or off from any app. It is a system hot key, so the app in front never receives it, and it works before Input Monitoring is allowed. Turning the sounds on this way without the permission opens the window that asks for it.
3. Control Center / menu bar `ControlWidgetToggle` in a sandboxed WidgetKit extension showing on/off (state file in `~/Library/Application Support/info.gabrimatic.switchtone/`); shows off after Switchtone quits, including after SIGTERM.
4. Login item through `SMAppService` only, starting on. It is registered when the welcome window closes, never before. No launchd agents, no cron.
5. Every setting is written to the `info.gabrimatic.switchtone` defaults domain on first launch and on each change, so `defaults read` shows the real state. The domain is the store: a write from outside the app (`defaults write`, a script) is adopted live (panel, sounds, tap), a deleted or invalid value is written back as the default; `state.json` only tells the control whether Switchtone is running with its sounds on.
6. Haptics: slider ends, switch choice, Option-click and the shortcut, permission arrival.

## 7. Accessibility

1. VoiceOver label, value and hint on every control; cards are selectable buttons with "title, character"; the menu bar icon reads its state; the keyboard in Settings is one element whose action plays the chosen switch.
2. Reduce Motion: changes cross-fade, the panel fades without moving, and the drawn keyboard is a still that answers a click.
3. Reduce Transparency: solid card surfaces. Increase Contrast: borders added.
4. Full Keyboard Access: Tab order follows reading order.

## 8. Resource budget

1. Idle (output paused): about 0% CPU, one listen-only event tap, no timers once a key has been heard or the first two minutes after launch have passed. While the output runs, one 10 s check decides when to pause it, and notices an output that stopped by itself. While the panel or a window is open, one check a second looks for hidden keys.
2. Output running: about 1 to 2% of one core. Pause after one quiet minute; at volume 0 never starts.
3. RAM, as the physical footprint (`footprint -p`, Activity Monitor's figure; `ps` rss also counts pages the system has freed but not taken back and runs 20 to 80 MB higher): about 25 MB on the speakers with the output running, about 3 MB of it per sample bank; the HRTF data comes on top on headphones; SwiftUI's own data adds about 30 MB once the panel or a window has opened, and the system keeps it. Switching profiles must not grow it: the old bank is released two seconds after the swap and its pages are returned at once.
4. No crashes, no console errors from `info.gabrimatic.switchtone` at default log level.

## 9. Security and privacy

1. Listen-only event tap; only which key moved is read, never characters. The tap also receives the top row's media keys, and left clicks, counted only as a signal to warm the output (no position, no target); scrolls are not received. No network access, no analytics, no files with typing data.
2. Secure keyboard entry silences everything when Mute when typing passwords is on. When another app keeps it on, the panel says that the keys are hidden.
3. Sandboxed extension, read-only exception for the state file only. Hardened runtime signing. Releases are signed with the project's own certificate, self-signed and the same one every time, so an update keeps its permission. install.sh and scripts/package.sh check for it.
4. No secrets and no hardcoded credentials. No names of other apps in code, UI or docs (the sound authors are credited in the README).
5. Two private pieces, both loaded at run time and never linked: `MultitouchSupport`, behind a capability check, for the trackpad tick, and `TCCAccessPreflight`, which tells "never asked" from "refused", with the public check as its fallback.

## 10. Trackpad tick

1. A tap on the trackpad on every press that plays a sound, never on a release or an auto-repeat, and only while the gate is open (sounds on, allowed, not paused by a Focus or the microphone, volume above 0, not in secure entry).
2. Settings > Sounds > Trackpad tick, on by default (`trackpadTick` in the defaults domain), adopted live from outside the app. Without an actuator the row says "Needs a Force Touch trackpad" and is disabled.
3. Through `MTActuatorCreateFromDeviceID`, `MTActuatorOpen` and `MTActuatorActuate`, resolved at run time. The capability check is every symbol resolving, a device existing and its actuator opening, and it runs off the main thread. Anything missing means no tick and no error, ever.
4. An actuation takes about 4 ms, so it never runs on the event-tap thread: the tap raises a flag and a thread of its own does the rest. Presses during a tick fold into one. The actuator is closed after 30 quiet seconds, reopened on the next press, and given up on silently after five failures in a row.

## 11. Out of scope

Custom sound packs, per-app rules, non-Apple-silicon, macOS before 26, desktop widgets, notifications, Metal shaders.

## 12. Windows and settings

1. Settings has Sounds, General, Permissions and About, and opens on the pane it was left on.
   - Sounds: the live drawing, Keyboard sounds, the switches, the volume, 3D sound, Follow head movement (headphones), Trackpad tick, and the same notice as the panel when something is in the way.
   - General: Mute when typing passwords, Mute while the microphone is on, the shortcut, Launch at login, Show menu bar icon.
   - Permissions: section 5, and the way back to the welcome window. About: version, tagline, "Using Switchtone" and links.
2. The live drawing is a keyboard that types by itself: keys go down in accent and their sound rises from where they sit, in the shape of the chosen switch; with 3D sound off it rises close to the middle, and with nothing to hear nothing rises. In Settings the keyboard can be played: a click presses the key under the pointer and sounds it from its place, a drag runs across the keys, and the drawing waits meanwhile.
3. While one of its windows is open, Switchtone is a regular app: Dock icon, menu bar, Command-Tab, and the window comes to the front with the keyboard, whatever was in front. When the last window closes it goes back to the menu bar alone, and the app used before comes forward.
4. The welcome window shows the live drawing, the permission and the Launch at login switch. Its button, Esc and the close button end it the same way, and it never returns on its own. A first run cut short by quitting is not finished.
5. Opening the app again from Finder, Spotlight or its Dock icon brings back the window that is open, shows the welcome window until it is finished, and Settings after that. Only one copy runs: a second process leaves the first one alone and ends. SIGTERM is a normal quit, and the control shows off after it.
6. Opened from a disk image, Downloads or the Desktop, Switchtone offers to move itself to Applications first.
7. Settings > General > Show menu bar icon, on by default (`showMenuBarIcon`). Turning it off removes the icon at once and the app keeps running; a launch with it off never creates it, so it takes no room in the bar. A `defaults write` is adopted live. The app works fully without its icon, also when the system has hidden it for lack of room.

## Design language

docs/DESIGN.md is binding for every surface, icon and word in this app.
