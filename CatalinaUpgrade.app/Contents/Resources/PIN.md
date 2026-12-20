# PIN — installinstallmacos.py
Pinned: 2026-11-23, owner approval given in-chat 2026-11-23 13:02 EST (G-PIN opened by owner's tap).
Re-pinned: 2026-11-24 (test-3 repair, registry changes/0083) — the file now carries the Academy patch described below; the 2026-11-23 pin record is retained in git history and in changes/0075.
Re-pinned: 2026-12-19 (test-6 remedy) — Academy patch 2 added (legacy-installer block gated on host Sequoia 15.6+; test-5 field failure 2026-12-19 14:21 EST on High Sierra 10.13.6).

- Source: `munki/macadmin-scripts` (GitHub)
- Commit: `ae5d4a8ae782fb82541c686aa860ad0fa2d42c84` (2026-09-16, "Add new seed catalog URL to installinstallmacos.py (#136)")
- File: `installinstallmacos.py`, 33,419 bytes (patched; unpatched upstream is 29,631 bytes)
- SHA-256: `c6d4e16158e465826088456e94feac2d1421f6db3bde96c7124649540e56ef41` (computed 2026-12-19 over the patched file shipped in test-6; shipped byte-identical in test-7, 2026-12-20)
- License: Apache License 2.0 — Copyright 2017-2022 Greg Neagle (per file header, read from the pinned copy). The Academy patch is Academy-original tooling under the Academy License (revocable); the file as a whole remains under its upstream license terms.
- Academy patch (2026-11-24, marked in-file): adds the `--version` argument and `select_product_for_version()` — exact-version match only; among exact matches the latest PostDate wins; no match exits 2 (fail closed, no substitution). Upstream at the pinned commit has no `--version` option (interactive menu only), so the launcher's `--version 10.15.7` call was rejected by argparse and the fetch stage of test-1/test-2 could never run. With `--version` given, the interactive menu is not presented. That patch changed no other upstream behaviour.
- Enforcement: `Upgrade-to-Catalina.command` recomputes the SHA-256 at runtime and refuses to run a mismatched fetcher.
- Academy patch 2 (2026-12-19, marked in-file): upstream's legacy-installer block exited unconditionally for High Sierra/Mojave/Catalina titles although its error text scopes the breakage to macOS Sequoia 15.6+. On the 10.13.6 rig test-5 selected 001-68446 (10.15.7, 19H15) correctly, then STOPped at that block; surgery never ran, disks unchanged. Patch: `if is_legacy(...) and macOsVersion() >= (15, 6):`. `macOsVersion()` reads `sw_vers -productVersion` with `SYSTEM_VERSION_COMPAT=0`, returning (10, 13) on High Sierra, so the pre-15.6 `.dist` install method in `install_product()` runs as upstream intends. No other upstream behaviour is changed.
