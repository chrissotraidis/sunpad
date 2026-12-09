# Improvement run log

Append-only record for the [improvement plan](IMPROVEMENT-PLAN.md). Add the
newest entry at the bottom. Never edit an old entry; correct it with a new one.

## Entry template

```text
### YYYY-MM-DD task <id>: <title>
Result: done | reverted | skipped | rejected | blocked
Pins: SunPad <sha>, ModernGekko <sha>, RecompCore <sha>, DolRecomp <sha>
Checkpoints: C1 pass/fail (detail); C2 <baseline> -> <candidate>, noise <x>%;
  C3 <device, route, median/worst speedRatio before -> after>; C4 <sizes, times>;
  C5 <who, scenes, verdict>
Evidence: <log or artifact paths outside Git, PR links>
Notes: <what was learned; why kept, reverted or stopped>
Next: <the next task or the question for a human>
```

## Measurements

Record each pin set's noise floor and the pass 2 ranking table here when they
exist.

**2026-10-10, desktop Noki Bay, Mac (provisional).** Pins ModernGekko aa0f3f7,
RecompCore 39b9b98, DolRecomp fa0cf61. Route: warp to Noki Bay episode 1, Mario
idle, limiter off. The Mac was shared with other
jobs (load average 20-200, GPU 25-35% busy before SunPad started), so speed
varied about 20% between identical runs and no noise floor is recorded. Shares
are of the CPU-GPU thread from one 25 s `sample` capture taken before the
benchmark set the idle PC; the A/B runs below set 0x80348814 as iOS does:

| Cost | Share | Notes |
| --- | --- | --- |
| EFB copy readback wait (`StagingTexture::Flush`) | 13.6% | 11 copies per frame, all deferred; counters put the wait at 20-23% of wall time |
| Translated game code | ~60% total | no 16 KiB chunk above 3.5% self time; hottest are GX library chunks |
| Performance query wait (sun flare) | 2.1% | `Metal::PerfQuery::FlushResults` |
| EFB colour peek wait | 1.3% | `FramebufferManager::PeekEFBColor` |
| MMIO write hook (gather pipe) | 1.4% inclusive | below the 3% gate |
| Unmodeled-instruction fallback | 0.2% inclusive | below the 3% gate |
| Guest idle loop (`SelectThread+0x138`) | 8.9% | only without the idle PC; iOS sets it, and the loop exits to the idle skip every 256 cycles |

Upper-bound check for the readback wait: `EFBToTextureEnable = True` (no RAM
writeback) removed the wait but not the time. Medians: writeback on 1.064 and
0.845, off 0.840 and 0.869; later pairs were lost to a load spike. It also adds
a doubled reflection of the central platform in the goop water, so it is not a
usable setting. On this Mac the wait tracks GPU completion latency, and the
thread waits elsewhere when it is removed. Whether it is removable cost on the
iPhone 14 needs the device ranking (task 2.6).

## Ideas

