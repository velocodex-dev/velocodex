# Changelog

All notable changes to Velocodex are documented here. Velocodex is in alpha:
APIs, diagnostics, and file formats may change between releases.

## 0.3.2 Alpha — 2026-12-31

- Float constants work now, and `%` works on Float values too, with the
  same remainder rules as whole numbers, on every target.
- Running the same project in parallel no longer fails by stepping on
  the same output file.
- Correctness fixes for returning structs, Float division, and the
  manual-memory checker.
- Long-running programs keep memory flat in many more everyday patterns,
  including builders, maps, closures, and values replaced in a loop.
- Memory mistakes are caught earlier and reported clearly instead of
  crashing or quietly damaging data, on Windows, Linux, ARM64, and wasm.
- Manual memory is checked by default. Ordinary code needs no memory
  annotations or cleanup calls; only explicit manual-memory code opts in.
- Channels and tasks can now be released cleanly with `chan_free` and
  `task_free` when a long-running program is done with them.

## 0.3.1 Alpha — 2026-12-29

What's new since 0.3.0:

- Write once, build for Windows, Linux, ARM64, or the browser. Libraries
  now pick the right backend for your target automatically, so your code
  stays simple.
- A feature can be ready on one platform and still being worked on
  another, without breaking your build.
- `show(x)` prints a value and returns it, so one line can display and
  pass a result along.
- Your project's packages now live inside the project. Copy the folder
  anywhere and it still builds, even offline.
- Single scripts can use packages too, with one clear active version.
- Installing, updating, and publishing packages is safer and clearer,
  with offline mode and locked versions.
- Packages can be libraries, apps, or extensions that add new compiler
  commands.
- Long-running programs are more reliable: running another program no
  longer stops it early by mistake, and ARM64 programs that reuse memory
  in a loop no longer run out of space.

## 0.3.0 Alpha — 2026-12-28

The first public source release. Since 0.2.0 Alpha Preview the focus has been
velocity at scale — keeping the write → compile → run → edit → run loop fast
on large projects — plus backend parity and correctness hardening.

### Highlights

- **Incremental compilation that makes editing large projects fast.**
  Per-module AST slice cache and per-module check cache (mutation replay):
  editing one module no longer re-parses or re-checks the whole graph.
  Measured on a generated 997,004-line project: edit-one-module rebuild
  16.2 s → ~3.0 s on a shared Linux VM, and 1,293 ms on Windows versus
  5,271 ms with the cache off; a full cache hit is ~110 ms. Exe output is
  byte-identical to a no-cache build in every tested scenario.
- **Per-project cache.** Projects with a `velo.toml` (or an existing `.velo/`
  dependency cache) keep incremental state in `<root>/.velo/incremental/`,
  next to the dependency cache; monoliths without a manifest fall back to the
  temp directory. `velocodex clean` clears both.
- **Self-hosting everywhere.** The compiler builds itself to a byte-identical
  fixpoint on Linux x64, Linux ARM64, Windows x64, and as a single-file
  `compiler.wasm` (WASI) with the standard library embedded — the same wasm
  runs in the browser playground and cross-compiles to all native targets.
- **Hello stays 4,096 bytes** on Linux x64 and now also on Linux ARM64
  (was 12,288 B); 252 B for wasm32.

### Breaking changes

- `parse_int` now returns `(Bool, Int)`: `(true, value)` on success,
  `(false, 0)` for bad input or overflow. The old `-1` sentinel was
  indistinguishable from parsing `"-1"`. Signs `+`/`-` are accepted and
  `-9223372036854775808` parses correctly.
- `StrBuilder` values are created with `sb_new()`; direct `StrBuilder(...)`
  construction no longer works (packed byte-buffer representation).
- Float printing uses `%g`-style formatting: `println(1e20)` prints
  `1.0e+20` instead of panicking, `println(1e-7)` prints `1.0e-07` instead
  of `0.0`, and `format_float(1e308)` is `1e+308`. `parse_float` accepts
  exponents, so format → parse round-trips.
- Runtime panics now carry a source location: `panic: … at file.velo:line`
  on all backends.

### Compiler velocity

- Cold self-compile (79,481 lines of selfhost + std) is ~648 ms on Windows
  (~8.15 µs/line); hello builds in ~6.5 ms there and ~3.8 ms on Linux.
- Scale cliffs removed: hash-indexed global/local lookup (20k `let`s:
  check 6,205 ms → 118 ms), >512 globals no longer corrupt `.bss`,
  left-deep expression chains no longer segfault, reclaim proof is
  fail-closed beyond 20,000 AST nodes.
- Counting-pass census, literal-interning sink fix, image bulk copy, and
  load/link/inline cuts (word checksum, cached rename answers, slice-pack
  file) cut codegen and edit-loop time across the board.
