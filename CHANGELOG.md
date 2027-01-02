# Changelog

All notable changes to Velocodex are documented here. Velocodex is in alpha:
APIs, diagnostics, and file formats may change between releases.

## 0.4.2 Alpha — 2027-01-02

- Package installs no longer fail when GitHub's API rate limit is
  reached. `velocodex add` now looks up the newest package version
  the same way git does, so adding a package keeps working even on a
  busy shared connection. No code changes needed.

## 0.4.1 Alpha — 2027-01-02

- Correctness fix: a helper that looks inside a value through a raw
  slot view could free memory that was still in use, corrupting the
  data or crashing on a later use. This affected long-running
  programs such as web servers, where a handler response could come
  back wrong or the next request could fail. Fixed on Windows, Linux,
  ARM64, and WebAssembly; no code changes needed.

## 0.4.0 Alpha — 2027-01-02

- Memory, handled for you — now the only way Velocodex works. There is
  exactly one automatic memory system in the compiler, on Windows,
  Linux, ARM64, and WebAssembly: nothing to choose and nothing to
  configure. You still write no memory code, no annotations, and no
  cleanup calls.
- Long-running loops and per-frame work that used to slowly grow in
  memory — nested arrays, trees of structs, and helper functions that
  update your data in place — now run flat, frame after frame.
- No speed trade-off: in our 11-program benchmark against nine other
  languages Velocodex ranked first overall, and compile time did not
  regress. The compiler itself is about 4% smaller than 0.3.2, and a
  hello-world program is still just 4,096 bytes.
- The old `--mem=auto`, `--mem=region`, and `--check-mem` options are
  gone. If you used them, delete them; there is nothing to replace
  them with, and that is the point. `--mem=spacelaw` is still accepted
  and means the default.
- Correctness fixes: returning a value that a guard was holding could
  free it too early, splitting a string could reuse the wrong memory
  block, and reading a file whose size is an exact multiple of 4 KiB
  recorded the wrong capacity.

## 0.3.2 Alpha — 2026-12-31

- Float constants (`pub const X = 4.0`) and the Float `%` operator
  (truncated remainder, same sign rule as Int `%`) on every backend.
- Running the same project in parallel no longer fails on a shared
  output file; run images are per-process and cache publishes atomic.
- Correctness fixes: returning structs with managed fields, Float
  division register collision, promoted Floats across native FFI,
  loop-bound checkpoint restore, and nested `.velo/` folders inside
  package caches.

- The manual-memory checker now follows pointers through more of your
  program: a lambda that uses a freed block is reported, a global
  pointer freed twice inside a function is reported instead of a
  misleading leak warning, pointers inside match results, tuples,
  structs and arrays returned from functions are tracked, and the
  checker itself is much faster, so builds with manual memory stay
  quick. Calling a data pointer or a freed pointer through
  `@call_ptr` on WebAssembly now stops with a clear panic instead of
  a raw trap, as does calling a function with the wrong number of
  arguments; loading or storing through a null pointer panics
  cleanly on every target; and asking `repeat` or the padding
  functions for an impossibly large string now fails immediately
  instead of first using about a gigabyte of memory.

- New `chan_free` (std:chan) and `task_free` (std:task): hand a
  channel's or a finished task's memory back when you are done with
  it. Programs that create a channel or task per request and free it
  afterwards now run flat instead of growing until they run out of
  memory. Freeing twice, or using a handle after freeing it, stops
  with a clear panic instead of corrupting memory, and freeing a
  channel or task that is still in use is refused the same way.
  Existing programs that never call the new functions behave exactly
  as before.

- Fixed a Linux ARM64 bug where assigning to a struct field slowly
  consumed stack space, so long loops building strings eventually
  crashed with a stack overflow. The same program now runs to
  completion, matching x64.

## 0.3.1 Alpha — 2026-12-29

- Platform header blocks: `[windows_x64]:`, `[linux_x64]:`,
  `[linux_arm64]:` and `[wasm32]:` (exact target names) select their
  indented body for that compilation target only. A matching block is
  spliced in place with the same scope and order — imports, definitions
  and statements alike — and a non-matching block is discarded before
  its imports resolve and before checking/codegen, so one source builds
  for every target and a library can pick its backend internally while
  user code imports a single module. Code with no platform block is
  unchanged and cross-compiles exactly as before. A partial feature can
  be real on one platform and a fallback (or nothing) on another
  without failing the build. Using a name that is only defined for
  another platform is the new error `VLE3303`, naming the platform and
  definition site; an unknown platform name is an explicit error
  listing the supported targets. `velocodex check -t <target>` checks
  a file or project as that target.

- New builtin `show(x)`: prints `x` exactly like `println(x)`, then returns
  `x` itself with its original type (`Str`, `Int`, `Float`, `Bool`, or
  enum), so `return show(f"hello, {name}")` both displays and returns the
  greeting. The argument is evaluated exactly once. Aggregate types are
  rejected: they have no single obvious display form. A user-defined
  `show` (function, struct, or variable) takes precedence over the
  builtin, so existing programs keep working unchanged.
- Assigning to an undeclared name now says assignment does not declare
  it and shows the fix (`var name = ...`), instead of a bare
  `unknown name`.
- Dependencies are materialized in the project: every `github:`
  dependency (including nested and extension packages) is copied into
  `<project>/.velo/cache/<sha>/` next to its `velo.lock` pin, and
  imports resolve against that project copy. The shared per-user
  cache (`~/.velo/cache`) is now only an immutable download source, so
  a slow connection still downloads each package once, but changing
  or deleting it cannot break an installed project — and copying the
  project folder copies its dependencies with it, so the copy builds
  and runs offline with no `add`/`install` step. Existing projects
  migrate on the next `install`/build: the package is copied from the
  shared cache (verified against the lock hash) with no network.
  Only a context with no `velo.toml` at all (a loose script) resolves
  `pkg:` imports from the shared cache directly.
  `add`/`install` print where each package lives
  (`installed velo-gpu @61bb036d in <project>/.velo/cache/61bb036d...`,
  or `cached ... in ...` on a project cache hit).
- New `velocodex add --global <alias>[@<ref>]`: installs a package
  into the shared per-user cache and records it as the active
  version for loose scripts with no `velo.toml`, in a global
  manifest (`~/.velo/velo.lock`, same pin format as a project
  `velo.lock`). No `velo.toml` is created or touched. The cache
  keeps every downloaded version under its SHA; the manifest makes
  exactly one version per name active, so two cached versions are
  never ambiguous — the last `add --global` wins, and re-adding an
  older ref makes that version active again. Nested `github:`
  dependencies are installed and pinned in the manifest too.
  Projects are unaffected: a project with a `velo.toml` always
  resolves against its own `.velo/cache`, never the global active
  version. Without an active version, a loose script still resolves
  a package when exactly one cached version provides it, and fails
  with an explicit `add --global` hint otherwise.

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
