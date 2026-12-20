# game runtime GC preload/postload — Variant B

This is an experimental Ruby-level workaround for the Stock RPG Maker Plugin 1.23.00 runtime.

- `preload.rb` disables automatic Ruby GC before the script pack is decoded and installs a one-shot re-enable path in `Graphics.update`.
- `postload.rb` only records that postload was reached. It deliberately does **not** call `GC.enable`.
- The first `Graphics.update` calls `GC.enable`, then heartbeat logging runs once per 1,800 update calls.

## Problem and rationale

The investigated symptom is a startup failure in one RPG Maker XP game with the unmodified Stock RPG Maker Plugin 1.23.00 native runtime on the tested ARM64 Android device. The previously working baseline was JoiPlay 1.20.580 + Plugin 1.20.70; the newer tested pair was JoiPlay 1.22.001 + Plugin 1.23.00.

Controlled comparison implicated the plugin's native MKXP core rather than a simple JoiPlay launcher-version mismatch: the old/Bridge core launched in the A/B test, while the unmodified Stock core failed. The relevant native library is `libmkxp19.so`.

### Leading mechanism under investigation (not a proven root cause)

The failure occurs around Ruby script-pack loading / allocation. Ruby's conservative GC identifies live Ruby objects by scanning register-save areas and native stack memory for pointer-shaped `VALUE` words.

Static disassembly comparison found a meaningful difference between the working old Bridge core and Stock 1.23.00:

- In the old constructor/GC path, a full temporary Ruby String `VALUE` remains in callee-saved register `x23` across the allocation that can trigger GC; the old GC path preserves and spills that value.
- In Stock, the constructor turns `x23` into a small low-bit tag, and the Stock GC path reuses `x23` before entering the stack-context scan. It therefore does not preserve the same extra copy of the String pointer in those frames.
- Stock depends on the temporary String being visible through another saved stack word. A possible explanation is that the scanner's actual stack window or candidate-marking path does not retain that object in the failing case.

This is the strongest current static explanation for why the old core can survive while Stock fails. It remains a hypothesis: the exact live stack bounds, the relevant saved String VALUE, and its mark bit have not all been observed together in the failing device run. The project does **not** claim that a stack-boundary defect, lost root, or final native root cause has been conclusively proven.

### Variant B's purpose

Variant A turned GC back on from the postload callback and still hit the sensitive startup phase. Variant B was designed as a timing experiment:

1. `preload.rb` disables automatic GC before the script pack is decoded.
2. `postload.rb` confirms it ran but leaves GC disabled.
3. The first `Graphics.update` re-enables GC from inside the running Ruby game loop.
4. Heartbeats count wrapped updates, and the GC counter shows whether collection resumes during continued execution.

The hypothesis is that deferring the first collection past the most sensitive portion of script loading may avoid the startup failure. Variant B is **not** a native patch, a proven fix for the GC root issue, or a recommendation to leave GC disabled. If the failsafe is not installed or the `GC.enable` marker never appears, stop the test rather than continuing a long session.

## Current public script revision

The public copies now use the generic `GameGC` module name and write `game_gc_log.txt`. They no longer log the working directory or exception messages; error records retain the exception class only. The GC disable/re-enable timing and heartbeat sequence are unchanged from the tested Variant B logic.

This privacy-cleaned source revision passes syntax checks with Ruby 3.3.8. It has **not** yet been re-run inside JoiPlay on-device. The recorded 40-minute test was made with the immediately preceding script revision, which used the old internal module/log labels. Treat the current copy as a small source-hardening update awaiting a confirming launch.

## Device status — first Variant B run (2026-12-20)

**Status: initial device test passed (user-reported).**

The user reported that game worked, loaded existing saves, and was then closed manually.

The supplied `game_gc_log.txt` showed:

