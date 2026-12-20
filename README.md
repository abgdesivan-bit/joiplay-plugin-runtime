# joiplay-plugin-runtime

Research notes and an experimental Ruby-level workaround for runtime compatibility issues in JoiPlay and the RPG Maker Plugin.

**Important:** this is an experimental diagnostic/workaround project, not an official JoiPlay release and not a universal fix. Back up your game folder and saves before testing.

## What problem is this investigating?

On one RPG Maker XP game, the older setup (JoiPlay 1.20.580 + RPG Maker Plugin 1.20.70) was known to launch. With the newer official pair (JoiPlay 1.22.001 + Plugin 1.23.00), the unmodified Stock runtime failed during startup while the game scripts were being loaded. The failure was isolated to the newer plugin's native MKXP core on the tested ARM64 device; this is not evidence that every game or every device fails.

### Leading technical explanation — not yet proven

The investigation focuses on Ruby's garbage collector (GC) and its conservative scan of native stack memory. While the engine allocates/decodes Ruby script strings, a collection may run. Static comparison of the older working Bridge core and the newer Stock core found a register-liveness difference: the older core keeps a full Ruby String VALUE in a saved register across the allocation/GC path, while the Stock core reuses that register for another value. This could leave the Stock collector without the same extra visible reference to a temporary Ruby object.

That is a strong, testable explanation from disassembly, **not a confirmed root cause**. We have not captured the exact live stack interval and the collector's mark decision on the failing device, so the project does not claim that a bad stack boundary or a lost root has been conclusively demonstrated.

### Why Variant B was made

Variant A re-enabled automatic GC from `postload.rb`, too close to the script-loading path where the startup failure was observed. Variant B changes only the timing:

1. `preload.rb` disables automatic Ruby GC before script-pack loading and installs a one-shot `Graphics.update` wrapper.
2. `postload.rb` records that it ran but deliberately leaves GC disabled.
3. The first `Graphics.update` re-enables GC, then periodic heartbeat records show that the game continues running and collections resume.

The intent is to move the first automatic collection away from the sensitive loading phase, **not to disable GC permanently and not to repair the native library**. The failsafe and log markers must be checked; stop testing if GC is not re-enabled.

## Quick Start — test Variant B

### Confirmed test configuration

Variant B was tested in this configuration:

- JoiPlay **1.22.001-patreon**
- RPG Maker Plugin **1.23.00-patreon**
- Android 13, **ARM64 / arm64-v8a**

The longer reported test ran for 40 minutes 55 seconds between the first and last heartbeat, with 59 GC collections. This is positive evidence from one device, not a guarantee of stability on every game, phone, plugin version, or ABI.

**Source revision note:** the public copies use generic `GameGC` identifiers and path-safe logging. Their GC timing/control sequence matches the tested Variant B, but this exact privacy-cleaned revision has only been syntax-checked with Ruby 3.3.8; it has not yet been re-run on-device. The 40-minute device test used the immediately preceding revision.

**Only ARM64 has been tested on-device.** The Ruby files are architecture-neutral source, but ARMv7 and x86_64 behavior has not been verified.

### 1. Download the two Ruby files

- [preload.rb — direct download](https://raw.githubusercontent.com/abgdesivan-bit/joiplay-plugin-runtime/main/reports/gc-preload-postload-variant-b/preload.rb)
- [postload.rb — direct download](https://raw.githubusercontent.com/abgdesivan-bit/joiplay-plugin-runtime/main/reports/gc-preload-postload-variant-b/postload.rb)

### 2. Install them into the game folder

1. Back up the game folder and save files.
2. Use a game installation you are legally entitled to use.
3. Install JoiPlay and the RPG Maker Plugin from their official distribution channels. This project is not an installer or mirror for either app.
4. Copy both Ruby files into the game's root folder, next to `Game.ini`.
5. Launch the game normally through JoiPlay.

The tested Plugin version automatically discovers `preload.rb` and `postload.rb` in the game folder. Other plugin versions may behave differently.

### 3. Confirm that Variant B activated

The scripts create `game_gc_log.txt` in the game's working directory. A successful startup should show these markers in order:

1. `preload start`
2. `GC.disable (preload)`
3. `failsafe installed on Graphics.update`
4. `postload reached; GC intentionally left disabled`
5. `GC.enable (failsafe Graphics.update)`
6. Later `heartbeat` entries

Do not treat reaching the title screen as proof that the workaround activated. Check the log first.

**Stop the test** if the log says `failsafe NOT installed`, or if `GC.enable` never appears. Do not continue a long gameplay session with automatic GC potentially left disabled.

### 4. Share a diagnostic log

For an initial report, share `game_gc_log.txt` and include:

- JoiPlay version;
- RPG Maker Plugin version;
- Android version and ABI;
- whether the game reached its title screen and whether gameplay continued;
- approximate test duration.

Review the log before posting it publicly. Do not post an unredacted full Android logcat dump in a public issue; it may contain device fingerprints, process identifiers, paths, and memory addresses.

## Downloads and distribution

This public project contains Ruby source, documentation, and findings — **not APK mirrors or game data**. Obtain JoiPlay and the RPG Maker Plugin from their official sources, and use your own lawful game installation.

The public repository intentionally excludes proprietary APKs, game assets, saves, private logs, and old binary build artifacts. The original research archive is kept separately and is not mirrored here.

## Technical report

- [Variant B test report](reports/gc-preload-postload-variant-b/README.md)

## License

No license has been added. Public visibility alone does not grant permission to redistribute or modify this project; a license can be selected separately.