Unmeasured ideas. Promote one to a task card only through the plan's
[candidate intake](IMPROVEMENT-PLAN.md#adding-new-work).

- Metal binary archives for known pipelines (from the performance research).
- Hot-region LLVM objects for measured chunks (from the performance research).
- Per-stage pipeline warmup during loads, from a recorded list of each stage's
  pipelines (research pass 1; sms-pc-port compiles 849 programs over 41 stages
  this way). Needs a first-moments hitch measurement on iPhone first.
- Audio after slow frames: check whether SunPad's audio path replays or drops
  blocks during sustained slowdowns, and whether a queue that grows after an
  underrun helps (research pass 1; see AUDIO_ISSUE.md).
- Heat-wave bypass that does not change code bytes, so it costs no chunk and
  can become its own setting (research pass 1).
- Button prompts that match the connected controller, using custom textures
  with original artwork (research pass 1; needs task 7.1).
- In-app "What's new" when releases resume (research pass 1).

## Entries

### 2026-10-07 plan: created
Result: done
Pins: SunPad c77dd61, ModernGekko 8f49c55, RecompCore da96175, DolRecomp fa0cf61
Checkpoints: documentation only
Evidence: [sms-pc-port review](SMS-PC-PORT-REVIEW.md)
Notes: Symbol map hash matches the extracted main.dol. The pinned DolRecomp
  already inlines the FP-enabled check and has an opt-in direct-call path that
  is off. ModernGekko supports code mods, but SunPad does not set
  mod_directories. Dolphin's GCI folder writes saves in place.
Next: task 1.1 and task 2.1 (independent).

### 2026-10-07 plan: agent entry points
Result: done
Pins: unchanged
Checkpoints: documentation only
Evidence: AGENTS.md, CLAUDE.md, plan "Start here" section
Notes: AGENTS.md now points agents to the plan; CLAUDE.md imports AGENTS.md so
  Claude-based agents get the same instructions. The status table marks what
  each task needs (source only, disc image, or a human). Releases stay paused.
Next: task 1.1 and task 2.1 (independent).

### 2026-10-10 task 2.1: symbol map fetch and verify
Result: done
Pins: SunPad eeaa38d (base), ModernGekko aa0f3f7, RecompCore 39b9b98, DolRecomp fa0cf61
Checkpoints: C1 fixture test (tests/test-profile-tools.sh) pass; real run wrote
  12,903 functions after both hash checks passed
Evidence: scripts/fetch-gmse01-symbols.sh; map in the ignored game build folder
Notes: Refuses a symbols.txt SHA-256 mismatch and a main.dol SHA-1 mismatch
  before writing anything.
Next: task 2.2.

### 2026-10-10 task 2.2: profile symbolizer
Result: done
Pins: as above
Checkpoints: C1 fixture test pass
Evidence: scripts/symbolize-profile.py
Notes: Reads macOS `sample` output, which needs no Instruments export. Module
  symbols are chunk-level (`func_<addr>` covers 16 KiB), so chunks are labelled
  with the game functions they cover and `loop_<addr>` becomes function+offset.
  `--callers SYMBOL` lists the paths into a symbol, which is how the readback
  wait was traced. Exact hottest-function attribution needs guest PCs, which
  sampling cannot see.
Next: tasks 2.4 and 2.5.

### 2026-10-10 tasks 2.3-2.5: warp, perf log, benchmark (partial)
Result: blocked (desktop noise floor; device ranking needs a human session)
Pins: as above
Checkpoints: C1 not run (lockstep); runtime changes are opt-in and default-off.
  Desktop runs above. No device run.
Evidence: ModernGekko aa0f3f7 (warp, perf log), RecompCore 39b9b98 (EFB copy
  counters), scripts/bench-route.sh
Notes: The warp is a runtime env var rather than a mod or launch argument: mod
  hooks restore CPU state after they run, and a one-shot write needs no dispatch
  change. It rewrites TApplication.mNextArea once during the opening movie, so
  the game's own loader enters the area; confirmed by screenshot in Noki Bay with
  no input or save. Boot to gameplay took 105-170 s on the loaded Mac because the
  opening movie plays in full. Only the `noki` route exists; it is an idle route,
  not traversal. Task 2.3 has EFB copy counters only, attributed by sync point
  (draw done, token, interrupt token, frame end); the other breakdown fields
  remain.
Next: (human) one iPhone 14 session: install a build with these pins, launch
  with MODERNGEKKO_DEV_WARP=9,0 MODERNGEKKO_PERF_LOG=10 for 15 minutes, and pull
  the console log, giving the device readback share and its sync point. Then
  re-measure the desktop noise floor on a quiet Mac and add the plaza and
  effects routes.

### 2026-10-11 research pass 1: SMS Launcher and sms-pc-port
Result: done
Pins: SunPad eeaa38d; read SMS Launcher b460678 (v0.1.57), sms-pc-port
  a8669e0, decompilation 967436b
Checkpoints: documentation only
Evidence: [research loop](RESEARCH-LOOP.md), with the inventory and source rules
Notes: SMS Launcher is MIT; sms-pc-port still has no license and still needs
  Rosetta 2 on Apple silicon, so the review's conclusions stand. Players get
  more there on PCs: 60/120 FPS, HD textures, graphics options, save import and
  backups, rumble, camera options. SunPad already has widescreen, render
  scale, an FPS counter, button and touch remapping, and a shareable diagnostic
  report. Saves sit in Library/Application Support, out of reach of Files.
  Promoted 10.1 save import and export, 10.2 iPhone and iPad rumble, 10.3
  invert camera up/down. Added findings to 7.1 and 8.1 and five ideas.
Next: tasks 10.1-10.3 can start now alongside 1.1 and 2.1.

### 2026-10-11 task 10.1: save import and export
Result: in progress (code landed; C5 pending)
Pins: SunPad 48f420a, ModernGekko 8f49c55, RecompCore da96175, DolRecomp fa0cf61
Checkpoints: C1 pass (new save transfer regression with synthetic saves;
  changed iOS sources type-check against the iOS Simulator SDK;
  check-repository.sh); C5 pending
Evidence: this PR
Notes: Rules come from RecompCore's GCMemcardDirectory and GCIFile: Dolphin
  loads every .gci with the current game code, refuses a second save with the
  same maker, game code and internal filename, and requires 64 bytes plus
  8 KiB per block. SunPad's user folder makes the card
  Application Support/SunPad/GC/USA/Card A. Imports are staged and applied in
  startGameIfProvisioned before the core starts, after a full card backup.
  Backups go to Documents/Save Backups (Files-visible), a change from the task
  card, so players can restore them. Apple TV is unchanged.
Next: human C5 on the iPad, following the device session protocol: export the
  current save and compare its hash with the card file; import a Dolphin GMSE01
  .gci, reopen, confirm it loads in game, then save and export again and load
  the export in Dolphin; confirm the backup folder holds the previous save.

### 2026-10-11 task 10.3: invert camera up and down
Result: in progress (code landed; C5 pending)
Pins: SunPad 48f420a, ModernGekko 8f49c55, RecompCore da96175, DolRecomp fa0cf61
Checkpoints: C1 pass (input pipe encoder regression covers vertical inversion
  alone and with the horizontal option, and checks the main stick is
  unchanged; check-repository.sh); C5 pending
Evidence: this PR
Notes: New "Invert C-stick Up/Down" switch in Touch Control Settings, beside
  "Modern C-stick L/R", off by default, saved as SunPadInvertCStickVertical and
  applied in SunPadInputPipeEncoder, so touch and controllers match. It applies
  at once, like the horizontal option. Apple TV has no switch for either axis
  and is unchanged.
Next: human C5 on the iPad: turn the switch on and off with a controller and
  with touch, and confirm only camera up/down reverses.

### 2026-10-11 task 10.2: controller rumble on iPhone and iPad
Result: in progress (code landed; C5 pending)
Pins: SunPad 48f420a (base), ModernGekko 9fec016, RecompCore 8579284, DolRecomp fa0cf61
Checkpoints: C1 pass (controller rumble regression and wiring checks; changed
  iOS sources type-check against the iOS Simulator SDK; RecompCore GCPad.cpp
  type-checks for iOS Simulator and macOS; check-repository.sh); C5 pending
Evidence: chrissotraidis/RecompCore#24, chrissotraidis/ModernGekko#2, this PR
Notes: The game's motor commands reach Pad::Rumble through the standard
  controller device, but SunPad's pipe input has no outputs. RecompCore now
  calls a weakly imported SunPadSetRumble for pad 0 on iOS and iPadOS only,
  as the tvOS lane already does with SunPadTVSetRumble. The app's
  SunPadControllerRumble follows player one from controller reconciliation,
  starts the Core Haptics engine before creating its player, and rebuilds the
  engine after iOS stops or resets it. The emulation thread only reads atomic
  flags. Controls → Controller Rumble is off by default. The Apple TV app keeps
  its own rumble code; adopting the shared class there is a follow-up.
Next: human C5 on the iPad with a haptics controller (DualSense or Xbox):
  turn rumble on, take damage and ground-pound, background and return, and
  turn it off mid-rumble; confirm rumble starts and stops with the game.

### 2026-10-11 tasks 1.1-1.3: save fault test, atomic writes, backup and repair
Result: 1.1 and 1.2 done; 1.3 in progress (desktop save and reload pending)
Pins: ModernGekko fa822d4, RecompCore eaa21f0, DolRecomp fa0cf61
Checkpoints: C1 pass (RecompCore unit suite, 1,037 tests on an arm64 Mac,
  including six new GCMemcardDirectoryTest cases; check-repository.sh)
Evidence: chrissotraidis/RecompCore#25, chrissotraidis/ModernGekko#3, this PR
Notes: The GCI write moved into Memcard::WriteGCIFile with a test-only
  stop_after_blocks option. The fault test stops a second write after each
  block and reloads the folder through GCMemcardDirectory. On the in-place
  write it failed for the right reason (every interrupted write left no save).
  Fix: write <file>.tmp, flush, File::RenameSync over the save. Before the
  rename a complete current save is copied to <file>.bak; at load a short
  .gci with a complete .bak moves to <file>.damaged and is restored, with one
  warning "GCI restored from backup: <name>". A damaged file is never kept as
  the backup, and a leftover .tmp is removed after its save loads. The header
  write is still compiled out (_WRITE_MC_HEADER), so 1.2's header part is
  unchanged. SunPad's save export ignores .bak, .tmp and .damaged files.
Next: 1.3 needs a desktop save and reload with the game; then task 1.4's
  device session (terminate during the flush window, relaunch, confirm the
  save loads), after which known issue 22 can be marked fixed.

### 2026-10-13 issue follow-up: metadata and release-status reconciliation
Result: done (documentation and directory metadata; device gates unchanged)
Pins: SunPad e57ebb5 (base); dependency pins unchanged
Checkpoints: check-repository.sh pass; .recomp.json validates against a locally
  downloaded recomp.board v1 schema; git diff --check pass
Evidence: issue #70; published v0.2.1 package readback; issue #54, #23 and #12
  follow-up comments
Notes: Added public descriptive metadata without a remote schema reference or
  build integration. Corrected stale startup/release wording: v0.2.1 was
  separately approved and published on 4 October; further releases still need
  clearance. The package checksum, ZIP integrity and scene manifest were
  checked; no physical iOS 27 or reporter acceptance is implied.
Next: refresh draft #57 against main and complete available host checks;
  prepare task 2.6's device measurement without claiming a speedup.

### 2026-10-13 task 2.6: iPhone baseline preflight
Result: blocked (device data preservation and human session)
Pins: SunPad a0db9c0 main; installed iPhone app 0.2.0 / build 14
Checkpoints: no new C3 or C5 acceptance
Evidence: private device-query and app-data-copy logs; issue #12 follow-up
Notes: The connected iPhone 14's app version and preferences could be read,
  but complete Documents and Library copies timed out. The partial backup and
  recovered save hash are retained privately; they do not establish a complete
  backup. No app was replaced, reset or uninstalled. The installed version
  predates the current profiling work. The remaining route work in 2.3-2.5,
  a current instrumented app, and a human device session are still needed.
Next: with the iPhone connected and unlocked, complete both app-data copies
  and verify save hashes before any in-place install with the same signing
  identity. Then run the recorded Noki protocol with a person checking
  gameplay/audio and thermal conditions, and finish the plaza/effects routes
  before claiming the full 2.6 ranking. Passes 3-6 remain gated on measurements.

### 2026-10-13 draft #57: refresh the personal iPhone module recipe
Result: in progress (Linux and physical-device acceptance pending)
Pins: SunPad 5a3432d build inputs, then merged a0db9c0 documentation;
  dependency pins unchanged from main
Checkpoints: check-repository.sh pass; clean iOS and tvOS CI pass at 5a3432d;
  PadMint manifest and per-host requirement checks pass
Evidence: SunPad #57; PadMint #152 (merged, all ten CI checks pass)
Notes: Refreshed the draft against current main and limited Xcode/xcrun
  requirements to Mac hosts. A fresh Mac check exposed missing tool setup and
  base-app forwarding in the shared player-check helper; PadMint #152 fixes
  both, with five focused fixtures and 333 passing tests on Apple's Python.
  The private Mac game-build result and exact revision are recorded in #57.
  Docker's daemon was unresponsive during bounded checks, preventing refreshed
  Linux ARM64/x86-64 proof. Historical Linux evidence remains labelled as such.
Next: complete the host-build and safe device gates listed in #57 before
  leaving draft. No new release or performance improvement is claimed.


### 2026-10-13 draft #57: refreshed Mac and Linux host proof
Result: host builds and package checks pass; physical Linux-module check pending
Pins: SunPad 81a66cb; PadMint main 7758cf4; published v0.2.1 base app
Checkpoints: source suite and clean iOS/tvOS CI pass at 81a66cb; fresh Mac
  player-check exits 0 using Apple Python 3.9.6, a fresh source checkout and
  an empty PadMint folder; updated Linux ARM64 and x86-64 builds exit 0
Evidence: #57; private build records, artifact readbacks and host inventories
Notes: The Mac personal IPA has SHA-256
  8eacbf71a403ad2843a85ba85101abab83ca82f4e8910d37fcbdeefca3ffedd0.
  Both Linux hosts produce the identical personal IPA with SHA-256
  0d74389bb27aea7ab654f85d6d28aad30ee4dfe920c6d3e10e6b20c2422a205c.
  Independent ZIP readbacks preserve all 2,797 base-app entries and add exactly
  one arm64 iOS module, minimum OS 16.0; import checks find zero app imports
  and three device C/C++ imports. All 225 generated files match across hosts.
  Linux uses Ubuntu 24.04 containers and LLVM 21.1.8; x86-64 runs under emulation
  on Apple silicon, so timings are not native-host performance results. ARM64
  was interrupted after native preparation to raise module jobs from two to
  six, then rerun with unchanged source/flags; the SDK refresh recompiled its
  module. Preserve the initial exit-130 record, and do not call that rerun an
  uninterrupted empty-cache build. x86-64 completed one uninterrupted build
  with separate native caches. All generated artifacts remain personal-only.
Next: after the maintainer's pending check of the installed Mac-built candidate,
  refresh the verified backup and test a Linux-built module on a physical
  iPhone/iPad before taking #57 out of draft. No new release is authorized.

### 2026-10-13 device preservation and deferred human checks
Result: complete backup and in-place candidate install verified; C3/C5 pending
Pins: published v0.2.1 / build 15 app with the Mac-built #57 module;
  current-source app at 81a66cb built and signed separately, not installed
Checkpoints: independently verified every regular file in Documents/Library;
  strict signature verification; post-install save/preferences hashes match;
  post-launch save hash matches; additional offline backup readback passes
Evidence: private USB inventory, per-file hashes, install and startup records
Notes: CoreDevice copies kept timing out. USB AFC/House Arrest recovered and
  verified 423 regular files (2,866,715,917 bytes). A recursive copy exited
  successfully after stopping at the runtime pipe; independent traversal
  caught the omission. Only that confirmed nonpersistent FIFO was excluded.
  The candidate was installed without uninstall/reset, using the existing
  signing identity and application entitlements. Its opening scene rendered.
  QuickTime's preview caused an audio interruption; after closing the preview
  and relaunching, short startup logs showed normal speed and no interruption.
  This is not hands-on sound/gameplay or a controlled Noki measurement. The
  maintainer deferred the save/controls/audio check. The installed candidate
  remains unchanged; the newer app for save/controller/profile work is staged.
Next: maintainer checks that the installed candidate loads the existing save
  and that movement, camera and sound work normally. Then refresh the backup
  before the current-source install and the 1.4/10.1-10.3 human checks. Complete
  the Noki/plaza/effects routes before the 2.6 ranking; passes 3-6 remain gated.

### 2026-10-13 task 1.3 preflight: packaged Mac resource lookup
Result: startup resource defect fixed; actual save and reload still pending
Pins: SunPad 4b953bd build inputs; ModernGekko e29496f; RecompCore 7240549;
  DolRecomp fa0cf61; tvOS lane unchanged
Checkpoints: C1 pass (source suite; real Common-library CLI and app-bundle
  lookup tests, with the bundle case failing before the fix; a symlink case
  also exposed and guards a path-resolution error. All three tests pass;
  relocated paths with spaces also pass); clean Mac app build pass;
  strict deep signature, portable linkage and macOS 14 load-command checks pass
Evidence: RecompCore #35, ModernGekko #4, SunPad #72; private build/startup logs
Notes: Local macOS builds looked for Sys at the app root while SunPad packages
  it beside the executable. The fork fix resolves the actual executable path
  on desktop macOS only, resolving symlinks before locating Sys. A clean SDK 27 package build also exposed the missing
  HAVE_PIPE2=OFF flag already used by preparation/mobile scripts; the packager
  now uses the same flag and an empty-directory rebuild succeeds. The packaged
  runner reports Contents/MacOS/Sys, loads the module without the missing-font
  error and shuts down normally. A copied save is unchanged. The initial
  private game probe reached the title/attract demo after a temporary resource
  workaround, but synthetic keyboard input did not establish save/reload
  acceptance. The later packaged-runner proof is log-based, not visual or
  gameplay acceptance. The installed iPhone candidate was not replaced.
Next: complete clean iOS/tvOS CI for this PR; with a person, perform the actual
  desktop save/reload check before marking 1.3 done, then the backed-up device
  session for 1.4. No new release or performance claim.

### 2026-10-13 draft #57: independent recipe review
Result: build boundaries rechecked; stale recipe note corrected
Pins: SunPad 50306de before the notes-only correction; build inputs unchanged
Checkpoints: current PadMint manifest validation and three-host command
  expansion pass, including paths with spaces; invalid jobs fail before tools
Evidence: #57; source review of the module script and metadata consumers
Notes: The recipe's descriptive note still named the superseded device build
  and packaging scripts. It now describes the module build and PadMint insertion
  that the recipe actually runs. The metadata remains descriptive JSON with
  no build or workflow consumer. This does not audit the external directory's
  service or establish device acceptance.
Next: retain the draft until the deferred candidate verdict and physical
  Linux-module check. The installed iPhone candidate remains unchanged.

### 2026-10-13 tasks 2.4-2.5: reject stalled and incomplete host probes
Result: two reproduced tooling defects fixed; measurement tasks remain open
Pins: SunPad main 1f2bc05 plus these script changes; runtime pins unchanged
Checkpoints: eight synthetic pipe/process regressions pass on Apple's Python
  3.9; bootstrap --sources-only and the complete source suite pass
Evidence: controller FIFO tests and benchmark runner fixtures in tests/
Notes: An existing FIFO without a reader previously blocked beyond the input
  tool's timeout. Connection now uses a nonblocking open and a bounded retry;
  connected command writes retain their existing behavior. A runner exiting
  during settling or after its first measurement previously could produce a
  successful benchmark row. The benchmark now rejects either early exit and
  records the exit status. Both failure cases were reproduced before fixing
  them. All fixtures use synthetic inputs; no game or device data is involved.
Next: complete the frame breakdown and timing fields, then the three repeated
  traversal routes. These tooling checks are not gameplay or speedup evidence;
  the maintainer's deferred iPhone candidate check remains the device gate.

### 2026-10-13 task 10.1: preserve saves when import cannot finish
Result: failed replacement preserves the active save; hands-on checks pending
Pins: SunPad main 1f2bc05 plus the app/helper changes; runtime pins unchanged
Checkpoints: synthetic filesystem-failure regressions and source suite pass;
  clean Apple CI remains required before merge
Evidence: SunPadSaveTransferTests; independent review of startup and retry paths
Notes: Import previously deleted matching saves before the final file move.
  An injected move failure reproduced the missing active save, although its
  dated backup survived. Import now completes the backup and atomically writes
  the replacement before deleting alternate copies. Enumeration, backup and
  commit failures preserve the original; mixed-case destination names are kept
  safely. Cleanup failures keep the import pending, and startup now waits for
  successful completion before opening the runtime. Otherwise, playing after
  such a failure could let the next retry replace newer progress. Pending-file
  removal errors are also reported. Tests use synthetic saves only.
Next: keep the installed iPhone candidate for the maintainer's deferred basic
  check. Before the later import/export session, refresh its backup and build
  the test app from current main; the previously staged app predates this fix.
  Confirm import, in-game save, export and reload on device before completing
  10.1. No new release or physical power-loss acceptance is claimed.

### 2026-10-13 task 10.1: refreshed internal device app
Result: app built and signed; staged only, installed candidate unchanged
Pins: SunPad 0373950 app source; unchanged runtime pins and personal module
Checkpoints: incremental device core build and fresh Release app build pass;
  strict deep signature and existing entitlement match pass
Evidence: private build logs, app/module hashes and staged-artifact record
Notes: The refreshed app contains the import failure guard. The device runtime
  reused the retained cache; this is not an empty-cache runtime build. The
  existing personal module is unchanged. No device launch or gameplay claim.
Next: after the deferred basic candidate check, refresh the device backup before
  any in-place install of this staged app and the save/controller checks.

### 2026-10-13 task 1.3: normal desktop save and cold reload
Result: done; device termination test remains task 1.4
Pins: SunPad Mac package inputs 4b953bd; ModernGekko e29496f,
  RecompCore 7240549; same save implementation and six passing durability tests
Checkpoints: copied file A loaded into Delfino Plaza; in-game Save reported
  completion; normal process shutdown, fresh launch and file A reload passed
Evidence: private save-complete/reloaded-plaza screenshots, runtime logs,
  process identities and before/after SHA-256 manifests; independent readback
Notes: The supported controller pipe resolved the earlier synthetic-keyboard
  blocker. The new save stayed byte-identical through shutdown and reload;
  movement and pause responded after loading. A last-good backup was present;
  two writes occurred, so it contains the preceding write rather than the
  pre-session save. No repair event occurred in this normal session; recovery
  behavior remains covered by the existing tests. Only a private copied user
  directory changed, and both test processes were stopped. The installed
  iPhone candidate and original save were untouched. This is neither a device
  termination test nor a controlled performance or audio verdict.
Next: collect the deferred iPhone candidate verdict, refresh its backup, then
  run task 1.4 and the staged app's save/controller checks with the maintainer.

### 2026-10-25 draft #78: Windows source steps and a Windows ARM64 end-to-end build
Result: Windows ARM64 host build and package checks pass; device check pending
Pins: SunPad 6069976 build inputs (VM test commit 08d90c7 only marked the
  Windows hosts runnable); ModernGekko e29496f; RecompCore 7240549; DolRecomp
  fa0cf61; PadMint main a723ae0 (0.5.13); published v0.2.2 / build 16 base app
Checkpoints: source suite and tests/test_windows_build.py pass; hosted
  windows-route (x64), iOS, tvOS and safety CI pass on #78; PadMint build on
  Windows 11 ARM64 exits 0 with record status completed and gate PASS
Evidence: #78; private VM build record, backend logs, hash manifests and IPA
  readbacks outside Git
Notes: Parallels Windows 11 ARM64 VM (8 vCPU, 16 GB), Visual Studio Build
  Tools 2022 17.14 (native ARM64 MSVC), native ARM64 Python 3.13, checkout on a
  local NTFS disk. A first attempt on the Mac share stopped at CMake's compiler
  check: Python resolves a mapped drive to a \\Mac\Home path, and the link
  step's cmd.exe cannot use it as its working folder; players' local disks are
  unaffected, and the guide asks for a local drive. Desktop tools took about 15
  minutes; the iPhone module (225 compiles plus the ThinLTO link) about 56.
  The personal IPA has SHA-256
  b3ed3719ef57129aa807d6f2e15c11af40ee24cf5cfe279116a65513d38ef96a. An
  independent readback keeps all 2,797 base-app entries byte-identical and adds
  only Payload/SunPad.app/gGMSE01_recomp.dylib: arm64 iOS, minimum 16.0,
  libSystem only, three device imports and no app imports. Windows' dolrecomp
  wrote CRLF text; the builder now writes LF, after which all 225 generated
  files match a same-revision Mac build byte for byte. The modules still differ
  because PadMint's lock gives Macs LLVM 22.1.8 and Windows/Linux 21.1.8, with
  identical flags and SDK contents. Reruns kept the first run's toolchain path
  in CMake's cache on every host; both module scripts now start the folder
  fresh only when the toolchain path changes. windows-x86_64 stays planned: CI
  builds its desktop tools and passes the module probe, but no x64 build from a
  disc is recorded. All generated files and the IPA remain personal-only.
Next: install the Windows-built IPA on a physical iPhone/iPad with a verified
  backup and check startup, save load, controls and sound before leaving draft;
  record an x64 Windows build before marking windows-x86_64 experimental.

### 2026-10-26 draft #78: x64 module proof and durable Windows generation
Result: x64 tools, translation, module and package pass under ARM emulation;
  windows-x86_64 is experimental in this source draft
Pins: unchanged runtime/dependency lock from v0.2.2; SunPad c326b84 final
  generation fix; PadMint d23c7e1 import/package checks; published v0.2.2 base
Checkpoints: all hosted native x64, iOS, tvOS and safety checks pass on c326b84;
  14 local builder tests and seven bundled-Windows generation tests pass;
  source archive gate passes; full private x64 module and independent IPA readback pass
Evidence: private original-disc extraction, MSVC/LLVM PE-machine checks, generation
  ledgers, failed/repaired build logs and independent Mach-O/ZIP readback retained
Notes: A real long-path failure came from an unused desktop DLL configuration.
  Windows now invokes the same pinned DolRecomp translation directly, validates
  complete input/output digests and preserves old output on failure or replacement.
  Future enabled default DOL patches require review. Developer DOLRECOMP switches
  are filtered only in the translation child process. The final c326b84 generator
  produces all 225 prepared files byte-identically with conflicting switches set.
  Compilation used the preceding direct-generation candidate over 97648a3, with
  those identical generated bytes; its active inputs were not rewritten.
  This was a bundled-x64-Python backend proof with warm managed tools in an ARM64
  Windows VM, not a fresh normal player run. The private harness selected AMD64
  and executed CMake runtime probes; diagnostic mode preserved temporary files
  after a cleanup failure without guessing answers or changing system settings.
  The module has StaticRecomp ABI 3, CPU ABI 3, CPUState size 3528, game GMSE01
  and entry 0x8000522c, matching the prior Mac module. It targets iOS 16 and imports
  only ldexp, ldexpf and dyld_stub_binder. CRC/readback preserves all 2,797 base
  entries plus one stripped game module. Personal IPA SHA-256:
  78301d938ad2c62c3e117b54ffd909740eaf8135c0c8863d7a8d7adf646d8020.
Next: native x64 private-player validation and physical-device startup, gameplay,
  audio and save checks remain open. No binary publication or release occurred.

### 2026-10-26 draft #78: preserve Unicode Windows build paths
Result: public native generator and Python boundary checks pass; private outputs preserved

The existing builder corrupted Unicode TEMP values through ANSI `cmd set`,
decoded Git's UTF-8 metadata paths with the local code page, and could fail while
printing a Unicode command before launching it. Explicit encodings fix these
boundaries. A small project-specific CMake hook adds DolRecomp's UTF-8 manifest
without patching its source or changing dependency pins and Mac scripts. A
private hidden UTF-8 console for host CMake commands also prevents MSVC from
storing corrupted Unicode header paths in Ninja; the parent console is unchanged.

The exact pinned x64 generator, run under Windows ARM64 emulation, reproduced
identical public fixture output in Unicode folders. Manifest readback retained
`asInvoker`, and an unchanged repeat performed no build. The actual nested
ModernGekko generator target passed separately. The prepared-source repository
suite passed, as did the bundled-Python encoding/cache tests with UTF-8 mode
disabled. No private module was rebuilt or uploaded, and no device test occurred.

Next: review the source follow-up and native hosted checks; keep the existing
private hardware, gameplay/audio/save and authorized-release gates.

### 2026-11-10 #57 and #78 on SunPad 0.2.3: Mac Xcode route kept, released PadMint builds on Windows ARM64
Result: Mac player check and a released-PadMint Windows ARM64 build pass; device check pending
Pins: #57 065f76c and #78 4b7c2d7, both merging main 774de79 (0.2.3 / build 17);
  PadMint 0.6.3; published v0.2.3 base app
Checkpoints: iOS, tvOS, safety and windows-route CI pass on both; 19 Windows
  builder tests pass; PadMint's scripts/player-check.sh passes on the Mac with
  the #57 checkout and the published app (Apple Python 3.9.6, empty folder, 4,576 s)
Notes: The recipe moves to schema 2. On a Mac it keeps 0.2.3's Xcode steps
  (ios-build-core-device.sh, then package-ios.sh), so Mac output is unchanged
  and Macs download no LLVM. ios_module and the open-source SDK module steps run
  only on Windows and Linux, as in BlueWake 0.11.0. The xxHash fix in d1e14cb
  touches only the Xcode core build; the module template uses no xxHash and the
  Windows desktop tools already build bundled libraries (USE_SYSTEM_LIBS=OFF).
  On Windows 11 ARM64 (Parallels, 8 vCPU, 16 GB), PadMint 0.6.3's release ZIP
  with its bundled Python 3.13.15 (host windows-arm64), a fresh PadMint folder,
  a clean clone and a local NTFS disk built the personal IPA: tools 1,591 s,
  build 8,556 s at 2 jobs. Record completed, publication gate PASS. Readback
  keeps 2,796 of 2,797 base entries byte-identical; Info.plist changes only the
  padmint-sunpad URL type; the one added entry is gGMSE01_recomp.dylib (arm64,
  iOS 16, libSystem only, imports ldexp, ldexpf and dyld_stub_binder). Personal
  IPA SHA-256 409ae0e9d098237c859b4fd02868fb1b4e17b4b32240d1ce17fa737e1415720b,
  kept private outside Git.
Next: install the Windows-built IPA on an iPad after a verified save backup and
  check startup, gameplay, sound and a save reload before leaving draft.

### 2026-11-23 decompilation engine plan: E0, E2 Simulator bring-up and E2.5
Result: plan approved; fork pinned; the engine plays Delfino Plaza embedded in an
  iOS Simulator app; fork captures identical to upstream; device probe pending
Pins: SunPad 72c101a base; sms-pc-port fork b3ddbc3 on upstream 20abb7e
  (decomp 967436b, sdk 67322b0); MoltenVK 1.4.2 (SHA-256 562a15a2...7276);
  Homebrew LLVM 22.1.8; Xcode 27.2
Checkpoints: check-repository.sh passes; dependency lock verified; fork's
  macOS arm64 build matches upstream 20abb7e in every captured field of the
  title and plaza runs with OpenGL and with Vulkan (compare.py --against)
Notes: -DSMS_EMBED=ON builds libsms_embed.dylib (13.9 MB, iOS Simulator,
  minimum iOS 16) exporting only the seven sms_embed_* calls and importing
  libSystem, libc++ and CoreFoundation. The harness (scripts/engine-harness)
  owns a CAMetalLayer, links MoltenVK statically and pulls 32 kHz audio
  through RemoteIO. With the regress plaza input (SMS_AUTOPRESS, SMS_WARP=1,0,1,
  30 FPS) it reached gameplay in Delfino Plaza with HUD, shadows, NPCs and the
  FLUDD gauge. MoltenVK on the Simulator GPU rejects base-vertex draws, so the
  fork rebinds vertex buffers there. The memory probe passes on the iOS 27.0
  and tvOS 26.5 Simulators: MEM1 maps at 0x10000000000 and 0x7000000000, and a
  16 MiB dylib loads inside the low window. A Release (-O3) engine build lost
  a game symbol at link; the upstream RelWithDebInfo (-O2) flags are used.
Next: unlock the iPhone 14 for the probe (installed as com.sunpad.engineprobe),
  then set the device bases (E2.1) and build the device engine; E1.3 license
  inventory; E3.1 SunPadEngineHost in the app.

### 2026-11-23 decompilation engine: SunPad Next in the iOS Simulator
Result: SunPad's app shell runs the decompiled engine in the iOS Simulator,
  from its own boot path through the title into Delfino Plaza
Pins: sms-pc-port fork (sunpad branch, see the lock); MoltenVK 1.4.2
Checkpoints: tests/test-engine-bridge.sh passes for every settings row and the
  input conversion; xcodebuild builds the SunPadNext target for the Simulator
  with SUNPAD_EMBED_ENGINE=YES; check-repository.sh passes
Notes: SunPadNext (com.sunpad.SunPad.next, shown as "SunPad Next") builds the
  same app sources with apple/ios/SunPadEngineHost.mm in place of
  SunPadCoreHost.mm and MoltenVK in place of libSunPadCore.a. The host loads
  libsms_embed.dylib from Frameworks, sets the engine's SMS_* variables from
  SunPad's settings (apple/shared/SunPadEngineBridge.mm), plays the engine's
  32 kHz audio through RemoteIO, sends rumble to SunPadControllerRumble, pauses
  the engine with the GPU idle around the background and audio interruptions,
  and writes the engine log beside SunPad's log as Engine.log. Import keeps
  the SHA-256 check and skips extraction. The engine runs once per process, so
  a reimport asks the player to reopen SunPad. The game view's drawable was
  844x390 in this run, so the game drew at points instead of pixels; E4.3
  covers it. The memory probe has still not run on the iPhone 14 (locked).
Next: probe on the iPhone 14, then the device engine build and SunPad Next
  on the device; E3.5 save migration; E3.7 packaging.

### 2026-11-23 decompilation engine: saves, packaging, Mac, tvOS builds and lifecycle
Result: everything up to device acceptance works in the Simulator and on this
  Mac; the iPhone 14 has the probe, SunPad Next, the disc image and a copy of
  its SunPad save installed, and is waiting for an unlocked session
Checkpoints: check-repository.sh passes with tests/test-engine-saves.sh and
  the extended diagnostics test; scripts/package-ios-next.sh audits pass for
  the shell and the personal IPA; the shell passes release_gate.py (0
  address-named functions); the engine builds for the iOS and tvOS Simulators
  and devices
Notes: SunPadEngineSaves converts between Dolphin GCI files and the engine's
  card, keeping each migrated GCI entry so saves go back byte for byte. A real
  progressed save (SHA-256 e7f31b78...) migrated in the Simulator and showed
  its Shine at file select, with the Dolphin copy unchanged. Problem reports
  now include the engine log. Device engine builds put game memory at
  0x7000000000 (SMS_GAME_HI); tvOS builds leave out the crash symbolizer's
  process and the alternate signal stack. SunPad Next for Mac
  (scripts/package-macos-next.sh) played the plaza route at 34.9 ms per frame
  with 27.5 ms idle; the test's Engine folder was moved out of the Mac's
  SunPad data afterwards. scripts/run-engine-route.sh measured the plaza at
  33.4 ms per frame (30 FPS) in the iOS Simulator. Fifty background cycles in
  the Simulator paused and resumed the engine 51 times in one process with
  the card unchanged; a background during a save or a stage load was not
  separately forced.
Next: unlock the iPhone 14. Then: the probe (E1.1), SunPad Next's first launch
  with the migrated save (E3.5 device), routes and hands-on play (E3.8, E4.2).
### 2026-11-23 decompilation engine: SunPad parity pass
Result: SunPad Next shows the game and its menu as SunPad does, and the new
  build is installed on the iPhone 14 beside SunPad, waiting for a hands-on
  session
Checkpoints: tests/test-engine-bridge.sh passes with the new rows; the engine
  builds for the iOS Simulator and devices; SunPadNext builds for both; in the
  iOS Simulator the logos and opening movie show no skip prompt, the plaza's
  pause menu is CONTINUE and SAVE only with Y doing nothing, and Fill Screen
  fills the screen with the 16:9 picture
Notes: a fork patch (decomp-patches/zzzzzzzzzzz-embed-01-retail-ui.patch) and
  src/pause_quit.cpp add SMS_RETAIL_UI, which leaves out the pause menu's save
  state and settings hints, its settings menu on Y, QUIT GAME and the "(A)
  Skip" prompt. SunPad also turns off the pause tracker, the radar and co-op.
  The host now sets the engine's variables before it loads the library: co-op
  reads SMS_COOP in an initializer and had stayed on. Aspect modes follow
  SunPad's: 16:9 widens the camera, Fill Screen stretches that 16:9 picture,
  and both leave out the heat-wave shimmer. Reduced CPU Clock is hidden in
  SunPad Next, and the 60 FPS item and the supported-mode messages describe
  the engine. The game view keeps SunPad's drawable at the screen's size in
  points, so the 844x390 drawable noted earlier is the same as SunPad's.
Next: the hands-on check in DECOMP-ENGINE-PLAN.md (E3.8) on the iPhone 14,
  with the memory probe (E1.1) and routes (E4.1) in the same session.
### 2026-11-23 decompilation engine: SunPad Next on the iPad Pro
Result: SunPad Next runs on the iPad Pro (12.9-inch, 6th generation, M2,
  iPadOS 27.2.1), installed beside SunPad 0.3.3, which is unchanged
Checkpoints: the Release build signed for development installs and launches;
  Delfino Plaza plays at 33.4 ms per frame (30 FPS) with about 26 ms of each
  frame idle at 865 draws per frame, render scale 2; 450 MiB resident;
  thermal state nominal; the pause menu is CONTINUE and SAVE only, as in
  SunPad; the iPad's save migrated on first launch and the engine card's data
  matches the GCI byte for byte; the restored SunPad preferences gave
  SunPad Next the iPad's touch layout and settings
Notes: the iPad's SunPad save, config and preferences were copied to the Mac
  first (scratch backup). The disc image came from the maintainer's verified
  copy (SHA-256 67cec163...). MEM1 mapped at 0x7080000000, so the device base
  needs no entitlement on this iPad. The first stage load compiled 171 Vulkan
  pipelines (one 2.9 s frame); the pipeline cache keeps them for later runs.
  QuickTime's screen mirroring takes the audio route, which iOS reports as an
  audio interruption with no end, so the engine pauses until the app returns
  to the foreground. SunPad's current engine behaves the same. The scripted
  plaza route assumes an empty file select; with a save on file A it
  reached the Options explanation, so the check used SMS_WARP_DIRECT.
Next: hands-on touch and controller play on the iPad (E3.8); the iPhone 14
  when it is unlocked.
### 2026-11-23 decompilation engine: menu and stutter logging
Result: SunPad Next has a reorganized three-dot menu and logs stutters; the
  0.3.x menu is unchanged
Checkpoints: the overlay compiles for both engines with -Wall; the 0.3.x menu
  code is byte-identical to before (the diff only adds the engine's menu),
  and tests/test-experimental-*-config.sh pass; tests/test-engine-bridge.sh
  passes with the logging variables
Notes: the maintainer played SunPad Next on the iPad Pro with an Xbox
  controller and reported it runs better than SunPad, with stutter at first
  loads and when new parts of an area appear. The ten-second performance lines
  held 30 FPS throughout, at 2x and at 4x, so the stutters are single frames.
  The earlier plaza run points at pipeline creation: MoltenVK 1.4.2 offers no
  VK_EXT_graphics_pipeline_library, so glvk builds each new pipeline whole at
  its first draw (171 pipelines and 16.9 ms of each frame on average over the
  first 300 frames of Delfino Plaza). SunPad Next now passes SMS_GX_HITCH_MS=50
  and SMS_GX_STATS=300, so Engine.log names each slow frame and what it spent.
  The installed app has no Dolphin code: its binary and engine library have no
  Dolphin or ModernGekko symbols.
Next: install on the iPad when the maintainer's session ends, collect the
  stutter log from real play, then E4.3 pipeline warm-up.
### 2026-11-23 decompilation engine: iPhone 14 and first-visit stutter
Result: SunPad Next runs on the iPhone 14, and a new area no longer stutters
  while its pipelines are made; both devices have the build (engine bd9936f)
Checkpoints: the memory probe passes on the iPhone 14 (base 0x7000000000
  exact, task limit 0x7180000000); on the iPhone, Delfino Plaza and Bianco
  Hills play at 33.4 ms per frame with about 850 to 900 draws per frame at 1x;
  Bianco Hills from a cold cache made 164 pipelines in the background with no
  frame over 50 ms in play (slowest 37 ms), and draws left out only in its
  first seconds; the scene was complete afterwards (QuickTime screenshot);
  the plaza with a warm cache had no frame over 45 ms in play
Notes: the cold iPhone run before the change showed the cause: MoltenVK has
  no pipeline libraries, so glvk made each new pipeline whole at its first
  draw, a Metal compile of 80 to 150 ms on the A15 (218 in the plaza's first
  seconds, single frames over a second, 2 FPS in one ten-second sample). With
  a warm cache the same pipelines took about 0.3 ms each. The fork's
  SMS_VK_ASYNC_PIPELINES keeps those at the draw and makes only pipelines the
  device has not made before on background threads, listing them by hash
  beside the pipeline cache and forgetting the list with the cache. SunPad
  sets it. The same cold run had 95 s of black: SMS_RETAIL_UI had also turned
  off SMS_SKIP_INTRO, so the opening movie played under the warp's black
  screen. The retail patch now leaves out only the prompt and the A skip.
  Each test launch ended the session open on the phone; the slow run the
  maintainer saw was the first cold launch.
Next: the maintainer's hands-on pass on both devices (menu, pop-in on a first
  visit, saves); then PadMint (E6).
### 2026-11-28 SunPad 0.4.0 release loop
Cards, in the order done ([FINALIZE-NEW-ENGINE.md](FINALIZE-NEW-ENGINE.md)):
- S0: worktree, fork and lock clean at bd9936f. Backups of the iPad's
  SunPad 0.3.3 save, config and preferences and its SunPad Next card in
  ~/.codex/scratch/backup-2026-11-28-ipad with SHA256SUMS. The iPhone 14 was
  unavailable to the Mac, so its card is not backed up yet.
- A1: passed in the iOS Simulator on a scratch card (SMS_SAVE_DIR): a new file
  saved from the Delfino Plaza pause menu ("Save? Yes"), the card's .dat
  changed, a relaunch showed file A with one Shine where it had shown New, a
  load left the card unchanged, and the card went to a GCI and back with the
  .dat byte-identical. Not checked on a device: the iPad stopped at iOS's
  "Unable to Verify App" (it needs internet to recheck the developer
  certificate), and the iPhone was unavailable. The device save check moves in
  front of D2.
- R1: docs/LEGACY-ENGINE.md, with the legacy recipe, catalog entry, lock and
  .gitmodules copied verbatim into docs/legacy/.
- R2: tag legacy-engine-final (annotated) and branch legacy-engine on 72c101a.
- B1: the SunPadNext target became SunPad (com.sunpad.SunPad, SunPad, 0.4.0
  build 22). Device and Simulator builds pass, and the Simulator played the
  plaza route at 33.4 ms per frame under the new identity.
- B2: not done. The iPad reaches the Mac but iOS cannot verify the developer
  certificate without internet, so the app waits behind "Unable to Verify App".
  B2 moves in front of D2 with the device save check.
- B3: removed in separate commits (44a305e Apple TV, f2cc059 app code via
  unifdef, d40ec83 scripts and tests, 9ead6ca gitlinks, lock and patches,
  d7251ea CI, dd0c46f renames). check-repository.sh passed after each. Links
  in documents to removed files now point at legacy-engine-final.
- B4: audit-ios-package.sh audits the engine layout and package-ios.sh runs
  it. The audit caught build paths in the engine (assertion file names and the
  debug map); build-engine.sh now maps them and strips the debug map. The
  published app and a player copy (published app plus the device engine) pass.
- C1: padmint.json is an upstream-engine recipe with the disc chosen in the
  app, Mac only, Homebrew LLVM as a player tool. PadMint check-manifest passes.
- C2: PadMint branch codex/sunpad-0.4.0-engine (328c5e8), PR padmint#299:
  catalog entry for the new engine (iOS on Apple silicon Macs, the disc
  imported in the app, brew install cmake ninja llvm) and the COMPATIBILITY
  row. 0e4b696 drops ios_hosts, so Windows and Linux show SunPad under "Needs
  Apple Silicon Mac" like other Mac-only games: with an explicit host list the
  page had switched its headings, which failed test_later. audit-catalog
  --recipe and all 539 tests pass on Apple's Python.
- C3: player-check.sh from the C2 branch, Apple's Python 3.9 and an empty
  PadMint folder. Run 1 stopped at packaging: the recipe bootstraps without
  MoltenVK, which package-ios.sh wanted for its license. package-ios.sh now
  reuses the license the published app carries (4f6f98b). Run 2 failed the
  audit's MoltenVK check: nm piped into grep -q under pipefail fails when grep
  stops early (CI showed the same, "IO failure on output stream: Broken pipe").
  The audit reads each tool's output whole first (5de8a54). Run 3 passed at
  5de8a54 and built a personal IPA (SHA-256 9c07c42f...6229).
- D1: README and every current document rewritten for the new engine
  (9553186), RELEASE-0.4.0.md written, legacy-era documents given a dated
  history note with their links to rewritten pages moved to
  legacy-engine-final. config/dependency-migration.json removed (c376fd7) and
  app comments updated (5b831a5). check-repository.sh passes, and every local
  link and anchor resolves.
- B2 (part): the signed 0.4.0 Release build (engine bd9936f) installed over
  SunPad 0.3.3 on the iPad after a fresh backup
  (~/.codex/scratch/backup-2026-11-28-ipad-b2, save identical to S0). First
  launch created Engine/card-a: its .dat and direntry match the 0.3.3 GCI byte
  for byte, and the Dolphin card's hashes are unchanged. The app booted to the
  engine, then paused behind iOS's "Unable to Verify App": the iPad's VPN
  keeps it from checking the developer certificate. Not checked yet: loading
  the save in game, settings and Remove Stored Game Data.
- The published app built from 9553186 passes its audit and release_gate.py
  (0 address-named functions).
- A3 (Simulator part): every area from a new game in the iOS Simulator
  (SMS_WARP=0..9,0 with SMS_WARP_DIRECT=1, a scratch card, 55 s each): the
  Airstrip, Delfino Plaza, Bianco Hills, Ricco Harbor, Gelato Beach, Pinna
  Park, Sirena Beach, the Delfino Hotel, Pianta Village and Noki Bay load and
  draw correctly with no fault (screenshots in ~/.codex/scratch/a3-sim). All
  hold 33.4 ms per frame except Sirena Beach: 47 to 69 ms, up to 122 render
  passes per frame, the game waiting up to 365 ms on the renderer thread.
  Sirena Beach is on every playthrough's path, so it is measured on a device
  before D2. The engine's Mac build (scratch card, settings and cache) held
  33.4 ms in the same scene on the M3 Max with 105 to 118 render passes and
  0.08 ms of GPU wait per frame, which points at the Simulator's graphics path.
  The iPhone 14 is still unavailable for the device part.
- C3 again: player-check.sh from PadMint 0e4b696 passed at 0439e8f, the commit
  to merge apart from these notes. Its personal IPA (SHA-256 6d80fd2c...8f14)
  is kept for the device check.
- B2: passed on the iPad once it could verify the developer again (19:22).
  File select showed the migrated files (1 and 94 Shines), and the 94-Shine
  file loaded into Delfino Plaza at 30 FPS (94 Shines, 59 blue coins, 24
  lives) with the iPad's touch layout and its 2x setting. The engine card and
  the Dolphin card kept their hashes. Remove Stored Game Data wasn't tapped,
  to keep the iPad's game data: GameData holds the image and the 0.3.x
  extracted tree (415 files under GameData/GMSE01), and the action deletes the
  whole GameData folder (gameOverlayRequestsGameDataRemoval).
- A1 on the iPad: on a scratch card in tmp (SMS_SAVE_DIR), a new file warped to
  Delfino Plaza, saved from the pause menu (CONTINUE, SAVE, "Saving file...",
  devicectl screenshots), the card's .dat changed, and a relaunch showed file A
  with 1 Shine where the card had shown New. The reload left the scratch card
  unchanged, and the player's card kept its hash.
- A3 on the iPad: Sirena Beach (SMS_WARP=6,0, scratch card) held 33.4 ms per
  frame at 2x with 110 to 119 render passes and a nominal thermal state, so
  the Simulator's 47 to 69 ms was the Simulator. The other areas ran only in
  the Simulator and, for the plaza and Bianco Hills, on both devices on 23
  November. The iPhone 14 stayed unavailable all day.
- D2 preparation: main's branch protection still required the removed jobs
  apple-build (ios) and apple-build (tvos), so PR #90 could never merge. The
  required checks are now safety-and-tests, published-app and engine, recorded
  in LEGACY-ENGINE.md for a revert.
- D2: PR #90 merged as 44e8bf0 (merge commit, so the hashes in the legacy
  record stay valid) and tagged v0.4.0. The published app was built from the
  tag: SunPad-v0.4.0-ios-unsigned.ipa (fe6d4f92...0188), with
  SunPad-v0.4.0-padmint.json (5c43d35e...248b) and SHA256SUMS. All three pass
  release_gate.py and padmint audit, and the app passes its package audit.
  The release is published (not a prerelease, so PadMint offers it).
  PadMint's player check without a checkout passed against it, and the copy
  it built, signed for development, installed over 0.4.0 on the iPad and loaded
  the migrated 94-Shine save at 30 FPS with the card unchanged.
