# Self-host Velocodex

> Catatan rilis: dokumen internal ini merujuk suite `tests/`, gate
> `tools/build-selfhost.ps1`, dan arsip `bootstrap/` yang **tidak** termasuk
> dalam tree source ini. Dari clone bersih, verifikasi yang tersedia adalah
> bootstrap fixpoint (lihat README root dan CI) dan
> `tools/run-bootstrap-drill.ps1` di Windows.

Compiler dan tooling yang ditulis dalam Velocodex `.velo`: membaca sumber, memeriksa,
meng-compile, dan menulis biner native tanpa linker/assembler/runtime eksternal.
Compiler mencapai fixpoint byte-identik pada `windows_x64` (PE32+), `linux_x64`
(ELF64 static/dynamic), dan `linux_arm64` (ELF64 static), plus backend `wasm32` minimal
eksperimental (`back/wasm/`).

Biner fixpoint yang di-commit (`velocodex.exe`, `velocodex-linux-x64`,
`velocodex-linux-arm64`) adalah bootstrap resmi dan tercatat di `FIXPOINT*.txt`.
Seed Go dan `bootstrap/velocodex.exe` lama sudah dipensiunkan dari gate; oracle
differential adalah `bootstrap/prev-fixpoint.exe` yang diarsipkan gate.

## Lapisan

| Path | Tanggung jawab |
|---|---|
| `core/` | `Diag` (sink error), helper string/hex, konversi float 128-bit, tabel intrinsik |
| `front/lex/`, `front/parse/`, `front/ast/` | lexer (token, kolom, f-string, triple string), parser (header ber-`:`), arena AST datar |
| `front/load/` | graf modul (normalisasi, dedupe, siklus, alias), linker prefix privat, facade std tertanam |
| `front/check/` | tabel simbol, scope, tipe, pemeriksaan statement/ekspresi, unlock-memory |
| `front/fmt/`, `front/doc/`, `front/lsp/` | formatter token-based, generator dokumentasi, language server |
| `front/project/` | `velo.toml`/`velo.lock`, dependency path + GitHub + registry alias |
| `front/bridge/` | manifest `.veloi`, wrapper generated, export PE/ELF, probe, lock FNV |
| `back/x64/` | encoder x86-64, codegen (`cg/`), runtime (`rt/`), decoder, dis/asm |
| `back/pe/` | penulis PE32+, layout, sidecar `.velomap`/`.velosrc`/`.velobytes`, pembaca |
| `back/elf/` | penulis ELF64 static + dynamic (`--interp`/`extern`) |
| `back/arm64/` | encoder, `cg/` modular (`state`, `types`, `equal`, `expr`, `intrinsic`, `call`, `match`, `stmt`, `emit`; facade `cg.velo`), `rt/` modular (`layout`, `core`, `heap`, `str`, `arr`, `file`, `float`, `process`, `task`, `panic`, `chan`, `net`; facade `rt.velo`), image ELF, sidecar, reclaim, decoder |
| `back/wasm/` | backend wasm32 minimal eksperimental (subset Int/Bool/Str literal, control flow) |
| `back/common/` | `reclaim.velo` (analisis checkpoint), `dfe.velo`, `census.velo`, `report.velo` |
| `main.velo` | entry point CLI |

## State utama

- `Diag`: `failed`, `code`, `msg`, `line`, `path`, `starts`, `paths`, `next`, `json`,
  `quiet`. Setiap modul mendapat rentang baris di satu ruang baris datar; error pertama
  menang dan mencetak `path:line: error[VLE…]: msg` (atau JSON `ok/diags`).
- `Lex`: `src`, `pos`, `ntok`, token arrays (`tk`/`tv`/`tl`/`tc`), `diag`, `base`.
- `Ast`: arena datar node (`tag`, `na`/`nb`/`nc`/`nd`/`nx`/`nn`/`nt`, baris/kolom, flag
  `nflag` termasuk unlock, `npub`, daftar capture closure `capName`/`capTy`/`capNext`/`ncap`).
- `Parse`: `lex`, `ast`, `diag`, `mod`, `dir`, `curf`, daftar const untuk substitusi.
- `Mod`: daftar file/import/alias, stack siklus, rentang unlock, std tertanam.
- `Chk`/`Sym`/`Vars`: tabel simbol, fungsi, tipe, scope, dan pemeriksaan flow.
- `Cg` (x64) dan `AGCG` (ARM64): kode, label/fixup, tabel fungsi/const/struct/enum,
  runtime helper on-demand, census alokasi, dan state reclaim per fungsi.
- `Fn`/`AGFn`: frame, lokal/temp, slot checkpoint, label loop/region, cleanup scope.

State ditulis per tahap dan dioper sebagai parameter; tidak ada state global yang
tersebar. `Diag` dibagikan oleh lexer/parser/checker/codegen.

