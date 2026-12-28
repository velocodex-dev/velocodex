# Memory tier audit suite

Fixtures and findings for the AutoTier reclaim paths (`frame`, `loop`,
`region`, statement scratch) and for manual memory (`[unlock-memory-partial]`, `-unlock-safety`,
`// unlock-memory`).

Run it:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\run-memory-smoke.ps1
```

Each `tests/memory/<name>.velo` is built with `--explain-memory` and run. The
runner normalizes printed arena addresses (`addr <decimal>`) to first-seen
ranks (`A0`, `A1`, ...) so a golden file records reuse-versus-growth without
depending on ASLR. Sidecar metadata:

| File | Meaning |
|---|---|
| `<name>.flags` | extra build flags, one per line |
| `<name>.buildfail` | required text when the build must fail |
| `<name>.code` | expected exit code (default 0) |
| `<name>.stdout` | expected normalized stdout |
| `<name>.stdout.arm64` | ARM64-Linux override for `.stdout` when the fixture measures a layout-dependent delta |
| `<name>.stderr-contains` | required stderr text |
| `<name>.tiers` | required substrings of the `--explain-memory` output |
| `<name>.xfail` | known bug: mismatch is reported as known-bug, a pass is XPASS (failure) |

Current result: **43 checks passed, 0 known bugs** (dijalankan dengan `tools/run-memory-smoke.ps1`).

## What the fixtures prove

| Fixture | Behaviour |
|---|---|
| `frame_scalar` | Int-returning closed function reuses its frame address across calls |
| `frame_capture_addr` | storing a fresh value into a caller container refuses frame reclaim |
| `frame_str_return` | compacted managed return keeps its content across calls |
| `frame_struct_return` | recursive field compaction keeps struct content correct |
| `frame_str_ret_addr` | a managed return neutralizes the frame checkpoint (no reclaim) |
| `loop_addr` | iteration-local array is reclaimed every iteration |
| `loop_store_outer_addr` | fresh value stored in an outer container refuses loop reclaim; values stay correct |
| `loop_helper_pure_addr` | non-capturing helper does not block reclaim |
| `loop_helper_capture_addr` | capturing helper blocks reclaim through its escape summary |
| `closure_scope_addr` | closure outside/inside a loop does not disable loop checkpoints; local closure records are reclaimed |
| `loop_array_buffer_addr` | array element buffer (not just the arena handle) is reused every loop iteration on x64 and ARM64 |
| `loop_push_local_addr` | push into a loop-local array stays reclaimable |
| `loop_continue_restore` | `continue` restores the watermark |
| `loop_match_binding` | match payload binding stays iteration-local |
| `loop_tuple_bind` | tuple binding stays iteration-local |
| `loop_nested_addr` | nested loop checkpoints reuse the same address |
| `for_loop_addr` | for-in loop watermark works |
| `loop_cleanup_addr` | a `cleanup` action no longer blocks loop reclaim (F5) |
| `region_addr` | sibling regions reuse the same address |
| `region_outer_addr` | unproven region (store to outer) does not rewind and stays readable |
| `region_break_addr` / `region_continue_addr` | break/continue unwind the region checkpoint |
| `region_nested_addr` | nested regions restore LIFO: `A0 A1 A0` (F4) |
| `region_in_loop_addr` | region inside a loop reclaims once per iteration |
| `region_capture_addr` | region handing a fresh value to a capturing helper refuses reclaim |
| `stmt_scratch_delta` | statement scratch reclaims a discarded literal (delta 56 x64 / 24 ARM64 = one block; print `stmt-scratch yes` on both) |
| `manual_basic` | alloc/store/load/memcpy/memset/free round trip |
| `manual_realloc` | realloc keeps `min(old, new)` payload bytes on grow and shrink |
| `manual_unlock_ok` | directive + `-unlock-safety` allows raw access outside `[unlock-memory-partial]` |
| `manual_no_directive` / `manual_cli_no_directive` / `manual_directive_no_cli` / `manual_directive_late` | every missing half of the unlock contract is rejected with VLE4901 |
| `manual_double_free` | double free panics (`invalid or double free`, exit 70) |
| `manual_null` | null dereference panics (exit 70) |
| `manual_uaf_read` | use-after-free READ is not detected (only null is checked) |
| `manual_free_noop` | `@free` mengembalikan blok <=127 B ke bin exact-size dan `@alloc` berikutnya memakai ulang blok itu (`reuse yes`) di x64 dan ARM64 |
| `manual_alloc_only` | alloc/free need neither `[unlock-memory-partial]` nor the unlock directive |
| `enum_return_alias` | fat-enum return stays valid across later calls (was F1) |

## Findings

### F1 (high, wrong code) fat-enum returns are frame-reclaimed without compaction - FIXED

`cgManagedTy` (back/x64/cg/types.velo:23) does not classify enums as managed,
so `cgFrameOk` accepts a function returning a payload enum. The record is
allocated by `.struct_new` inside the frame, is never compacted, and the
epilogue restores the arena cursor. The caller keeps a dangling handle.

Reproduction (tests/memory/enum_return_alias.velo):

```
e0 A 2      <- expected "e0 A 0"
e1 B        <- expected "e1 B s1"
```

`e0` and `e2` land on the same address; `e2` overwrites `e0`'s payload.
Fix direction: reject returns that may carry an arena pointer outside the
compacted set (fat enum at minimum, ideally any type containing one).

### F2 (medium, misleading verdict) managed returns never actually reclaim the frame - PARTIAL

After `cgCompactValue`, `cgEmitFnInner` stores the *current* cursor back into the
checkpoint slot (back/x64/cg/stmt.velo) and then restores it. The restore is a
no-op, so nothing allocated by the frame is reclaimed even though
`--explain-memory` says `frame+compact`.

What changed: the compaction now starts at the checkpoint watermark whenever
the returned payload has no nested arena handle to read back: `Str`, arrays of
Int/Bool/Float, and structs/tuples with no arena pointer at all. Those own only
their own block (an array element buffer lives on the system heap), so copying
down cannot overtake an unread source. `frame_arr_scalar_delta`,
`frame_struct_scalar_delta`, and `frame_tuple_scalar_delta` all measure delta 40-56
/ yes. Tuples also got their exact block size in the copier (24 + 8*n instead of
the array handle's 56). The
full down-copy for composite returns was tried and rejected: the destination can
overtake field sources that the recursive walk still has to read, which produced
`b7/b7` instead of `a7/b7` and then `panic: arena exhausted` (the struct copy at
the watermark overwrote an early field block). Composite returns therefore keep
the historical up-copy and stay retained; fixing them needs a separate
destination space or a source-preserving traversal. ARM64 applies the same
policy with its own record layout (`[len][cap][data]` boxes): leaf payloads
down-copy to the frame watermark (`frame_arr_scalar_delta` is delta 24 there now
that array element blocks live in the buffer allocator), composites up-copy above
the cursor, and frame_tuple_scalar/struct_scalar match the x64 goldens.

### F3 (medium, claimed tier missing) statement scratch is not implemented - FIXED on x64 and ARM64

`design`/README and the selfhost README describe statement scratch for
expression statements and `discard`. No code allocates a checkpoint for
`N_EXPR`/`N_DISCARD`: `stmt_scratch_delta` measures 112 bytes between two array
literals separated by `discard [2]`, i.e. two full blocks, not one.

Fix: both backends now save/restore a statement checkpoint behind the same
escape proof as loops (`stmt_scratch_delta` prints `delta 56` on x64 and
`delta 24` on ARM64, each one block / `stmt-scratch yes`). The earlier ARM64
disablement was a miscompile symptom; with the checkpoint slots counted before
emission and the proof depth wired, the ARM64 compiler rebuilds and self-compiles
cleanly. `stmt_scratch_delta` keeps two discarded literals so the layout-dependent
block deltas stay distinguishable.

### F4 (low, missed reclaim) a region containing a region is never checkpointed - FIXED

`cgCpWalkStmt` has no `N_REGION` case, so the outer region proof fails.
`region_nested_addr` prints `A0 A1 A1`: the inner region reclaims, the outer one
does not. Adding `N_REGION` (walk its block) to the walker would fix it.

### F5 (low, missed reclaim) loops containing `region` or `cleanup` are never checkpointed - FIXED

Same missing walker cases (`N_REGION`, `N_CLEANUP`) make `cgLoopCpOk` return
false. `loop_cleanup_addr` shows the growth; a region inside a loop compensates
with its own checkpoint (`region_in_loop_addr`).

### F6 (low, diagnostic gap) `--explain-memory` hard-codes `stmts=0 regions=0` - FIXED

main.velo printed those fields as literals, so the two tiers that now emit
checkpoints were invisible in the diagnostic (both text and JSON). Both backends
now carry `nStmt`/`nRegion` counters incremented where a checkpoint is actually
emitted; `region_addr` reports `regions=4` and `stmt_scratch_delta` `stmts=8`.

### F7 (medium, false proof) `--mem=region` is a syntactic census, not a reclaim proof - FIXED

`regionUnproven` only checked whether a site was recorded under a loop/region
flag, so a loop that is *not* checkpointed still counted as proven. Every site now
records `stProof` at emission time: 1 when an actually emitted checkpoint (frame
with a scalar return, loop, region, or statement) encloses it, 0 otherwise.
`--mem=region` consumes that flag, and the stale "backend retains the arena for
process lifetime" message was replaced. Reproduction that used to be accepted
(`loops=0`, `fn f: retained`) is now rejected; the stats suite's loop/region cases
still pass on x64 and ARM64.

### F8 (medium, leak) array element buffers are never reclaimed - FIXED

ADR-016 element buffers live outside the bump arena, so a checkpoint only
reclaimed the 32-byte handle. Measured on ELF x64, 1,000,000 iterations of
`let p = [i, i, i, i]` in a reclaiming loop once reached ~101,504 KB peak RSS
versus ~872 KB for an empty loop. Fixed with a 48-byte buffer header carrying
task/buffer list links, owner handle (+ promoted bit), and a monotonic lifetime
sequence; checkpoints save the sequence in their second slot and rollback frees
blocks newer than it (except promoted return handles), while ARM64 growth uses a
free-list allocator (`rtBumpBuf`). x64 PE 5,000,000 iterations now peak at ~3 MB
(vs ~305 MB before) and run faster; `loop_array_buffer_addr` locks the per-iteration
reuse on both targets. Threaded programs keep the documented retention fallback
because they have no checkpoints.

### F9 (low, documented limits) manual memory detection is partial - PARTIAL

`@free` used to be a no-op in the bump arenas. In manual mode on x64 it returns
an exact-size block (<= 127 B) to reserved `.bss` bins with a lock-free CAS
push/pop, and ARM64 now mirrors it with 128 reserved global slots and LL/SC
(`aLdaxr`/`aStlxr`) push/pop, so the next `@alloc` of the same size reuses it
(`manual_free_noop` prints `reuse yes` on both). Double free and null are still
caught by the magic/null checks. A use-after-free read is still not detected --
after reuse the stale payload is the bin link, so `manual_uaf_read` still prints
`after 0` instead of the old value. `@memcpy` is `rep movsb` on x64 (no overlap
handling).

### F10 (low, checker bug) annotated tuple types are rejected - FIXED

`checkType` returns the literal string `"tuple"` for any parenthesized type
before the `isTuple` branch, so `dfn f() -> (Str, Str)` fails with
`VLE4001 return type mismatch: expected tuple, got (Str, Str)`. Inferred tuple
values work; annotations do not.

### F11 (low, checker gap) return-path analysis ignores `region`/`[unlock-memory-partial]` blocks - FIXED

`stmtReturns` has no `N_REGION`/`N_UNSAFE` case, so a function whose only return
is inside one of those blocks is rejected ("must return"). Reproduced while
writing the region-return probe; a trailing `return` works around it.

### F12 (low, tooling) `--emit-asm` can fail on a valid program - FIXED

`velocodex build probe_enum_stress.velo --emit-asm out.asm` aborted with
`asm: undecodable at +0x5b5` even though the program builds and runs. The
decoder subset did not cover every instruction the emitter can produce.

Fixed by adding the missing forms to `back/x64/decode.velo`: `CMP r8, r/m8`
(with SIB index), `LOCK CMPXCHG`/`LOCK XADD`, `PAUSE`/`NOP`, `CLD`/`STD`,
`MFENCE`, `RDTSC`, `SYSCALL`, and the SSE forms `MOVSD`, `MOVQ`, `CVTSI2SD`,
`CVTTSD2SI`, `UCOMISD`, `SQRTSD`, `ADDSD`, `MULSD`, `SUBSD`, `DIVSD`, `ANDPD`
(plus 8-bit register naming in `rmText`). Every one of the 130 codegen fixtures
now renders a full listing, and `--emit-asm` on the 2.4 MB compiler itself
completes (28 MB listing).

### F14 (high, wrong code, found while fixing F3) `maxloc` growth during emission shifted frame temporaries - FIXED

Hidden checkpoint slots used to increment `f.maxloc` while a function body was
being emitted, but `cgTmp` addresses temporaries relative to `f.maxloc`. A match
subject stored in a temporary before a case body that grew `maxloc` (a loop,
region, or now statement scratch) was reloaded from a different slot in the next
case -- an access violation for `match` with a payload pattern in the first case.
Fixed by counting every hidden checkpoint slot in `cgCountStmt` (two slots per
checkpoint after the ADR-016 buffer-sequence addition: while, for, region,
expr/discard) so `f.maxloc` is final before emission;
`m_three` (a payload enum match) was the reproducer.

### F13 (info) ARM64 block sizes differ
`stmt_scratch_delta` prints 24 on linux_arm64 versus 56 on x64. Both apply
statement scratch; the delta difference is the arena/record layout (two discards
keep the layouts distinguishable), not a behaviour difference.

### F15 (high, wrong code, found while triaging F3's ARM fallout) PE stack commit skipped the guard page - FIXED

A function whose frame is larger than the committed stack region moves `rsp`
past the guard page in one `sub rsp, imm32`, so the next store faults instead of
growing the stack. The PE writer committed only 4 KiB of stack, and `agEmitRt`
has a ~29 KiB frame: the compiler crashed with an access violation at
`agEmitRt` entry (`PUSH rbx`, `rsp` below the mapped stack) whenever it generated
ARM64 code that needed the string runtime. A minidump captured with procdump
(no debugger installed) showed `RSP=0x148408` outside every mapped range and the
fault address `0x148400`; patching `SizeOfStackCommit` to 1 MiB made the same
build succeed. Fixed in the PE writer: 8 MiB stack reserve, 1 MiB commit
(`back/pe/exe.velo`, `back/pe/image.velo`). This affected every compiled PE
program with a frame larger than the committed stack, not just the compiler.

## Cross-target check

The address/region/loop fixtures were built for `linux_x64` and `linux_arm64`
and run under WSL and qemu-aarch64. Outputs matched the PE goldens for every
fixture (including `region_break_addr`, `region_nested_addr`, `loop_store_outer_addr`)
except layout-dependent F13 rows: ARM64 `frame_arr_scalar_delta` measures delta 24
(56 on x64) because array element blocks live in the buffer allocator, and
`stmt_scratch_delta` is 24 (56 on x64); both carry `.stdout.arm64` overrides.
The scalar struct/tuple goldens are identical (delta 40) on both targets,
`loop_array_buffer_addr` confirms array element buffer reuse on both, and
`manual_free_noop` now prints `reuse yes` on both. The manual panic fixtures exit
70 with the same messages on both targets. The task-loop probe also shows loop
reclaim working inside a task's own arena (addresses repeat), and each task spawn
copies its arguments into that per-task arena (pointer at `TK_OFF_ARGP`).

## Cost

ELF x64, 1,000,000 iterations, `/usr/bin/time -v`, median of 3:

| Program | Peak RSS | Wall |
|---|---|---|
| empty loop | 872 KB | ~0 s |
| `"x" + str(i)` local (loop checkpoint) | **840 KB** | 0.06 s |
| `"x" + str(i)` pushed to outer (no checkpoint) | **77,696 KB** | 0.09-0.13 s |
| `[i,i,i,i]` local (loop checkpoint) | **764 KB** | 0.01 s |
| `[i,i,i,i]` pushed to outer (no checkpoint, retained) | **retained** (~118 MB before) | ~0.05 s |

Reclaim costs nothing measurable in time and removes the arena growth; local
array buffers are now freed/reused with the loop checkpoint (F8 fixed), while the
outer-pushed row remains a fail-closed retention case because that loop has no
checkpoint.

### F16 (medium, unsound rollback, found during the goal) region/statement checkpoints ignored the threaded rule - FIXED

`cgFrameOk` and `cgLoopCpOk` already refuse to checkpoint when a program uses
`@thread_spawn`/`@thread_create`, because rolling one thread back over blocks
another thread allocated is unsound. The region and statement tiers did not
check it. `threaded_region_addr` proves the fix: two sibling regions in a
thread-spawning program used to print the same address (A0 A0); now they grow
(A0 A1). Side effect worth knowing: the scan marks a program threaded when the
intrinsic appears anywhere in the graph, so the compiler itself counts as
threaded (it embeds the thread runtime) and never checkpoints itself --
self-compile dropped to ~478 ms after this change.

### --check-mem (new diagnostic, not a finding)

`velocodex build <file.velo> --check-mem` poisons every arena byte a checkpoint
reclaims (`0xA5` on both backends) before writing the watermark, so a use of
reclaimed memory reads an obvious value instead of stale data. It is off by
default and costs nothing when off: the fill code is emitted only when the flag
is set. Verified on a proven loop (`loop_addr` runs unchanged with poisoning on)
and on ARM64 by reading a discarded statement block (`0xA5A5...` instead of the
old header), as well as on the std-linked probe: it still crashes with path bytes
in `r12/r14/r15`, which means the corrupted block was reclaimed *and reused* (or
overwritten by an out-of-bounds copy) rather than simply read stale.

## Status summary

| Finding | State |
|---|---|
| F1 fat-enum return | fixed |
| F2 managed-return frame reclaim | partial on both backends (x64+ARM64 inline compaction; pointer-free payloads reclaim, nested handles up-copy and stay retained) |
| F3 statement scratch | fixed on x64 and ARM64 |
| F4/F5 nested region / cleanup walker | fixed |
| F6 explain counters | fixed |
| F7 `--mem=region` proof | fixed |
| F8 array element buffers | fixed (buffer list + sequence/owner rollback) |
| F9 manual-memory detection | partial (`@free` reuses on x64+ARM64; UAF read still undetected) |
| F10 tuple annotation | fixed |
| F11 return-path inside region/manual | fixed |
| F12 `--emit-asm` decoder coverage | fixed |
| F13 ARM64 block size | info only |
| F14 `maxloc` shifted temporaries | fixed |
| F15 PE stack commit / guard page | fixed |
| F16 region/statement in threaded programs | fixed |

F8 is fixed without moving element buffers back into the arena: ADR-016 buffers
keep their growth/aliasing contract, while a 48-byte header links them into a
buffer list and carries a lifetime sequence plus owner/promoted bit. Checkpoints
save the sequence in their second slot and roll back newer buffers (except
promoted returns) on both x64 and ARM64.

## Other checks

- `--stats=alloc`: `alloc-sites: total=N` equals the number of `site` lines.
- `--explain-memory=json`: every emitted line parses as one JSON object.
- there is no RC flag (reference counting was removed together with its argument; it is not a CLI option);
  `--check-mem` adalah flag build yang diterima compiler selfhost dan berlaku di x64 + ARM64.

## Desain yang sudah dinilai

- **F8 - buffer elemen array (FIXED).** Implementasi: header 48 B (task list,
  buffer list, owner|promoted, sequence) + free-list ARM64; checkpoint menyimpan
  sequence di slot kedua dan rollback membebaskan blok yang lebih baru kecuali
  owner promoted.
- **F2 return komposit.** Salinan ke watermark bisa menimpa sumber field yang belum dibaca. Perlu ruang tujuan terpisah (semispace) atau forwarding table; bukan perubahan kecil. x64 dan ARM64 sama-sama memakai up-copy untuk komposit ini.
- **Statement scratch ARM64 (FIXED).** Sekarang aktif di kedua backend; checkpoint
  statement memakai dua slot (cursor + sequence) dan `cpDepth` menandai site
  yang terbukti.
- **F9 - memori manual (parsial by design).** Bin <=127 B dipakai ulang di x64
  (CAS) dan ARM64 (LL/SC, 128 slot); pembacaan use-after-free tetap tidak
  terdeteksi (hanya null/double-free magic yang dicek) dan butuh provenance
  tracking.
- **Parity memori ARM64 (selesai).** Frame/loop/region/statement reclaim,
  `--check-mem` poison `0xA5`, bin `@free`/`@alloc`, dan arena per-task (64 MiB
  PROT_NONE, arg disalin ke arena task, slot heap/buffer ditukar saat switch,
  arena di-munmap saat reap) sudah sama dengan x64; program `@thread_spawn`
  tetap retensi sampai exit.

## Investigasi crash probe std-linked (ringkasan)

Gejala: probe PE yang meng-import stdlib crash di `.str_cat` (`r9` berisi potongan
8-byte string path, `r12/r14/r15` juga). Diuji dan **ditolak** sebagai penyebab:
AutoTier (semua reclaim dimatikan sekaligus), promosi register, ringkasan escape,
down-copy `Str`, frame reclaim di `parse_int`/`trim`, dan `std:sort`/`std:str`
sendiri (semua fungsi dasar benar pada input nyata). Args buffer dan slot
saved-register tidak ditimpa (watchpoint hardware dengan kontrol positif).
Pemicu: dua pembacaan `args()` (`av[2]` ke `src`, `av[3]` ke `parse_int`);
literal pada salah satunya membuat normal. Akar masalah akhirnya ditemukan: `emitEnv` (dan `emitCwd`/`emitExePath`)
memakai frame 4224 byte sehingga buffer output 4 KiB tepat menempati 32 byte
shadow space yang wajib disediakan pemanggil Win64. Callee boleh menumpahkan
register nonvolatile ke shadow space, dan API menulis nilai environment ke buffer
yang sama - jadi `r14` kembali berisi potongan string `TEMP`. Diperbaiki dengan
frame 4256 byte (32 byte pemisah) di ketiga helper; probe std-linked kini selesai
normal. Embedded std sendiri selesai dan teruji (suite `embed-std`).