- 10:03:29 — preload started; `GC.disable` returned `false`.
- 10:04:22 — postload reached; GC intentionally remained disabled.
- 10:04:32 — first `Graphics.update` failsafe called `GC.enable`; it returned `true` (`count_before=0`).
- Heartbeats continued through 27,000 wrapped update calls at 10:09:34, 5 minutes 2 seconds after the failsafe marker.
- The logged GC counter progressed from 1 to 5 during the observed heartbeat period, showing that collection activity resumed.

This is a meaningful positive first test and is better than Variant A's repeatable startup failure. It is **not** proof that the original Stock stack-root bug is fixed or that Variant B is universally stable.

## Android-log cross-check (2026-12-20)

The matching Android capture `Log-2026_12_20_10_09.txt` was retrieved from the user's prior conversation materials. It confirms the end of the Variant B test:

- The two SIGSEGV records in the file are at 09:38:23 and 09:49:09, before Variant B preload at 10:03:29; they are the earlier Variant A failures.
- Variant B's final supplied heartbeat is 10:09:34 (27,000 calls).
- Android records `System.exit called, status: 1` at 10:09:42.867, approximately 9 seconds after the last heartbeat (the heartbeat timestamp is shown only to whole seconds). The user confirmed they closed the game manually.
- The exported `crash` buffer contains no additional SIGSEGV record for the Variant B interval; its two fatal-signal records are the earlier Variant A crashes.
- Scudo status during Variant B is **unknown**: the exported `main` buffer begins at 10:09:42, after the test interval, so this capture cannot tell us whether Scudo OOM messages occurred during 10:03–10:09:42.

The Build ID `fb8a6f28b3199808249975511eaade1cf9876ea3` appears in the two earlier Variant A crash backtraces only. The capture does not print a separate libmkxp19.so Build ID for the Variant B process. The exit line's truncated tag `untime.rpgmaker` is consistent with the tail of the official package name, but it does not prove the full process/package identity or which core was loaded. Do not attach the earlier crash Build ID to Variant B as a confirmed identity.

The user describes the observed run as **4 minutes 28 seconds**, from the first heartbeat at 10:05:06 to the last at 10:09:34. The wider failsafe-to-last-heartbeat interval is 5:02, but that is not the user's stated gameplay/heartbeat duration.

This makes the first Variant B test a positive, corroborated result: the game loaded saves (user-reported), reached 27,000 wrapped update calls, and exited via the manual-close/System.exit path without a native crash recorded in this capture. It still does not prove universal stability or eliminate the underlying Stock stack-root defect.

Next validation remains a longer repeat session with battles and map transitions, preserving the known-good Highfix and all saves.

## Source-level caveat

The first `Graphics.update` is not guaranteed to occur after the native loader has returned. In the inspected MKXP loop, `runRMXPScripts` creates a local Ruby VALUE named `string`, calls `runPostloadScripts`, and then passes that same value into `evalString`. The Ruby script runs synchronously inside `evalString`. If the main loop calls `Graphics.update` before that evaluation returns, the C++ `runRMXPScripts`/`evalString` frames and their local VALUEs are still active beneath the Ruby call stack.

