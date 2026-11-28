# BENCHMARKS

Before/after numbers for every performance change. Newest at the bottom.

## Method

- **Device:** iPhone 16 Pro (iPhone17,1, A18 Pro), iOS 27.0 (24A435), plugged in, thermal state recorded per run.
- **Build:** Release (Non-Jailbroken), `GCEMU_NO_JIT` (Cached Interpreter, NEON vertex loader), free-team signing.
- **Harness:** benchmark mode (`Source/iOS/App/Common/Swift/GCEmu/GCEmuBenchmark.swift`):
  ```sh
  xcrun devicectl device process launch --device $UDID --terminate-existing \
    --payload-url "dolphinios://play?id=ID-<program>" com.yl4f87nwp8.gcemu.Iridia \
    -- -gcemuBench 15 -gcemuBenchWarmup 5 -gcemuBenchLabel <label>
  ```
  - It writes `Library/Application Support/Iridia/Benchmarks/<label>-….json` (hidden user folder) and quits; raw files are copied to `benchmarks/raw/`.
  - **3 runs per program**, reported as the mean.
- **Primary metric: `maxSpeed`.** This is the speed the emulator could reach with the frame limiter off (1.00 = full speed). It measures headroom even when a program already runs at 100%.
- Secondary: `speed` (actual), FPS, frame-time 1% low (200 Hz frame-time sampling from optimization #1 on; earlier runs sampled at 20 Hz).
- **Workloads (homebrew only, private testing):**
  - `gx-triangle`: minimal GX
  - `gx-gxSprites`: many sprites
  - `gx-neheGX-lesson06`: textured 3D
  - All three are 50 Hz programs.
- Limitation: these barely load the emulated CPU, so they mainly measure fixed per-frame overhead. Interpreter work needs real games (the user's own dumps), to be added.
- **Profiling:** `xcrun xctrace record --template 'Time Profiler' --device <hw UDID> --all-processes`, then `scripts/profile_summary.py` (atos-symbolicated, with "attributed to our code" view).

## Baseline (2026-10-11, commit a163cc2 + benchmark mode)

| Program | speed | maxSpeed (mean of 3) | maxSpeed range | FPS | thermal |
|---|---|---|---|---|---|
| gx-triangle | 1.000 | **1.901** | 1.876–1.922 (2.4%) | 50.0 | nominal |
| gx-gxSprites | 1.000 | **1.775** | 1.761–1.782 (1.2%) | 50.0 | nominal |
| gx-neheGX-lesson06 | 1.000 | **1.898** | 1.826–2.041 (11.4%) | 50.0 | nominal |

### Baseline profile: top 10 hotspots
Recorded during gxSprites, 15 s, upstream process, 7.29 s CPU sampled.

| # | Where | Share of upstream CPU | Notes |
|---|---|---|---|
| 1 | `Common::StallSignpost::IntervalGuard` (os_signpost → libsystem_trace/kernel) | ~19% | upstream stall-instrumentation markers, live in release builds |
| 2 | `Fifo::FifoManager::FlushGpu` (inlined signpost around the GPU-flush wait) | ~19% | same markers |
| 3 | `CoreTiming::CoreTimingManager::SleepUntil` (kernel sleep) | ~5% | expected: throttling while ahead of real time |
| 4 | Metal/IOGPU command submission (IOKit) | ~7% | GPU driver work |
| 5 | `Common::GetHash64_ARMv8_CRC32` | ~4% | texture/vertex hashing |
| 6 | Audio IO thread (AURemoteIO) | ~6% | audio output |
| 7 | CoreMotion thread | ~3% | motion sensor polling (only needed for Wii pointers) |
| 8 | `Metal::StateTracker::BeginRenderPass` / `StagingTexture::CopyFromTexture` | ~2% | render passes, EFB/XFB readback |
| 9 | `CommandProcessor::SetCPStatusFromGPU` | ~1% | CPU/GPU sync |
| 10 | Interpreter (`frspx`, `CachedInterpreter::LoadStoreFast*`) | ~3% | the actual PowerPC work (tiny in homebrew) |

Thread split: CPU thread 47%, Video thread 23%, workqueues 18.5%, audio 6%, CoreMotion 3%, main 2%.

## Optimizations

### 1. Compile out stall signposts; stall metrics off by default
- Change: `GCEMU_STALL_SIGNPOSTS` must be defined to build the os_signpost markers (default: no-ops). `MAIN_STALL_METRICS` defaults to false (debug-only counters).
- Caveat: Instruments enables these signposts while it records, so part of the profile share above is the profiler's own observer effect. The benchmark (no Instruments) shows the real-world effect.
- Measured with the 200 Hz frame-time sampler, which itself costs a little CPU, so this slightly understates the gain.
- Result (3 runs each; `scripts/bench_compare.py benchmarks/raw base opt1`):

| Program | maxSpeed before | after | change | speed | 1% low (ms) before → after |
|---|---|---|---|---|---|
| gx-triangle | 1.901 | **5.661** | **+197.8%** | 1.000 | 23.05 → 23.59 |
| gx-gxSprites | 1.775 | **4.570** | **+157.5%** | 1.000 | 23.89 → 25.08 |
| gx-neheGX-lesson06 | 1.898 | **5.233** | **+175.7%** | 1.000 | 23.10 → 23.46 |

- Why so large: the markers log to a custom os_log category ("com.iridia.dol.stall"/"wait"). Apple keeps custom-category signposts **enabled by default** and records them to the in-memory log store whether or not Instruments is attached, so every throttle sleep, thread sleep and GPU-flush wait paid for os_signpost_id_generate + two interval calls.
- Frame pacing and actual speed are unchanged.

### 2. No motion-sensor polling for GameCube games
- Change: upstream enabled 200 Hz accelerometer and gyro polling (plus 60 Hz device motion) whenever the touch controls appeared, for the Wii Remote IR pointer. Now Wii-only (`EmulationScreen.swift`).
- Result (`bench_compare.py … opt1 opt2`): **no measurable speed change** (−4.1% to +4.5%, within this round's 2–11% run-to-run spread). Expected: CoreMotion runs on its own thread and core.
- Kept for **battery/heat**: the CoreMotion thread (≈3% of the process's CPU) is gone from the profile.

### 3. Compile the core for A13+ and tune for A18 (was `-mcpu=apple-a10`)
- Change: `BuildiOSXCFramework.py` uses `-mcpu=apple-a13 -mtune=apple-a18`. iOS 26, our minimum, only runs on A13 and newer, so ARMv8.4 (LSE atomics, RCPC, dot-product, FP16) is safe for every supported device. Full core rebuild (1,207 files).
- Result (`bench_compare.py … opt2 opt3`; new session after a break, device cooled):

| Program | opt2 | opt3 | change |
|---|---|---|---|
| gx-triangle | 5.738 | 5.794 | +1.0% |
| gx-gxSprites | 4.774 | 4.642 | −2.8% |
| gx-neheGX-lesson06 | 5.020 | 5.356 | +6.7% |

- **No measurable change** on homebrew (all within noise). These programs barely execute interpreter code, which is where newer instructions help. Kept (no regression; correct baseline); re-measure with real-game workloads.

### New workload: IridiaBench (our own CPU benchmark, `Tools/homebrew/iridiabench`)
- An original GPL program we own. Each frame does a fixed, game-like CPU workload (libogc paired-single matrix/vector math, a bytecode VM, strided array, linked-list and memcpy traffic), then draws 16 quads and waits for vsync. `SCALE` multiplies the work.
- Probe (1 run each): x1 2.38, x2 3.17, x4 2.54 (not CPU-bound; per-frame GPU sync dominates); **x16 1.24** (1% low 40 ms); **x32 1.03, speed 0.95** (CPU-bound). x16/x32 are the interpreter workloads from here on.
- **CPU-thread profile at x32:** FP and paired-single handlers ≈50% (`fmulsx` 9%, `ps_madd` 8.7%, `ps_muls0` 5.4%, `ps_mul` 4.6%, `ps_sum0` 4.1%, `NI_madd_msub` 4%, `fnmsubsx`, `fmaddsx`, `faddsx`…). `CachedInterpreter::LoadStoreFast` 16.6%, then micro-op pairs, block linking and branches.

### 4. upstream's off-by-default Cached Interpreter options (A/B, not adopted)
- upstream ships these opt-in flags marked "default OFF pending on-device A/B": DeadFprfElim, SpecializedFpArith, SpecializedFpLs, SpecializedPsq, PsqFastPath (and others).
- Tested by editing `Dolphin.ini [Core]` on device (`scripts/cir_ab.sh`, `scripts/cir_ab_interleaved.sh`).

| Variant (iridiabench-x16) | maxSpeed | vs baseline | note |
|---|---|---|---|
| baseline (sequential) | 1.105 | | thermal fair |
| CIRDeadFprfElim | 1.101 | −0.4% | fair/serious |
| CIRSpecializedFpArith | 1.095 | −0.9% | serious |
| baseline (interleaved, 45 s cool-down) | 1.175 | | serious |
| all five FP/PSQ flags together (interleaved) | 1.167 | −0.7% | serious |

- **No measurable gain**, so they stay off. Caveat: the phone reached "serious" thermal state during these runs (CPU throttled). The interleaved method keeps the comparison fair, but absolute numbers are lower than cool-device runs (x16 probe 1.24).
- Method note: sustained heavy runs heat the phone within ~5 minutes. Run A/B interleaved, with cool-downs, and record thermal state.

### 5. Branchy fast paths for the float rounding and classification helpers
- Finding (disassembly of `Interpreter::fmulsx`): clang if-converted `Force25Bit` (multiply-operand rounding, used by 13 FP/PS handlers) and `ClassifyFloat`/`ClassifyDouble` (FPRF after nearly every FP op). Every op computed the rare subnormal/NaN/inf paths too and then picked a result with `csel`.
- Change:
  - Common case first, with the rare cases behind a real branch. An empty `asm volatile("")` in the rare path stops the if-conversion and emits no instruction. `[[unlikely]]` alone was ignored, and a cold out-of-line helper made the handlers non-leaf (register save/restore), which gave back part of the gain.
  - `Interpreter_FPUtils.h` (Force25Bit), `Common/FloatUtils.cpp` (Classify*).
  - The `Force25Bit` hot path is now 6 instructions (was ~20 with the clz/shift subnormal math), and `fmulsx` stays a leaf.
- Correctness: bit-identical by construction, verified on the Mac against the original code:
  - Force25Bit: edge cases + 10^8 random patterns, 112,503,180 checked, 0 mismatches.
  - ClassifyFloat: **all 2^32 values**, 0 mismatches.
  - ClassifyDouble: 300,000,040 patterns, 0 mismatches.
- Result (`scripts/build_ab.sh`, interleaved A/B, 3 rounds, 45 s cool-down, iridiabench-x16):

| Build | maxSpeed | spread | change | thermal |
|---|---|---|---|---|
| A (before) | 1.208 | 1.3% | | fair/nominal |
| B (after) | **1.260** | 1.7% | **+4.3%** | fair/nominal |

### 6. Call-free NEON fast path for the 11 paired-single handlers (tried, reverted)
- Finding: `Interpreter::ps_madd` (and its siblings) saved and restored six register pairs on every call, because the NEON fast path shared a function with the scalar, validate and profiler code, which make calls.
- Experiment: a templated, call-free `PsNeonFast<Kind>` (the same guards and NEON math) and each original body moved, unchanged, into a `noinline ..._Full` that the handler tail-calls on a guard failure. The disassembly confirmed the prologue was gone.
- Result (interleaved A/B, 3 rounds, iridiabench-x16): 1.270 → 1.279, **+0.8%, within the 1.5–1.7% spread**.
- **Reverted:** no measurable gain, and staying close to upstream's code keeps merges easy. The register save/restore turned out to be cheap next to the rest of each op.

### 7. Full (monolithic) LTO instead of ThinLTO (tried, not adopted)
- Experiment: `DOL_FULL_LTO=1 BuildiOSXCFramework.py` (2,001 compile units with `-flto`, CMake IPO off).
- Result (interleaved A/B, 3 rounds, iridiabench-x16): 1.265 → 1.269, **+0.3%, within noise**.
- Not adopted: no measurable gain, and the build is much slower. ThinLTO stays the default.

### 8. Graphics API: Metal (direct) vs Vulkan (MoltenVK)
- Interleaved A/B via `GFXBackend` in Dolphin.ini (3 rounds each):

| Program | Metal | Vulkan | Vulkan vs Metal |
|---|---|---|---|
| gx-gxSprites | **4.707** (0.6%) | 4.411 (0.7%) | **−6.3%** |
| gx-neheGX-lesson06 | **5.317** (1.2%) | 5.139 (3.4%) | **−3.3%** |

- **Metal stays the default.**
- Graphics defaults were reviewed and kept (upstream's measured choices): Hybrid Ubershaders (no compile stutter), shaders precompiled before boot, native resolution, skip EFB access, deferred EFB copies, async present.

### 9. Profile-guided optimization (PGO): adopted
- Fixed the PGO pipeline:
  - The app build must pass `DOL_PGO=generate`.
  - compiler-rt's profile runtime is hidden-visibility, so the core now exports `gcemu_pgo_*` wrappers, in instrumented builds only.
- Training (instrumented core, benchmark mode, one run each): iridiabench x4/x16/x32, gxSprites, neheGX lesson06, triangle, fb-consoletest, modplay. That gave one merged 6.5 MB .profraw, which became `pgo/iridia.profdata` (10.5 MB, 1,787 interpreter functions covered). Normal builds use it automatically (`resolve_pgo`).
- Result (interleaved A/B, 3 rounds each, build B vs PGO build E):

| Program | before | PGO | change |
|---|---|---|---|
| iridiabench-x16 | 1.275 | **1.324** | **+3.8%** |
| gx-gxSprites | 4.634 | **4.788** | **+3.3%** |
| gx-neheGX-lesson06 | 5.307 | **5.568** | **+4.9%** |

- It gains on the lightly-trained demos as well as the benchmark, so this isn't overfitting.
- To do: retrain with real games (the user's own dumps) once added. The profile only holds execution counts, no game data. Re-record after large core changes (`Tools/pgo/pgo.sh status`); stale functions are ignored by clang, not miscompiled.

### Memory loads/stores (`CachedInterpreter::LoadStoreFast`, ~17% of the CPU thread): reviewed, no change
- Already a direct path: one `s_logical_pages[ea >> BAT_INDEX_SHIFT]` table load, an alignment check, a byte swap, and a `musttail` to the cold path. No cheap win without architectural changes (e.g. a fastmem-style host mapping).

### Profile after #1 and #2 (gxSprites, 15 s)
- Total upstream CPU: **6.36 s** (was 7.29 s) at the same 100% speed.
- Signpost and CoreMotion costs are gone.
- Threads: CPU 31%, Video 27%, Audio IO 20%, workqueues 19%, main 2%.

| # | Where | Share | Next step |
|---|---|---|---|
| 1 | `Common::GetHash64_ARMv8_CRC32` | ~7% | texture-cache hash sampling (accuracy vs speed) |
| 2 | `Mixer::MixerFifo::Mix` (audio thread) | ~8% | audio resampling cost; "lower audio quality" option |
| 3 | Metal render passes / staging copies / encoder flushes | ~3% | EFB/XFB copy path |
| 4 | `CommandProcessor::SetCPStatusFromGPU` | ~1.4% | CPU/GPU sync |
| 5 | Input expression evaluation (`ControlExpression`, `InputReference`) | ~1.5% | precompute; move to our lock-free pad state |
| 6 | Interpreter (`CachedInterpreter::LoadStoreFast*`, `frspx`) | small in homebrew | needs real-game workloads |

## #10 Mixer: skip never-used audio fifos (2026-10-12) — adopted
Workload: Twilight Princess (user's own dump), walking around Ordon, live 30 s Time Profiler capture
(`benchmarks/profiles/tp-ordon-1412` before, `tp-ordon-mixfix-1426` after). Absolute CPU seconds per
30 s, because the two captures aren't the exact same spot.

| | Before | After | Change |
|---|---|---|---|
| AURemoteIO audio thread | 1.23 s | 0.41 s | −67% |
| `Mixer::MixerFifo::Mix` | 0.95 s | 0.21 s | −78% |

`Mixer::Mix` resampled all 11 fifos per output sample; 9 never get input in a GC game. Output is
bit-identical (their granules are all zero). Gain: battery/heat, plus less contention with the CPU
thread. The emulated CPU thread itself is unchanged.

## #11 Internal resolution sweep — Twilight Princess, Ordon (2026-10-12)
Start from the user's own save state (`-gcemuBenchState GZ2E01.s01`), 15 s warmup + 20 s measured,
30 s cool-down between runs. `speed` = 1.000 means full speed; `maxSpeed` = how fast it could run
unthrottled (headroom).

| Resolution | Pixels | FPS (p50) | Speed | Headroom (maxSpeed p50) | 1% low |
|---|---|---|---|---|---|
| 1x | 640×528 | 30.0 | 1.000 | 2.42× | 35.6 ms |
| 3x | 1920×1584 | 30.0 | 1.000 | 2.02× | 34.5 ms |
| 5x | 3200×2640 | 30.0 | 1.000 | 1.75× | 36.6 ms |
| 8x | 5120×4224 | 30.0 | 1.000 | 1.58× | 35.0 ms |

iPhone 16 Pro holds full speed even at 8x in Ordon; each step up costs GPU headroom (−35% from 1x to
8x). Thermal state "fair" throughout. Screenshots confirm the image gets sharper.

## Threading / QoS (reviewed 2026-10-12, no change)
`Common/Thread.cpp` (upstream) tags threads by name with a QoS class, the only P/E-core steering
knob on Apple silicon: CPU thread, Video/GPU (dual-core FIFO worker) and AsyncShaderCompiler →
USER_INTERACTIVE (P-core eligible, no priority inversion when the CPU thread waits on the GPU
thread); DSP/Audio → USER_INITIATED; DVD/memcard/asset I/O → UTILITY. Dual-core mode is on.
Nothing to gain here.

## #12 Memory — Twilight Princess, Ordon save state (2026-10-12)
Benchmark reports now record `phys_footprint` (what jetsam counts), its lifetime peak, and
`os_proc_available_memory`.

| Resolution | Footprint | Peak | Available | ≈ limit |
|---|---|---|---|---|
| 1x | 580 MB | 768 MB | 2,796 MB | ~3.4 GB |
| 8x | 1,246 MB | 1,441 MB | 2,130 MB | ~3.4 GB |

Comfortable on an 8 GB iPhone 16 Pro without the increased-memory-limit entitlement. On 4 GB
phones (limit roughly 2 GB) 8x would be risky: keep the per-device presets' low default
resolutions there and cap the slider by available memory (Phase 5).

## #13 PGO retrained on Twilight Princess (tried, not adopted)
- Training (instrumented core + app, `DOL_PGO=generate`): TP from the Ordon save state (60 s), TP
  fresh boot through the intro (90 s), plus the original homebrew set (IridiaBench x4/x16/x32,
  gxSprites, neheGX lesson06, triangle). One 6.9 MB .profraw; real-game hot paths present
  (paired-single accessors, EFB→texture copies, Zelda DSP HLE).
- Interleaved A/B, 40 s cool-downs, `scripts/build_ab.sh` (now takes `PLAY_ID` / `BENCH_EXTRA`):

| Workload | old profile | TP-trained | change | spread |
|---|---|---|---|---|
| TP, Ordon state (2 runs each*) | 2.149 | 2.100 | −2.2% | 8.4% / 1.2% |
| IridiaBench x16 (3 runs each) | 1.331 | 1.320 | −0.8% | 1.5% / 1.7% |

  *Round 1 of the TP pair produced no report for either build.
- **No measurable gain**, so the original profile stays. The interpreter's hot code is the same
  handlers whatever the game, and the homebrew/IridiaBench profile already covers them.

## #14 Phase 8 smoke test (2026-10-13)
`scripts/smoke_test.sh` (installed app, 4 s warmup + 8 s measured, phone set to **8x** resolution, left
over from #11; thermal "fair"). All 7 pass at full speed (speed 1.00):

| Program | FPS | Headroom (maxSpeed p50) |
|---|---|---|
| gx-triangle | 50 | 2.29× |
| gx-gxSprites | 50 | 1.92× |
| gx-neheGX-lesson06 | 50 | 1.92× |
| fb-consoletest | 1 (console) | 11.95× |
| modplay (audio only, no frames) | — | 11.56× |
| iridiabench-x1 | 30–50 | 2.39× |
| TP, Ordon save state | 30 | 1.60× |
| TP, Ordon forest path (resume save, 15 s) | 30 | 2.32× |

Homebrew headroom is lower than #1–#9 (≈5.5×) because those ran at 1x; TP's 1.60× matches #11's
8x figure (1.58×), so **no regression**. Hyrule Field still not measured (needs a save there).

## #15 Frame stability at high resolution (2026-10-13)
TP, Ordon save state, `scripts/ini_ab.sh` (10 s warmup + 20 s, 90 s cool-downs, 3 rounds each).
Reports now include hitches (frames > 1.5× median), p99 frame time and whole-app CPU %.

- **Heat is the main cause of drops.** With the phone already hot ("serious") TP fell to 0.83–0.88×
  speed at 3x, 5x and 8x alike: iOS slows the CPU. Higher resolution adds GPU heat, so it gets
  there sooner. (Keep Cool, which lowered resolution when hot, was removed at the owner's request.)
- 4x, phone cool:

| Variant | Headroom | CPU % | p99 frame | 1% low |
|---|---|---|---|---|
| ImmediateXFB on (owner's phone) | 1.53× | 87 | 35.4 ms | 37.5 ms |
| PrecisionFrameTiming off (no spin-wait) | 1.36× | 92 | 34.5 ms | 34.9 ms |
| **ImmediateXFB off** (Dolphin default) | **1.67×** | **83** | 34.2 ms | **34.6 ms** |

- 8x with ImmediateXFB off: 1.55× headroom, p99 34.1 ms, 0 hitches. Anisotropy 1x (1.54×) and
  native-res EFB copies (1.53×) gave nothing; 4x was 1.60×.
- **Adopted:** ImmediateXFB off on the owner's phone (new installs already default to off).
  **Rejected:** PrecisionFrameTiming off (oversleeps: −11% headroom, more CPU), AF and EFB-copy changes.

## #16 iPad Pro 12.9" 3rd gen (A12X, iPadOS 26.6.2), Twilight Princess (2026-10-13)
Ordon save state, 15 s warmup + 100 s measured, one run per resolution, 30 s cool-downs,
ImmediateXFB off, Hybrid Ubershaders, thermal "nominal" throughout.

| Resolution | Speed | Headroom | p99 frame | 1% low | Hitches /100 s | CPU % |
|---|---|---|---|---|---|---|
| 1x | 1.000 | 1.28× | 34.4 ms | 41.4 ms | 10 | 108 |
| 2x | 1.000 | 1.28× | 34.4 ms | 40.0 ms | 8 | 108 |
| 3x | 1.000 | 1.29× | 34.4 ms | 40.0 ms | 8 | 108 |
| 4x | 1.000 | 1.28× | 34.4 ms | 40.0 ms | 8 | 108 |

Full speed at every resolution; the A12X GPU has room to spare up to 4x (screenshots confirm 4x is
sharper), so the CPU sets the limit. About one hitch every 10–12 s at all resolutions (CPU side).
The core now targets `-mcpu=apple-a12` so it runs on A12/A12X iPads (iPadOS 26 still supports them).

## #17 Where the heat comes from — TP, iPhone 16 Pro (2026-10-13)
New report fields: per-thread CPU, Metal GPU busy % (render command buffers' GPU start→end),
whole-app CPU %. Ordon save state, 10 s warmup + 40 s, 30 s cool-downs, ImmediateXFB off.

| Resolution | GPU busy | App CPU | Emulated CPU thread | Video thread | Memory | Thermal after |
|---|---|---|---|---|---|---|
| 1x | 8% | 72% | 55% | 12% | 604 MB | nominal |
| 2x | 8% | 70% | 53% | 12% | 604 MB | nominal |
| 3x | 8% | 71% | 54% | 12% | 604 MB | nominal |
| 4x | 8% | 73% | 55% | 13% | 603 MB | nominal |
| 5x | 82% | 83% | 64% | 15% | 866 MB | fair |
| 6x | 82% | 81% | 62% | 14% | 867 MB | fair |
| 7x | 82% | 79% | 61% | 13% | 866 MB | fair |
| 8x | 87% | 83% | 64% | 14% | 1,269 MB | fair |

- A cliff between 4x and 5x: the GPU goes from nearly idle to nearly saturated, and the emulated
  CPU also gets ~15% slower (shared SoC power budget), so headroom falls from ~2.0× to ~1.65×.
- The iPhone 16 Pro's game area is ~1606×1206 px in landscape: 3x (1920×1584) already exceeds it,
  so 5x–8x only add supersampling while costing the GPU ~10× the work.
- CPU sampling profile of the emulated CPU thread (in-app sampler, 7,821 samples): ~47% sleeping
  between frames, the rest spread over hundreds of interpreter handlers (none above 2.4%). No single
  hot spot; a large CPU-side saving would need structural interpreter work.
