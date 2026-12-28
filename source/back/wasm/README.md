> Catatan: dokumen desain `design/11-wasm-selfhost.md` dan fixture
> `tests/wasm/` yang dirujuk di bawah tidak termasuk dalam tree source ini,
> dan daftar milestone M1–M10 adalah rencana historis — sebagian besar sudah
> terimplementasi (lihat "Status sekarang"). Perlakukan milestone sebagai
> arsip rencana, bukan status terkini.
# Backend wasm32 - status dan milestone

Backend WebAssembly eksperimental sudah berjalan: `velocodex build <file> -t wasm32 -o out.wasm`
menghasilkan modul yang valid dan dapat dieksekusi. Dokumen ini mencatat
permukaan yang sudah ada dan sisa milestone agar target wasm lengkap.

## Status sekarang

Modul (tidak ada monolith; jaga tiap file tetap kecil):

| File | Tanggung jawab |
|---|---|
| `state.velo` | `WG`, diagnostik, tabel local, string pool |
| `bytes.velo` | LEB128, name, vec, section, append |
| `isa.velo` | emitter instruksi |
| `expr.velo` | codegen ekspresi Int/Bool/Float dan call |
| `stmt.velo` | statement dan control flow |
| `rt.velo` | heap bump, string record/concat/itoa/parse/cmp, Float formatter %g, panic raw |
| `agg.velo` | array/struct/tuple/enum + matching, closure/indirect call, manual memory intrinsics, f32 |
| `module.velo` | perakitan section dan `wgProgram` |
| `build.velo` | adapter `wgBuildBackend` ke pipeline build |

AST tag yang ditangani: `N_ASSIGN N_BIN N_BLOCK N_BOOL N_BREAK N_CALL
N_CONTINUE N_DISCARD N_EXPR N_FOR N_FLOAT N_IF N_LET N_REGION N_RETURN N_STR
N_UNARY N_VAR N_WHILE`; `N_FN` top-level menghasilkan multi-fungsi user
(params/local bertipe, call/rekursi/forward ref). Nilai i64 seragam: Float =
bit f64 (`f64.reinterpret_i64` / `i64.reinterpret_f64`), Str = pointer record
`[len u32][bytes]` di linear memory dengan bump heap di alamat 16 (mulai
65536). Builtin: print/eprint/println/eprintln, exit, panic/assert, str
(Int/Bool/Float/Str), int (Int/Float/Str), float (Int/Float/Str), len(Str);
string concat `+` dan `==`/`!=`; format Float %g. Host ABI:
`wasi_snapshot_preview1.fd_write` dan `wasi_snapshot_preview1.proc_exit`.
Fixture: 17 file di `tests/wasm/` dijalankan host `tools/velo-wasi.velo`
(Velocodex, tanpa Node/JS) lewat `tools/run-wasm-smoke.ps1`.

Representasi nilai sekarang: semua nilai adalah `i64` di operand stack wasm; export fungsi user tersedia untuk embedder;
`Bool` dinormalkan ke `i64` 0/1; `Str` hanya literal (`i32` ptr + `i32` len ke
data segment).

## Milestone

Urut berdasarkan dependensi. Setiap milestone harus lulus suite `wasm` dan gate
penuh (fixpoint tiga platform) sebelum lanjut.

**M1 - Fungsi user.**
Model fungsi: parameter dan local `i64`, `return`, call, rekursi, mutual
recursion, referensi maju, hasil `Int`/`Bool`/`Unit`. Type section per
signature, function/code section multi-fungsi, export fungsi untuk embedder.
Modul: `module.velo` (tabel fungsi), `stmt.velo` (return, deklarasi),
`expr.velo` (call).
Uji: `fib(10) == 55`, `isEven/isOdd`, fungsi `Unit` dengan efek samping.

**M2 - String dinamis.**
Representasi `Str` di linear memory: header panjang di `-16`, payload, NUL.
Variabel `Str`, konkatenasi, slice, indeks byte, perbandingan, `str(Int)`,
`int(Str)`, print string dinamis. Butuh bump allocator string.
Uji: concat berantai, trim/split sederhana.

**M3 - Agregat.**
Array `[T]` (handle 32 B + buffer elemen di linear memory), struct inline,
tuple, index load/store, `push`/`pop`/`slice`/`make_array`, field access.
Uji: insertion sort kecil, struct dengan field campuran.

**M4 - Enum dan match.**
Enum unit (ordinal) dan fat (`[tag, payload]`), `match`/`case`, binding payload,
wildcard. Lowering dengan if-chain (br_table opsional).
Uji: enum payload + match bersarang.

**M5 - Control flow lengkap.**
`for` array dan range, `break`/`continue` dengan kedalaman `br` yang benar,
loop bersarang, `region`/`unsafe` sebagai blok, `cleanup`, `discard`, early
`return` di dalam blok.
Uji: port fixture loop/for/region yang relevan.

**M6 - Intrinsik dan runtime memori.**
`@alloc`/`@free`/`@realloc` di atas bump allocator linear memory,
`@load_u8/u16/u32/u64`, `@store_*`, `@memcpy`, `@memset`, `@addr`, `@pbits`,
`@pfrombits`, `@panic`, `@exit`, `@time_ns`, `@sleep_ms` (host atau WASI).
Uji: subset `tests/memory` yang tidak butuh OS.

**M7 - Profil WASI.**
Import `wasi_snapshot_preview1`: `fd_write`, `proc_exit`, `args_get`,
`args_sizes_get`, `environ_get`, `environ_sizes_get`, `clock_time_get`,
`random_get`. Implementasi itoa di wasm agar tidak bergantung host import
kustom. `_start` standar, berjalan di Node WASI dan Bun.
Uji: `hello` tanpa import kustom.

**M8 - Tooling dan diagnostik.**
Sidecar `--emit-map/--emit-src/--emit-bytes/--emit-asm` untuk wasm (atau pesan
unsupported yang eksplisit), `dis` untuk modul wasm, `--check`, `--json`,
`--explain-memory`/`--stats` (atau ditolak eksplisit), kode `VLE` yang konsisten,
dan validasi `WebAssembly.validate` pada setiap fixture.

**M9 - Gate dan dokumentasi.**
Fixture per fitur, runner Node (dan Bun bila tersedia), waktu gate tetap di
bawah 25 detik, spesifikasi target wasm di `design/02`, dan README diperbarui.

**M10 - Opsional: compiler subset di wasm.**
`check`/`fmt`/`doc` bisa dijalankan sebagai modul wasm via WASI. Self-host penuh
bukan target: compiler butuh spawn proses (`run_wait`), yang tidak ada di WASI.

## Non-goal

`task`, `thread`, `net`, `process`, GUI, dan image PE/ELF tidak ditargetkan untuk
wasm (butuh host import di luar WASI standar). `@dlopen` hanya bisa lewat import
host kustom.

## Risiko dan keputusan terbuka

- **Model `Ptr`**: i32 (wasm32, linear memory 4 GiB) atau i64 (memory64). Usul:
  i32 sekarang, catat batasnya.
- **Trap vs panic**: wasm trap untuk div-by-zero/oob harus dipetakan ke pesan
  panic Velocodex yang konsisten.
- **Ukuran `Int`**: i64 tetap, walau wasm32 lebih murah di i32.
- **Frame besar**: wasm stack juga terbatas; perlu uji frame besar.
- **Ukuran modul**: string runtime dan codegen helper menambah ukuran; pantau
  lewat `tests/wasm` dan gate.
