<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/hero-dark.svg">
  <img src="assets/hero-light.svg" width="100%" alt="Velocodex - a native systems language with the feel of a script">
</picture>

<p>
  <a href="#why-velocodex">Why Velocodex</a> |
  <a href="#try-it-now">Try it</a> |
  <a href="#language-tour">Language</a> |
  <a href="#package-ecosystem">Packages</a> |
  <a href="#tooling">Tooling</a> |
  <a href="#documentation">Docs</a>
</p>

<p>
  <a href="https://velocodex.runs-on.dev/"><img src="https://img.shields.io/badge/Try_in_browser-4f5dff?style=for-the-badge" alt="Try in browser"></a>
  <a href="https://github.com/velocodex-dev/velocodex/releases"><img src="https://img.shields.io/badge/Release-0.4.0_Alpha-d97706?style=for-the-badge" alt="Latest release: 0.4.0 Alpha"></a>
  <a href="https://github.com/velocodex-dev/velocodex"><img src="https://img.shields.io/badge/Repository-0ea98f?style=for-the-badge&logo=github&logoColor=white" alt="Velocodex repository"></a>
</p>

</div>

**Velocodex** is a modern native systems language with the feel of a script and the output of a compiled language. Write clean, readable code, build a tiny standalone executable, and keep moving without waiting on a heavy toolchain.

> **Velocity Coding Experience** - the goal is not just light syntax, but velocity across the whole write-compile-run-edit-compile-run loop: fast to write, fast to compile, fast to run.

Currently in **Alpha** (`0.4.0`) - the compiler source is public in this repository.

**100% self-hosting - no C, no LLVM, no other toolchain.** The Velocodex compiler is written in Velocodex and builds itself.

## Why Velocodex

- **Fast to write** - indentation-based syntax, no braces, no semicolons, and expressive modern language features.
- **Fast to compile** - edits turn into native executables in milliseconds.
- **Fast to run** - small native binaries with no runtime install and no framework overhead. Hello world is 4,096 bytes.
- **Memory handled for you** - SpaceLaw is the one automatic memory system on every target. You write no memory-management code, and long-running or per-frame programs stay flat instead of growing frame after frame. Explicit manual control is there only when you deliberately opt in.
- **Proven velocity** - ranked first across 11 benchmark programs (1.27x geomean; measured on a shared VM), and the 0.4.0 compiler itself is about 4% smaller than the previous release.
- **Native everywhere** - build for Windows x64, Linux x64, and Linux ARM64.
- **Batteries included** - formatter, documentation generator, language server, package manager, and a complete standard library in one executable.

<img src="assets/terminal.svg" width="100%" alt="Running and building a Velocodex program in a terminal">

<img src="assets/divider.svg" width="100%" alt="">

## Try it now