- A one-line build summary (`built hello-bin (4096 B) in 1.0 ms`) prints to
  stderr on TTY only; `--quiet`/`-q` disables it, pipes and CI stay silent.
- Successful builds report through `--stats=time|memory|alloc` as before;
  `--stats=time` no longer disables incremental mode.

### Runtime performance

- String bulk builtins (`str_join`, `str_upper`, `str_lower`, `str_split`)
  with SSE2/NEON/wasm paths; growable string accumulator on x64, ARM64, and
  wasm (1M concatenations: panic → ~24 ms); packed-byte `StrBuilder`
  (append 2 B × 1M: 21.2 ms → 11.9 ms).
- Dot-product fusion with SIMD `mulpd` and an opt-in two-accumulator
  reduction for the dot pattern; Mandelbrot two-pixel SIMD
  (139.9 ms → 63.5 ms in the multi-language suite).
- Affine-recurrence jumping (64 steps): the classic LCG benchmark
  (200M iterations) runs in ~10.3 ms.
- `sort` on large `ints` uses a stable adaptive-range radix sort
  (1M random i64: 235 ms → 52 ms); array push/append growth, masked gather,
  sieve store-literal fusion, and fib frame elision/rotation round out the
  general-benchmark work. In an interleaved multi-language suite against
  C/C++/Rust/Go/Zig/Nim/Node, Velocodex ranks first by geomean runtime
  while compiling hello in ~3.8 ms to a 4,096 B binary.
- ELF heap: blocks ≥256 KiB come from `mmap` with `mremap` growth;
  bump-top blocks grow in place; shrink does not copy.
- Register promotion: 4 hot GP locals and 8 hot Float locals on x64;
  8 GP (`x19–x26`) and 8 Float (`d8–d15`) locals on ARM64.

### Backend parity

- **ARM64:** dot/gather fusion (bit-identical to x64), mmap heap buffers,
  FP constant pool, string accumulator, GP promotion — hello is 4,096 B.
- **wasm32/WASI:** globals, honest write/list/env, embedded std as a data
  segment, fail-closed intrinsic stubs (named panics instead of silent
  wrong code), weighted stack guard, dead-function elimination
  (hello 4,191 B → 252 B), `equal`/`same` deep equality, and the
  incremental cache works under the WASI preopen.
- **Windows PE:** thread stack guard — deep recursion inside a thread now
  panics cleanly with exit 70 instead of crashing on the OS guard page
  (verified on Windows). Stack guards also cover native and wasm recursion.
- `extern` (ELF) and `@dlopen` work on x64 and ARM64, including variadic
  `printf`.
- `std:process` searches `PATH`, inherits the environment, tokenizes
  without a shell, and panics with a code on spawn failure or nonzero exit,
  consistently on x64/ARM64/PE.

### Correctness fixes

- Match binders no longer leak scope on native backends.
- Incremental reuse no longer produces segfaulting executables after a
  module edit (the cache previously preserved the broken output);
  source maps survive incremental rebuilds byte-identically.
- Non-identity flattening bases no longer OOM; the x64 asm decoder handles
  F6 imm8 (`test bl, 7`) and SSE2 integer ops it previously desynced on.
- Two ARM64 correctness bugs fixed during parity work, plus an x64
  `StrBuilder` large-growth segfault and an ELF heap payload-size bug.
- Integer overflow wraps (two's complement) — now documented explicitly
  rather than left unspecified.

### Tooling and project

- Bootstrap is a two-stage gate: an old seed builds gen1 with its embedded
  std, gen2 with the new std, gen3 must equal gen2 byte-for-byte. CI
  commits refreshed bootstrap binaries back to main after merge, so seeds
  never go stale by hand. The bootstrap drill normalizes source paths
  (relative, forward-slash) because the source path is embedded in the
  binary and changes its hash.
- CI runs on Windows, Linux x64, and Linux ARM64: velocity, codegen,
  differential, watchdog, extern, thread, task, project, fmt, lsp, doc,
  stats, memory, embed-std, wasm, fuzz, and unlock suites.
- Dual-licensed MIT / Apache-2.0, with `CONTRIBUTING.md` and `SECURITY.md`.
  The public tree ships `selfhost/`, `std/`, `examples/`, `tools/`,
  `tests/`, and CI.

## 0.2.0 Alpha Preview

Initial public preview: prebuilt binaries, documentation, and examples.
Native self-hosted compiler (no LLVM, no GC, no borrow checker), strict
static types, indentation syntax, AutoTier memory with deterministic
reclaim, x64/ARM64/wasm backends, and a 4,096 B hello binary.
