# Compiler Source

Velocodex is 100% self-hosting. The compiler and its tooling are written in
Velocodex (`.velo`) and compile themselves to a byte-identical fixpoint on
Windows x64 (PE32+), Linux x64 (ELF64), and Linux ARM64 (ELF64). The same
source also builds the experimental `wasm32`/WASI backend, which is how the
compiler runs in the browser.

There is no C, no LLVM, and no external linker, assembler, or runtime in the
build. The bootstrap binaries in `assets/` are the official seeds, and CI
verifies on every push that a seed compiles this source into a compiler that
compiles itself byte-for-byte.

## Layout

| Path | Responsibility |
|---|---|
| `core/` | Diagnostics (`Diag`), string/hex helpers, float conversion, intrinsic table |
| `front/lex/`, `front/parse/`, `front/ast/` | Lexer, indentation-based parser, flat AST arena |
| `front/load/` | Module graph, private-symbol linker, embedded standard library facade |
| `front/check/` | Symbol tables, scopes, type checking, manual-memory checks |
| `front/fmt/`, `front/doc/`, `front/lsp/` | Formatter, documentation generator, language server |
| `front/project/` | `velo.toml`/`velo.lock`, path and GitHub dependencies |
| `front/bridge/` | `.veloi` manifests, generated wrappers, PE/ELF exports |
| `back/x64/` | x86-64 encoder, code generation, runtime, decoder |
| `back/pe/` | PE32+ writer and sidecar files |
| `back/elf/` | Static and dynamic ELF64 writer |
| `back/arm64/` | ARM64 encoder, code generation, runtime, ELF image, decoder |
| `back/wasm/` | `wasm32`/WASI backend (see its README) |
| `back/common/` | Reclaim analysis, dead-function elimination, census, reporting |
| `main.velo` | CLI entry point |

## Architecture

The pipeline is direct: lex, parse and load imports depth-first into one flat
AST arena, link private symbols, lower scalars, check types and manual memory,
then generate code straight from the arena. There is no general-purpose IR.

Compiler state is explicit. Each stage owns a struct of parallel arrays and
passes it along; there is no scattered global state. Diagnostics use a single
`Diag` sink and the first error wins, reported as
`path:line: error[VLE...]: message` or as JSON.

Memory is AutoTier: a bump arena with checkpoint reclaim. By design there is
no tracing garbage collector, no reference counting, and no mandatory borrow
checker or lifetime annotations, so latency stays deterministic with no
collector pauses, safepoints, or write barriers. Manual memory is available
through `[unlock-memory-partial]`, `@alloc`, and `@free` when a program needs
explicit control.

Runtime helpers (strings, arrays, files, processes, tasks, networking, panic
handling) are emitted only when used, which keeps small programs small: hello
is 4,096 bytes on Linux x64 and ARM64, 3,584 bytes on Windows, and 252 bytes
as wasm.

## Building from source

Use a seed binary from `assets/` to build the compiler:

```sh
./assets/velocodex-linux-x64 build source/main.velo -o velocodex
./velocodex --version
```

On Windows, use `assets/velocodex-windows-x64.exe` the same way. Building the
resulting compiler again from the same source must produce a byte-identical
binary; that fixpoint is the project's core correctness gate and runs in CI
for Linux x64, Windows x64, and Linux ARM64.

## Tests

The test suite lives in `tests/` (compiler, memory, ARM64, wasm, codegen, and
bridge fixtures). The bootstrap drill in `tools/run-bootstrap-drill.ps1`
exports a clean tree and proves that the committed seed alone, with no other
toolchain, rebuilds the compiler to the recorded fixpoint.

## Development rules

- One file, one responsibility; keep modules focused.
- Imports first, declarations after; import only what is used; no re-exports.
- No new global state; put fields on the struct that owns the stage.
- All user-facing errors go through `Diag`; never panic on user input.
- Add a fixture or probe for every bug before calling it fixed.
- Keep the fixpoint byte-identical and hello at its current size, or explain
  the change in the commit.

## License

Dual-licensed under MIT or Apache-2.0, at your option. See `LICENSE-MIT` and
`LICENSE-APACHE` in the repository root.