## Bahasa dan modul (ringkas)

- Blok memakai indentasi dan **header wajib ber-`:`** (`dfn f() -> Int:`, `if x:`,
  `elif y:`, `else:`, `while x:`, `for i in a..b:`, `match v:`, `case X:`, `region:`,
  `[unlock-memory-partial]:`, `extern "lib":`). Tanpa `:` = `VLE2001`.
- `import "path"` harus sebelum item non-import (`VLE2007`); path relatif terhadap file
  pengimpor; `.velo` opsional; dinormalisasi dan dedupe; siklus/import hilang `VLE6001`.
  `import "x" as m` memberi akses qualified `m.f`; nama publik tanpa awalan `_` atau
  dengan `pub` (`pub dfn _helper()` mengalahkan privat `_`). Linker memberi prefix
  `_v<idx>__` hanya untuk nama yang bentrok; plain import yang membawa dua nama bentrok
  `VLE3201`.
- `std:<nama>` diselesaikan ke `std/<nama>.velo` jika ada, fallback ke sumber std yang
  disematkan di trailer biner compiler (bekerja tanpa folder `std/`). `pkg:<dep>[/sub]`
  memakai `velo.toml` proyek dan cache `.velo/cache/<sha>/`.
- Manual memory: header `[unlock-memory]` di modul + flag `-unlock-memory` (atau bagian
  `[unlock-memory]` di `velo.toml`), direktif `[unlock-memory-partial]` tanpa `:` di dalam
  blok, dan blok `[unlock-memory-partial]:` yang tidak butuh flag. Keyword lama `unsafe`
  ditolak `VLE2003`.
- Bahasa saat ini mencakup `Int`/`Float`/`Bool`/`Str`/`Ptr`/`Unit`, array, tuple, struct,
  enum unit + payload, `match` + payload binding, `elif`, `pub`, `const` (termasuk array),
  f-string, triple-quoted string, closure anonim `dfn(...) -> T` capture-by-value
  (x64+ARM64), `cleanup`, `region`, intrinsik manual, FFI `extern` (PE + ELF x64 + ELF ARM64 dinamis), serta
  standard library 28 modul.

## Codegen dan runtime

- **x64:** PE32+ (`windows_x64`) dan ELF64 static/dynamic (`linux_x64`); encoder manual,
  register promotion lokal, fast path loop/len-guard, DFE, TCO self-tail-call (≤6 argumen),
  closure anonim (record arena `[fnptr, capture...]`, hidden env arg rcx), FFI eager resolution
  (`LoadLibraryA`/`GetProcAddress` atau `dlopen`/`dlsym`).
- **ARM64:** ELF64 static (`linux_arm64`); bahasa inti, stdlib, closure anonim
  (record box `[len,cap,data]`, hidden env x0), inline compaction managed return
  (leaf down-copy, komposit up-copy), TCO self-tail-call (≤8 argumen),
  thread/task/net/channel, statement scratch, `--check-mem` poison, bin `@free`,
  dan arena per-task. `extern` didukung lewat ELF dinamis (slot GLOB_DAT terisi
  loader saat startup; `--interp` memilih loader aarch64); `@dlopen/@dlsym`
  memanggil loader aarch64 sungguhan (libc musl/glibc dipilih dari interp);
  `@call_ptr` mendukung argumen register + stack AAPCS64 tanpa batas 8.
- **Memory (by design: no GC, no RC):** bump arena + reclaim AutoTier
  (`frame`/`loop`/`stmt`/`region`), tanpa jeda collector/safepoint/write barrier/atomics.
  Retensi nilai tak terbukti sampai exit adalah fallback konservatif saat ini, bukan
  solusi final — reclaim lebih presisi tanpa GC/RC masih dikembangkan. Konstruk manual
  tersedia bersama reclaim otomatis (bukan pilihan mode global). x64 dan ARM64 menerapkan
  frame compaction untuk managed return (leaf down-copy, komposit ber-handle up-copy/
  retained) dan statement scratch. Closure memakai aturan proof yang sama
  di x64+ARM64: record closure lokal yang tidak escape ikut di-reclaim bersama frame/loop,
  sedangkan closure yang escape atau dipanggil tidak langsung tetap fail-closed (retained).
  `--check-mem` menulis poison `0xA5` di x64+ARM64; `--mem=region` menolak build
  bila ada site tanpa checkpoint; tidak ada flag RC (reference counting sudah dihapus).
  Handle array 32 B di arena, buffer elemen di luar arena (x64 heap/free-list, ARM64
  descending allocator/free-list) dengan header 48 B + daftar buffer + sequence/owner;
  checkpoint non-threaded mereclaim buffer handle baru (kecuali return promoted),
  program threaded tetap menahan sampai exit (ADR-016); alias berbagi handle, `slice`
  menyalin. Task kooperatif memakai arena per-task di kedua backend (arg disalin ke
  arena task); bin manual `@free` <=127 B parity di kedua backend.