Run code in the [browser playground](https://velocodex.runs-on.dev/), or install it on your machine.

<details>
<summary><b>Linux x64 / ARM64</b></summary>
<br>

```sh
curl -fsSL https://raw.githubusercontent.com/velocodex-dev/velocodex/main/install.sh | sh
```

</details>

<details>
<summary><b>Windows x64 (PowerShell)</b></summary>
<br>

```powershell
irm https://raw.githubusercontent.com/velocodex-dev/velocodex/main/install.ps1 | iex
```

</details>

The installer detects the platform, downloads the correct standalone binary, places `velocodex` on your user PATH, and verifies `velocodex --version`.

<details>
<summary><b>Direct download</b></summary>
<br>

| Platform | Asset |
|---|---|
| Windows x64 | [`velocodex-windows-x64.exe`](https://github.com/velocodex-dev/velocodex/releases/latest/download/velocodex-windows-x64.exe) |
| Linux x64 | [`velocodex-linux-x64`](https://github.com/velocodex-dev/velocodex/releases/latest/download/velocodex-linux-x64) |
| Linux ARM64 | [`velocodex-linux-arm64`](https://github.com/velocodex-dev/velocodex/releases/latest/download/velocodex-linux-arm64) |

No runtime, linker, or external package manager is required.

</details>

### Quick start

```sh
velocodex --version
velocodex new app
velocodex run examples/hello.velo
velocodex build examples/hello.velo -o hello
./hello
```

<img src="assets/divider.svg" width="100%" alt="">

## Language tour

A Velocodex program can be a single file:

```velo
struct User:
    name: Str
    age: Int

let users = [User("Ada", 36), User("Lin", 29)]
for user in users:
    println(f"{user.name} is {user.age}")
```

Language highlights:

- Clean indentation-based syntax with **Int**, **Float**, **Bool**, **Str**, **Unit**, **Ptr**, arrays, tuples, structs, enums, and function types.
- First-class functions and closures, including top-level function values.
- Pattern matching with payload bindings and ranges.
- Modules, package aliases, and clean `pkg:name` imports.
- Native libraries and bridge for Rust, Go, C, and custom C-ABI libraries.
- SpaceLaw automatic memory on every target - no memory code to write in ordinary programs, with explicit, scoped opt-in manual control when you mean it.
- Cooperative tasks, channels, OS threads, and synchronization tools.
- Cross-compilation to Windows x64, Linux x64, and Linux ARM64.

Explore the examples: [Hello world](examples/hello.velo), [Closures and collections](examples/closures.velo), [Safe cooperative tasks](examples/tasks.velo), [Files and JSON](examples/files.velo).

<img src="assets/divider.svg" width="100%" alt="">

## Package ecosystem

Click a category to see its packages. Add one with `velocodex add <name>`, add from GitHub or a local folder (`velocodex add github:owner/repo`, `velocodex add local:../shared shared`), then run `velocodex install`; every package is plain Velocodex, and the standard library ships with the compiler.

<details>
<summary><b>Web, networking and security</b></summary>
<br>

| Package | What it does |
|---|---|
| [`velo-web`](https://github.com/velocodex-dev/velo-web) | Routes, templates, JSON, cookies and a concurrent server |
| [`velo-http`](https://github.com/velocodex-dev/velo-http) | HTTP/1.1 subset |
| [`velo-crypto`](https://github.com/velocodex-dev/velo-crypto) | Cryptographic primitives and TLS 1.3 |
| [`velo-auth`](https://github.com/velocodex-dev/velo-auth) | JWT HS256 and auth helpers |

</details>
<details>
<summary><b>UI and terminal</b></summary>
<br>

| Package | What it does |
|---|---|
| [`velo-gui`](https://github.com/velocodex-dev/velo-gui) | Native Windows UI toolkit |
| [`velo-tui`](https://github.com/velocodex-dev/velo-tui) | Full-screen TUI toolkit |
| [`velo-terminal`](https://github.com/velocodex-dev/velo-terminal) | Rich-style terminal rendering |
| [`velo-cli`](https://github.com/velocodex-dev/velo-cli) | Command-line option parser |

</details>
<details>
<summary><b>Data and storage</b></summary>
<br>

| Package | What it does |
|---|---|
| [`velo-sqlite`](https://github.com/velocodex-dev/velo-sqlite) | SQLite bridge |
| [`velo-kv`](https://github.com/velocodex-dev/velo-kv) | Embedded key-value store |
| [`velo-csv`](https://github.com/velocodex-dev/velo-csv) | CSV parser and writer |
| [`velo-config`](https://github.com/velocodex-dev/velo-config) | Configuration loader |

</details>
<details>
<summary><b>Files, media and text</b></summary>
<br>

| Package | What it does |
|---|---|
| [`velo-image`](https://github.com/velocodex-dev/velo-image) | PNG decoding and encoding |
| [`velo-svg`](https://github.com/velocodex-dev/velo-svg) | SVG package |
| [`velo-markdown`](https://github.com/velocodex-dev/velo-markdown) | Markdown package |
| [`velo-archive`](https://github.com/velocodex-dev/velo-archive) | ZIP and TAR reading and writing |
| [`velo-compress`](https://github.com/velocodex-dev/velo-compress) | Deflate/gzip compression |

</details>
<details>
<summary><b>Utilities</b></summary>
<br>

| Package | What it does |
|---|---|
| [`velo-regex-adv`](https://github.com/velocodex-dev/velo-regex-adv) | Advanced regular expressions |
| [`velo-log`](https://github.com/velocodex-dev/velo-log) | Structured logging |
| [`velo-id`](https://github.com/velocodex-dev/velo-id) | UUID, ULID and random IDs |
| [`velo-watcher`](https://github.com/velocodex-dev/velo-watcher) | File watcher and hot reload |
| [`velo-simd`](https://github.com/velocodex-dev/velo-simd) | SIMD-style vector helpers |

</details>
<details>
<summary><b>Developer tools</b></summary>
<br>

| Package | What it does |
|---|---|
| [`velo-shell`](https://github.com/velocodex-dev/velo-shell) | Interactive REPL |
| [`velo-registry`](https://github.com/velocodex-dev/velo-registry) | Official package registry |
| [`velocodex-mcp`](https://github.com/velocodex-dev/velocodex-mcp) | MCP documentation server for AI |

</details>

<img src="assets/divider.svg" width="100%" alt="">

## Tooling

`velocodex` is a single executable containing the compiler, formatter, documentation generator, language server, and package manager.

| Command | What it does |
|---|---|
| `velocodex check` | Type checking and diagnostics |
| `velocodex run` | Build and run in one step |
| `velocodex build` | Standalone native executable (including cross-compilation targets) |
| `velocodex fmt` | Deterministic formatter |
| `velocodex doc` | Documentation generator |
| `velocodex lsp` | Language server for editors |
| `velocodex bridge` | Native library manifests, generated wrappers, and export checks |
| `velocodex add` / `install` / `lock` / `remove` | Package management |

A bundled **VS Code extension** adds syntax highlighting, smart indentation, snippets, diagnostics, hover, completion, semantic tokens, references, rename, and formatting. Download [`velocodex-vscode-0.4.0.vsix`](https://github.com/velocodex-dev/velocodex/releases/download/v0.4.0-alpha/velocodex-vscode-0.4.0.vsix) from the 0.4.0 release, then install it:

```sh
code --install-extension velocodex-vscode-0.4.0.vsix
```

<img src="assets/divider.svg" width="100%" alt="">

## Documentation

- [Language Guide](docs/language-guide.md)
- [Syntax Reference](docs/syntax-reference.md)
- [Format & Style](docs/format-style.md)
- [Native Libraries & Bridge](docs/bridge.md)
- [Packages & Standard Library](docs/packages.md)
- [Tooling Guide](docs/tooling.md)

**Documentation for AI:** use the native [Velocodex MCP server](https://github.com/velocodex-dev/velocodex-mcp) for full language, syntax, style, package API, and tooling docs.

## Building from source

The compiler is self-hosting and written in Velocodex itself. The committed
binaries in [`assets/`](assets/) are the official bootstrap seeds: use the one
for your platform to compile `source/main.velo`, then compile it again with
the result - the two generations are byte-identical (fixpoint), matching the
hashes in `source/FIXPOINT*.txt`.

```sh
chmod +x assets/velocodex-linux-x64
./assets/velocodex-linux-x64 build source/main.velo -o /tmp/velocodex-gen1
/tmp/velocodex-gen1 build source/main.velo -o /tmp/velocodex-gen2
sha256sum /tmp/velocodex-gen2   # must match source/FIXPOINT-linux-x64.txt
```

Build with the canonical relative path `source/main.velo` from the repository
root: source paths are embedded for panic locations, so a different path yields
a different (still working) binary that will not match the fixpoint record.

Repository layout: `source/` is the compiler source, `std/` the standard
library, `tests/` the test suite, `tools/` bootstrap and maintenance scripts,
and `assets/` the single copy of the bootstrap binaries. See
[CHANGELOG.md](CHANGELOG.md) for what changed in 0.4.0.

## License

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT) at your option.

Unless you explicitly state otherwise, any contribution intentionally submitted
for inclusion in the work by you, as defined in the Apache-2.0 license, shall be
dual licensed as above, without any additional terms or conditions.
