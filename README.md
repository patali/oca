# oca

An open replacement for Creative's "Creative App", for the **Sound Blaster G8**
(USB `041E:329B`). Written in [Blood](https://github.com/anomalyco/blood). Windows only.

It is two programs built from one source:

- `oca-ui.exe` is the window.
- `oca.exe` is the same thing for the command line and for scripts.

Neither installs a service or keeps anything running. The sound card runs the effects
itself and holds its settings while it has power, so once it is set up nothing needs to
stay open (see Known limits for what happens after an unplug).

oca is an independent project. It is not made or endorsed by Creative Technology.

![The Sound page: sound modes, the Acoustic Engine effects, Scout Mode and Direct Mode](docs/sound.png)

| Equalizer | Microphone |
| :---: | :---: |
| ![The Equalizer page: ten bands and a pre-amp, with a curve drawn through them](docs/equalizer.png) | ![The Microphone page: CrystalVoice, voice effects and the microphone equalizer](docs/microphone.png) |
| **Mixer** | **Device** |
| ![The Mixer page: Windows volumes, bit depth and sample rate, and monitoring](docs/mixer.png) | ![The Device page: the digital filter and the sound card's options](docs/device.png) |

## What it does

Everything the Creative App offers for the G8:

| Creative App            | In oca                                                              |
| ----------------------- | ------------------------------------------------------------------- |
| Sound modes             | Sound page; `oca mode`                                              |
| Acoustic Engine         | Surround, Crystalizer, Bass and crossover, Smart Volume and its mode, Dialog Plus |
| Equalizer               | 10 bands and pre-amp, per output; `oca eq`                          |
| CrystalVoice            | Noise reduction, echo cancellation, smart volume, voice effects, 8-band microphone equalizer |
| Mixer                   | Windows volume and mute of every endpoint, monitoring levels        |
| Decoder                 | Dolby dynamic range: full, normal, night                            |
| Direct Mode, Scout Mode | Switches on the Sound page                                          |
| Playback and recording  | Output switch (speakers / headphones), bit depth and sample rate    |
| Device settings         | Digital filter, indicator lights, auto standby, SPDIF direct, USB Audio 2.0, factory reset |

And some things it does not:

- **Profiles**: the whole device (both outputs, microphone, options, monitoring) under one name.
- **A command line** for every setting, so a shortcut or a scheduled task can switch setups.
- **Presets for the output that is not active.** The sound card only lets the active
  output's effects be changed. oca remembers what is meant for the other one and hands it
  over when you switch, or at once with `--both`.
- **Search** in the preset lists, and an importer that copies the Creative App's own
  presets in (`oca import`, or the button on the Profiles page).
- It notices changes made elsewhere (the knob, another program) within about a second.
- `oca listen` and `oca raw`, for looking at what the device says.

Deliberately left out: **firmware updates**. A failed one can ruin the device, so oca never
sends that command. Use Creative's updater for it.

## Installing

Run `oca-setup-<version>.exe`. It installs for the current Windows user only, so it does not
ask for administrator rights:

- the two programs go to `%LOCALAPPDATA%\Programs\oca`;
- a shortcut, "oca - Sound Blaster G8", goes into the Start menu;
- the folder is added to your PATH, so `oca` works in a new terminal;
- oca appears in Settings > Apps > Installed apps, and is removed from there.

Nothing is set to start with Windows. Removing oca takes back exactly what setup added and
leaves your presets in `%APPDATA%\oca`.

`oca-setup-<version>.exe /Q` installs without any dialogs. From a copy of the source,
`powershell -ExecutionPolicy Bypass -File installer\install.ps1` does the same after a build;
it takes `-Quiet`, `-NoPath`, `-Desktop`, `-CloseRunning` and `-Launch`. The zip next to the
setup program holds the same files, to unpack anywhere and run without installing.

The setup program is not signed. Windows will warn about it if it was downloaded.

## Using it

Start `oca-ui.exe`. `oca-ui.exe equalizer` opens on that page (`sound`, `equalizer`,
`microphone`, `mixer`, `device`, `profiles`). Add `--software` to trade processor time for
memory; see Memory and CPU below.

From a terminal:

```
oca get                         everything
oca get playback                one group
oca set bass on bass-level 60   one or more settings
oca output toggle               speakers <-> headphones
oca eq "Bass Boost" --both      apply an equalizer preset to both outputs
oca profile save gaming --both  keep everything as 'gaming'
oca profile gaming --both       and bring it back
oca format speakers 24/96       Windows bit depth and sample rate
oca list                        every setting and the values it takes
oca                             all commands
```

Presets are plain JSON files in `%APPDATA%\oca\<kind>\`, one per preset; `oca <kind> show
<name>` prints one. Settings waiting for the other output are in `%APPDATA%\oca\pending.json`
(`oca pending` shows them, `oca pending clear` drops them).

## Building

You need:

- the Blood toolchain (`blood`) and LLVM, on `PATH`;
- Visual Studio Build Tools with the C++ workload. The UI library compiles native code, so
  the build needs the developer environment (`vcvars64.bat`).

Then:

```
.\build.ps1
```

It runs `blood check` and `blood test`, builds `oca.exe`, and makes `oca-ui.exe` from it (the
same program marked as a windowed one, so no console opens). Pass `-Blood`, `-Llvm` and
`-VcVars` if your tools live somewhere it does not find them, and `-SkipTests` to go faster.
Close the window first: Windows will not overwrite a running `oca-ui.exe`.

`.\package.ps1` then makes `dist\oca-setup-<version>.exe` and a zip. It uses IExpress, which is
part of Windows, so there is nothing to download. The icon comes from `assets\oca.ico`;
`tools\make-icon.ps1` draws it.

## Memory and CPU

Measured with `.\bench.ps1 -Seconds 30` on 31 December 2026. Numbers are megabytes.
"Private working set" is the RAM that belongs to the program alone; it is what Task Manager
shows as "Memory", and the fairest single figure. "Private bytes" is memory promised to the
program whether or not it occupies RAM.

| Running                                             | Working set | Private working set | Private bytes | Threads | Handles |
| --------------------------------------------------- | ----------: | ------------------: | ------------: | ------: | ------: |
| Creative App in the tray, with its two services     |       328.9 |               154.2 |         206.6 |      76 |    2385 |
| Creative App closed (its two services stay)         |        85.8 |                54.9 |          66.7 |       9 |     609 |
| oca window open, left alone                         |         6.1 |                 1.9 |         200.2 |      17 |     489 |
| oca window open, being used                         |   23.8 peak |            about 10 |         200.2 |         |         |
| oca window with `--software`, left alone            |         3.4 |                 0.9 |         118.3 |         |         |
| oca window closed                                   |           0 |                   0 |             0 |       0 |       0 |
| `oca get` (runs for under 0.1 s)                    |   12.3 peak |            3.4 peak |               |         |         |

What that says:

- Left alone, the window occupies a few megabytes of RAM; in use, about 24. That is less
  than the Creative App's services hold with the app closed.
- Private bytes are about the same as the Creative App's. Nearly all of oca's belong to the
  graphics driver, not to oca.
- The window uses about 0.14 s of processor time in 30 s when left alone (about half a
  percent of one core). The Creative services' processor time cannot be read without
  administrator rights, so there is no comparison for that.

The first row was taken earlier the same day while the Creative App was running; the
others after it had been closed. Your numbers will differ with driver and screen.

### How the window keeps its memory down

Opening a window through the graphics card loads the card's driver into the program, and
starting it up touches about 140 MB. Almost none of that is needed again. So a few seconds
after the window opens, and again about three seconds after each time it is used, oca hands
the pages it is not using back to Windows. They come back the moment they are touched, which
is why the figure rises to about 24 MB while you click around and falls again afterwards.
Before this the window sat at 143 MB of working set and 102 MB of private working set.

This lowers the RAM the window occupies, not what is promised to it: private bytes stay at
200 MB. `oca-ui.exe --software` (or `oca ui --software`) lowers those too, to about 118 MB,
by having the processor draw the window so that the graphics driver is never loaded. The
price is processor time while you use the window: 6.0 s against 0.8 s over the same nine
seconds of clicking through pages. Left alone it costs nothing extra. It is off by default.
## How it works

The G8 has a vendor HID interface (usage page `0xFF01`) next to its audio interfaces. The
Creative App talks to it in 65-byte reports, `00 5A <command> <length> <payload>`; oca speaks
the same protocol, worked out by reading the reports. All effects run inside the sound card.
The Windows side (volumes, mute, formats) goes through the ordinary Windows audio interfaces.

| File                | What is in it                                               |
| ------------------- | ----------------------------------------------------------- |
| `src/proto.blood`   | The reports: building requests, reading answers             |
| `src/hid.blood`     | Finding and opening the HID interface                       |
| `src/device.blood`  | One question, one answer; reconnecting                      |
| `src/settings.blood`| Every setting by name; reading and writing the lot          |
| `src/store.blood`, `src/presets.blood` | Presets on disk, and the ones waiting for the other output |
| `src/creative.blood`| Reading the Creative App's preset files                     |
| `src/audio.blood`, `src/volume.blood` | Windows endpoints: volume, mute, format   |
| `src/mem.blood`     | Handing unused memory back to Windows; drawing in software  |
| `src/main.blood`    | The command line                                            |
| `src/gui*.blood`    | The window: state and logic, controls, pages                |

## Known limits

- Only the Sound Blaster G8 is known to work. Other Sound Blasters use related protocols
  but have not been tried.
- **After an unplug or a reboot**: not tested. The settings held with all Creative software
  stopped and across USB reconnects, but the Creative App was seen sending the equalizer
  again when it starts, so the card may forget some of it when it loses power. If yours
  does, run `oca profile <name> --both` at login (a shortcut in the Startup folder is enough;
  it takes under a second and then exits).
- **Switching output on the device itself** while the window is closed does not hand over
  presets waiting for that output; the next oca command or opening the window does.
- **Factory reset** is implemented from the protocol but has never been sent to a device.
- **USB Audio 2.0** has never been switched. It restarts the USB connection, as Direct Mode
  does (that one is tested).
- Changing the **bit depth and sample rate** uses the interface the Windows sound settings
  use themselves. It is not a documented one and could change with a Windows update.
- A few scales are guesses: the equalizer is taken to span -12 to +12 dB, and noise
  reduction's level is shown as the raw number the device reports.
- The UI library is young on Windows. The lists of formats open in place rather than
  floating, and there is no tray icon.
- No licence has been chosen yet.