- **Runtime helper** (string, array, file, process, spawn, net, task, panic, div check,
  arena) hanya dipancarkan bila dipakai; program kecil tetap kecil (`hello` 3.584 B).

## CLI yang dipakai sehari-hari

```
velocodex lex|parse|check|build|run <file.velo|dir> ...
velocodex dis <image|hex|velobytes> [--map ... --src ...]
velocodex fmt [-w|--check] <file.velo>
velocodex doc [<file>|<dir>|<project>] [-o out.md]
velocodex lsp
velocodex new <name> | lock | add | remove | install
velocodex bridge init|build|sync|check|clean ...
```

Build mendukung `-t windows_x64|linux_x64|linux_arm64|wasm32`, `--elf`, `--interp`,
`--emit-map`/`--emit-src`/`--emit-bytes`/`--emit-asm`, `--check`/`--json`,
`--check-manual=off|warn|error|strict` (`check` default `warn`; `build`/`run` default `off`; `strict` adds interprocedural free/escape/returned-ownership/param-alias summaries),
`--mem=auto|region`, `--check-mem`, `--explain-memory[=json]`,
`--stats=memory|alloc|time`, `-unlock-memory`/`-unlock-safety`. `run` membangun image
sementara di samping sumber/out temp, menjalankannya dengan argumen tambahan, lalu
menghapusnya; exit 66 bila sumber tidak ada.

## Build dan gate

`tools/build-selfhost.ps1`:

1. memeriksa semua `.velo` di `source/` terjangkau dari `main.velo`;
2. memverifikasi biner kanonik cocok dengan record platform (`FIXPOINT.txt` Windows,
   `FIXPOINT-linux-<arch>.txt` Linux);
3. mengarsipkan biner kanonik sebagai `bootstrap/prev-fixpoint.exe`;
4. membangun `gen1`/`gen2`/`gen3`; `gen2 == gen3` byte-identik dan cocok dengan record
   (gen1 dapat berbeda layout `.bss` bila konstanta layout berubah);
5. self-check compiler pada source sendiri, stub `--emit-stub` exit 42, large-text
   sintetis, validasi sidecar;
6. menjalankan differential dan 18 suite paralel (`velocity`, `codegen`, `differential`,
   `watchdog`, `extern`, `github`, `thread`, `task`, `project`, `fmt`, `lsp`, `doc`,
   `stats`, `memory`, `embed-std`, `wasm`, `fuzz`, `unlock`);
7. memeriksa census alokasi (`--stats=alloc`) dan budget waktu gate (default 30 s);
   `-NoTimingGate` melaporkan velocity tanpa menggagalkan CI, `-Perf` menjalankan
   benchmark compiler opsional.

`tools/run-bootstrap-drill.ps1` mengekspor HEAD ke direktori kosong dan membuktikan
bootstrap hanya dengan biner kanonik yang di-commit, tanpa Go/seed.

## Fixture

- `tests/selfhost/codegen/*.velo` + `expected/<nama>.stdout`/`.code` (146 positif);
  `unsupported/` (39) harus gagal `VLE…` tanpa output. `-Update` merekam golden memakai
  compiler referensi (`bootstrap/prev-fixpoint.exe`).
- `tests/memory/` (43) menguji golden alamat arena, frame/loop/region/statement scratch,
  manual memory, thread disable, `--mem=region`; sidecar `.flags`/`.buildfail`/`.tiers`/
  `.stdout.arm64`.
- `tests/compiler/positive` (64) + `negative` (245) untuk lex/parse/check/codegen.
- `tests/arm64/` (37), `tests/bridge/`, `tests/wasm/`.

## Aturan pengembangan

- Satu file satu tanggung jawab; jaga modul tetap fokus (inti rekursi codegen memang
  besar: `back/x64/cg/expr.velo`, `back/x64/cg/stmt.velo`, `back/arm64/cg/call.velo`,
  `back/arm64/rt/task.velo`, `back/arm64/rt/chan.velo`). Backend ARM64 memakai
  facade tipis `cg.velo`/`rt.velo` di atas submodul `cg/` dan `rt/`.
- Import dulu, deklarasi sesudahnya; import hanya yang dipakai; tidak ada re-export.
- Jangan tambah state global; taruh field di struct tahap yang memilikinya.
- Semua error pengguna lewat `Diag` + `die()`; jangan `panic` untuk input pengguna.
- Setelah mengubah source compiler, jalankan gate yang memperbarui record fixpoint
  ketiga platform dalam commit yang sama. Jangan mengandalkan `bootstrap/velocodex.exe`
  (seed lama) atau `seed/`.
- Tambahkan fixture/probe untuk setiap bug sebelum dianggap selesai.
