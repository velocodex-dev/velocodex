# wasm32 Backend

The WebAssembly backend compiles Velocodex to `wasm32` modules for WASI
Preview 1:

```sh
velocodex build program.velo -t wasm32 -o program.wasm
```

This is the backend that lets the compiler itself run in the browser: the
self-hosting compiler builds to a single `compiler.wasm` with the standard
library embedded, and the playground and the one-click compiler download on
the project site run exactly that module.

## Modules

| File | Responsibility |
|---|---|
| `state.velo` | Backend state, diagnostics, locals, string pool |
| `bytes.velo` | LEB128, names, vectors, sections |
| `isa.velo` | Instruction emission |
| `expr.velo` | Expression code generation and calls |
| `stmt.velo` | Statements and control flow |
| `rt.velo` | Bump heap, strings, float formatting, panic handling |
| `agg.velo` | Arrays, structs, tuples, enums, closures, manual-memory intrinsics |
| `module.velo` | Section assembly and program emission |
| `build.velo` | Adapter into the build pipeline |

## Design

Values use a uniform `i64` representation on the wasm operand stack: `Float`
is the `f64` bit pattern, `Bool` is normalized to 0/1, and strings and
aggregates are pointers into linear memory managed by a bump heap. Dead
functions are eliminated at emission time, so a hello-world module is
252 bytes.

The host ABI is standard WASI Preview 1 (`fd_write`, `proc_exit`, arguments,
environment, clock, and random), so modules run under Node, wasmtime, wasmer,
and in the browser through a small WASI shim. Deep equality (`equal`/`same`)
matches the native backends, including `NaN != NaN`.

## Scope

The wasm target covers the core language and standard library. Tasks,
threads, networking, subprocesses, and native image formats are not targeted
on wasm; they need host imports beyond standard WASI and fail closed with an
honest error instead of silently misbehaving.

## License

Dual-licensed under MIT or Apache-2.0, at your option. See `LICENSE-MIT` and
`LICENSE-APACHE` in the repository root.