Sources:
- [binding-mri.cpp: script loop and evalString call](https://github.com/joiplay/mkxp/blob/fb5ae916a8cb68a7332ade44a367a8d721e19aa6/binding-mri/binding-mri.cpp#L883-L936)
- [binding-mri.cpp: evalArg and evalString](https://github.com/joiplay/mkxp/blob/fb5ae916a8cb68a7332ade44a367a8d721e19aa6/binding-mri/binding-mri.cpp#L567-L583)

Therefore Variant B shifts the GC trigger deeper into Ruby execution but does not establish that the loader's native frames or the current script VALUE have left the stack. It remains an empirical timing workaround, not a source-proven correction to the native stack-boundary issue.

## Longer on-device session — 2026-12-20

**Status: substantial positive user-reported test; native allocator coverage incomplete.**

The longer Variant B Ruby log contains several separate app starts. The continuous long run is the final one:

- 10:49:45 — preload started.
- 10:50:41 — postload reached; GC intentionally remained disabled.
- 10:50:50 — first `Graphics.update` failsafe re-enabled GC.
- 10:51:09 — first heartbeat, `frames=1800`.
- 11:32:04 — last supplied heartbeat, `frames=135000`, `gc_count=59`.

The first-to-last heartbeat interval is **40 minutes 55 seconds**. The counter reached 135,000 wrapped `Graphics.update` calls (75 heartbeat intervals) and logged 59 GC collections. The user reported completing a training-dummy battle in the castle, travelling between locations with the feather, saving three times to the same slot, and loading the save successfully.

This is meaningful evidence that Variant B can sustain a real gameplay session on the tested device/runtime. It is not a proof that the original native conservative-stack-boundary issue is fixed. The GC counter reports collection count, not the amount of memory reclaimed or allocator headroom.

### Android capture coverage limitation

The matching file `Log-2026_12_20_11_32.txt` was supplied by the user. Its first visible record is at 11:32:38, after the final Ruby heartbeat at 11:32:04. It records SDL/Surface teardown and `System.exit called, status: 1` at 11:32:48, followed by a new runtime process at 11:32:55. The file contains no Scudo, SIGSEGV, SIGABRT, or OOM lines, but **it does not cover the 10:49–11:32 gameplay interval**. Therefore Scudo and native fatal-signal status during the long run remain unknown; absence of those messages in this late capture is not evidence that none occurred during gameplay.

The Android logs identify the tested TECNO KJ6 device/runtime as ARM64. The post-session capture contains an `oat/arm64` runtime path; the earlier same-day crash capture explicitly reports `ABI: 'arm64'`. The 11:32 capture does not show the loaded `libmkxp19.so` Build ID for the long Variant B session, so do not bind this result to a particular native ELF build solely from that file.

**Assessment:** Variant B has now passed a ~41-minute reported gameplay session with battles, travel, save and reload on the user's ARM64 device. Keep it as a promising empirical workaround, not a confirmed native fix or universal stability guarantee. No repeat session is required just to fill the missing Android log interval.

## ABI portability of the Ruby scripts

`preload.rb` and `postload.rb` are ordinary Ruby source. They use Ruby/RGSS-level facilities (`GC.disable`, `GC.enable`, `Graphics.update`, file logging and counters); they contain no JNI calls, native pointers, CPU instructions, compiled extensions, or word-size assumptions.

The inspected RPG Maker Plugin APK packages these Android ABIs:

- `arm64-v8a` — 64-bit ARM / AArch64.
- `armeabi-v7a` — 32-bit ARM / ARMv7.
- `x86_64` — 64-bit x86.

The same Ruby source files can therefore be used with all three packaged ABIs, provided that each runtime exposes the same Ruby/RGSS APIs and runs a compatible Ruby version. The inspected APK does **not** package 32-bit `x86`. Script portability does not imply that Variant B's GC workaround will be equally effective on all ABIs: the native GC/stack behavior is architecture- and build-dependent, and only ARM64 has been exercised in this project so far.

## Log-sharing privacy note

The current public `preload.rb` / `postload.rb` copies write timestamps, GC counters, heartbeat/frame counts and optional heap statistics to `game_gc_log.txt`. They do not write the current working directory, and exception logging records the exception class rather than its message to avoid leaking filesystem paths. Older logs produced by earlier script revisions may still contain a `pwd=` field or exception messages; review them before sharing.

The Android log captures reviewed for this test expose device/build details (TECNO model/build fingerprint, Android version and ABI), package name, app-assigned UID, process/thread IDs, app-install path fragments, memory addresses and register values. These are not authentication credentials, but they disclose device/runtime fingerprinting and internal process details. No password, cookie, session token, IMEI, serial number, email address, or Wi-Fi identifier was found in the inspected captures.

For public collection, prefer asking for the Ruby log first. Before publishing Android logcat files, redact device build fingerprints, app-install path fragments, UIDs, PIDs/TIDs and register/address dumps unless they are specifically needed for diagnosis. Keep ABI, relevant crash signal, stack frames, library Build ID and timestamp when needed. Never promise that an arbitrary unreviewed full log is free of personal data.

