# Security policy

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub's private vulnerability
reporting for this repository (Security tab → "Report a vulnerability") instead
of opening a public issue. If that option is not available, open an issue that
says only that you have a security report and how to reach you — do not include
exploit details in public.

Include: affected version or commit, platform, a minimal `.velo` reproducer if
possible, and the impact you observed. You should get an acknowledgement within
a few days; fixes for confirmed issues are prioritized over feature work.

## Supported versions

Velocodex is in Alpha Preview. Only the latest release and the current `main`
branch receive security fixes.

## Scope notes

- The committed bootstrap binaries in `source/` are verified by the
  byte-identical fixpoint check described in the README; a mismatch between a
  rebuilt compiler and `source/FIXPOINT*.txt` is treated as a security issue.
- `velocodex install` downloads `github:` dependencies over HTTPS and pins them
  by full commit SHA in `velo.lock`. Archive extraction rejects absolute paths,
  `..` segments, drive-letter prefixes, links, and device entries.
- Programs compiled by Velocodex are native code with no sandbox. Only build and
  run Velocodex source you trust, exactly as with C or Rust.