- D2 (PadMint): PR padmint#299 gained "Prepare PadMint 0.6.11 with SunPad
  0.4.0" (version, iOS library build 17, README, GUIDE, WINDOWS, REMAINING and
  STATUS counts: 8 Windows games, KartPad on Linux, 11 Mac apps). Its tests,
  catalog audit and package checks passed (the game-build matrix had passed on
  0e4b696), and it merged as 9b14cbb, tagged v0.6.11. The downloads pass
  PadMint's audit and release_gate.py, the packaged Mac app starts natively
  and under Rosetta and carries SunPad's new entry, and PadMint 0.6.11 is
  published. The player check passed again from PadMint's main after both
  releases.
- D3: the compatibility row went in with padmint#299, the after-today work is
  task cards E8.1 to E8.9 in DECOMP-ENGINE-PLAN.md, and E6 and E7 there are
  closed. Not done: anything on the iPhone 14, which stayed unavailable (E8.6).
- CI passes on e0a2dca (safety-and-tests, published-app, engine). The two
  earlier failures were the audit's grep -q under pipefail, fixed in 5de8a54.

### 2026-12-09: Handle controller haptics exceptions

Result: implemented; physical controller retest pending.
Pins: unchanged from SunPad 0.4.0.

A SunPad 0.4.0 iPhone crash report identifies an uncaught Core Haptics exception in `SunPadControllerRumble teardownOnQueue` after a controller disconnect.
The runtime log records the haptics engine stopping before the disconnect cleanup.
The app creates that engine even when the player leaves Controller Rumble off.

The rumble bridge now catches Core Haptics exceptions during setup, playback and cleanup.
Cleanup attempts both player and engine shutdown and releases both references even when shutdown throws.
Playback and setup failures leave rumble unavailable until controller reconciliation rebuilds the engine.

Validation: the new synthetic disconnect test aborts with SIGABRT on the original implementation and passes with this change.
The tests also cover disabling rumble after an engine stop, playback start and stop exceptions, setup exceptions and controller recovery.
The full `scripts/check-repository.sh` suite and a clean unsigned iPhoneOS Release app build pass.
Local evidence stays in the ignored `.work/` directory.
No fixed app installation or physical gameplay, audio or controller acceptance check has run.
