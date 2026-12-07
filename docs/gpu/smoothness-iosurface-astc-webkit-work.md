# GPU smoothness and rendering work (S10+ / beyond2lte)

Status: investigation branch, source-only. No build, CI run, device flash, or USERDATA operation is part of this work.

Hardware target: Galaxy S10+ SM-G975F / beyond2lte, Exynos 9820, Mali-G76 MP12, iOS 26.6.2.

## Baseline and constraints

The 2026-12-07 device log reports 25,078 Mali submissions and 539 displayed swaps in 10 seconds: about 46.5 submissions per displayed frame. This is a queue/driver submission-rate problem, but it does not prove that all submissions are independent render passes. Do not claim that merging Metal passes is possible until the command-buffer source and encoder lifetime are traced.

The current tree documents B1L-0353 as the last built GPU set. The current kernel framebuffer path already calls HakiosMaliDrawnBatch() once for the updated layers and defers the whole swap on timeout. This is a presentation-safety fix, not a Metal submission-batching implementation.

## Work packages

### P0 — Frame pacing and queue overhead

1. Reproduce the baseline with diagnostics that separately count Metal command buffers, Panfrost submits, Mali job chains, completed jobs, swaps, and missed 16.67 ms deadlines.
2. Trace the full path: Metal commit -> AIR/Mesa Gallium -> Panfrost submit -> XNU queue -> completion IRQ -> framebuffer swap.
3. Check whether the documented 500 us successor-job poll exists in the actual kernel source before adding it. Preserve the idle sleep path and make the spin budget bounded and disableable.
4. Only then prototype batching at the layer that owns command-buffer lifetime. Preserve resource references until the final fence; do not merge across render/compute/blit hazards or reorder IOSurface writes.
5. Measure CPU time, queue depth, GPU busy time, frames made/shown, dropped/deferred swaps, and thermal clocks. Target 60 Hz pacing, not just higher submission counts.

### P1 — IOSurface selectors 32, 44, 58

1. Capture selector, calling process, scalar/structure input sizes, output sizes, and return status from iOS 26.6.2 clients.
2. Resolve each selector against the matching iOS 26 private IOSurface ABI and call sites.
3. Implement only after the argument layout, ownership, retain/release rules, and error semantics are established.
4. Add host tests for bounds, invalid IDs, port lifetime, and reference counting. Never guess argument structures.

### P2 — ASTC thumbnails

1. Reproduce with known ASTC LDR formats, dimensions, block footprints, row/slice layout, and alpha.
2. Separate texture import/format mapping from AIR-to-NIR sampling and Bifrost lowering.
3. Add deterministic host vectors and compare decoded pixels against a reference decoder.
4. Test Photos thumbnails and ordinary ASTC textures separately. Do not advertise unsupported ASTC variants.

### P3 — WebKit GPU

1. Keep WebKit GPU disabled by default until the white-page regression is explained.
2. Trace the first failing Metal pipeline/resource operation in com.apple.WebKit.GPU.
3. Compare capabilities and shader/resource usage with backboardd, then enable only the required feature set.
4. Verify Safari navigation, scrolling, video fallback, process stability, and memory pressure before changing the default.

### P4 — Liquid Glass, shaders, flicker, black frames

1. Capture failing AIR modules and the generated NIR/Valhall shader for each visual defect.
2. Separate shader correctness from synchronization, stale IOSurface copies, and display timing.
3. Add per-format and per-blend test cases before changing compiler lowering.
4. Do not enable Apple3/XR formats or tile-memory discard optimizations unless the exact format/action is implemented and tested; Apple3 previously caused a backboardd abort on private format 550.

## Reference projects

- Jesvi-iOS (Exynos 990 / Mali-G77, iOS 16.5): useful for architecture and proven driver patterns, not drop-in patches for Exynos 9820 / Mali-G76 / iOS 26.
- Redwood/Viva GPU: useful command-buffer recording, batched submit, completion-page, and implicit BO/IOSurface synchronization design. Port concepts only after checking ABI and kernel queue differences.

## Acceptance gates

- No increase in GPU faults, kernel panics, backboardd crashes, or incomplete frames.
- Frame-time distributions and submit counts recorded before/after on the same animation.
- ASTC pixel tests pass before Photos claims are changed.
- WebKit GPU stays opt-in until Safari is verified on-device.
- IOSurface selectors have ABI evidence and tests before implementation.
- No CI workflow or device flash is triggered automatically from this branch.
