# joiplay-plugin-runtime

Research notes and an experimental Ruby-level workaround for runtime compatibility issues in JoiPlay and the RPG Maker Plugin.

**Important:** this is an experimental diagnostic/workaround project, not an official JoiPlay release and not a universal fix. Back up your game folder and saves before testing.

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
