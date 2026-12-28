# Contributing to Velocodex

Thanks for your interest. Velocodex is in Alpha Preview and moves fast; small,
focused changes with a reproducer are the easiest to review and merge.

## Ground rules

- One change per pull request. Describe the problem first, then the fix.
- Every bug fix needs a fixture or minimal program that failed before the fix.
- Language semantic changes (new builtins, changes to Float rounding or
  reduction order, memory-model rules) need discussion in an issue first.
- Keep modules focused: one file, one responsibility. Imports first,
  declarations after; import only what you use; no re-exports.
- All user-facing errors go through `Diag` + `die()` with a `VLE…` code; never
  `panic` on user input.

## Building and verifying

The compiler is self-hosting and must stay at a byte-identical fixpoint:

```sh
chmod +x assets/velocodex-linux-x64
./assets/velocodex-linux-x64 build source/main.velo -o /tmp/velocodex-gen1
/tmp/velocodex-gen1 build source/main.velo -o /tmp/velocodex-gen2
sha256sum /tmp/velocodex-gen2   # must match source/FIXPOINT-linux-x64.txt
```

If your change alters compiler output, the fixpoint binaries and records for
all three platforms (`assets/velocodex-windows-x64.exe`, `assets/velocodex-linux-x64`,
`assets/velocodex-linux-arm64`, `source/FIXPOINT*.txt`) must be regenerated
and included in the same pull request. Build with the canonical relative path
`source/main.velo` from the repository root so embedded source paths match.

Set `VELOCODEX_NO_CACHE=1` when switching between compiler binaries so a stale
incremental cache cannot fake a pass.

CI rebuilds the compiler from the committed bootstrap on Linux and Windows and
checks the fixpoint hash plus the examples. A red fixpoint check means the
committed binaries no longer match the source.

## Commit messages

Short imperative subject with a scope prefix, e.g.
`fix(x64): str_buf grow updates handle data`. Explain the root cause in the
body when it is not obvious from the diff.
