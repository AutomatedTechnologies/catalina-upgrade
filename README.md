# Distro One-Click Upgrade — MacBookAir5,2 → Maximum macOS
BUILD STAMP — test-4 built 2026-12-19 (external-volume target, Justin's ruling 2026-12-19 13:58 EST); scaffold-1 built 2026-11-23 12:57 EST · Agent: Minion · Authorized: J. Spencer Smith, directive of 2026-11-23 (oneclick upgrade via Distro)

## Verdict — maximum version
Machine (owner screenshot 2026-11-23, ground truth; matches verified record 2026-11-08):
`MacBook Air (13-inch, Mid 2012)` = `MacBookAir5,2` · 1.7 GHz Intel Core i5 (Ivy Bridge) · 4 GB 1600 MHz DDR3 · Intel HD Graphics 4000 1536 MB · macOS High Sierra 10.13.6

| Lane | Ceiling | Status |
|---|---|---|
| **Official Apple** | **macOS Catalina 10.15.7** — Security Update 2022-005 (2022-07-20), final Catalina patch | Apple lists MacBook Air (Mid 2012) as Catalina-compatible; Big Sur 11 drops MacBookAir5,2. **This is the maximum supported version.** |
| Patched (OCLP) practical | macOS Monterey 12.7.6 via OpenCore Legacy Patcher | HD 4000 = 3802 Metal (Metal-capable, native to Monterey, root patches + lowered SIP required in Ventura+). Estate kit rule (2026-10-27): 4–8 GB RAM → Monterey, not Sequoia. **Not the default.** 4 GB RAM, SIP/root-patch cost, and no Apple support make this a gated owner decision, not a one-click default. |
| Patched theoretical | Sonoma/Sequoia via OCLP 2.x | Listed as OCLP-supported for MacBookAir5,x in general, but unusable as a recommendation at 4 GB on this rig. Excluded. |

**Default target shipped in this package: Catalina 10.15.7, official installer, no patcher, SIP intact.**

## Critical gate — this Air is the estate 10.13 rig
This machine is the sole High Sierra S4 rig for Distro / the uplift program (floor = 10.13 estate-wide).
An in-place upgrade destroys the 10.13 test surface. The internal disk is 60 GB total with 14 GB free (rig run 2026-12-19 13:57 EST: test-3 STOP at the 40 GB dual-volume gate, no changes), so an internal dual-volume install is infeasible without gutting the rig. Therefore the test-4 one-click flow:
- installs Catalina to a **NEW APFS volume named `Catalina-External`** in the APFS container of the external disk holding the volume `external1TB` (1TB external, on record mounted on the rig),
- **never writes the internal disk at all**: no internal volume is created, and the fetch workdir + staged installer live on `external1TB`,
- **never overwrites / erases the High Sierra volume**; rollback = reboot holding Option → pick High Sierra. Deleting the Catalina-External volume is a separate, owner-only step.
- Catalina boots from USB (Option-boot, pick `Catalina-External`) — slower than internal, drive must stay connected.
Fail-closed gates, each a named STOP with nothing changed: model MacBookAir5,2; AC power; `external1TB` mounted; its whole disk is external and is not the boot disk; it already lives in an APFS container (a non-APFS external stops the run — this tool never erases, repartitions, or converts any partition, and other volumes on that disk, e.g. an Ubuntu volume, are untouched); ≥40 GB free on the external volume. It does not improvise an in-place or internal install.

## Other hard facts that shape the flow
- Catalina is **64-bit only**: all 32-bit apps die on Catalina. Preflight must inventory 32-bit apps (`system_profiler SPApplicationsDataType`) and print them before the click arms anything.
- RAM: 4 GB = Catalina's exact minimum (4 GB). Passes, with no headroom claim.
- Storage gate (test-4): ≥40 GB free on the external `external1TB` volume (installer staging + new-volume install + headroom). Below that: STOP, report. The internal disk's free space is not the gate and is never used.
- Power gate: AC connected. Backup gate: Time Machine <7 days OR typed `OVERRIDE` (prior kit rule, retained).
- Installer acquisition from 10.13.6: `softwareupdate --fetch-full-installer` does **not** exist on High Sierra. Route = Apple's own catalog via `installinstallmacos.py` (Greg Neagle, Apache License 2.0 — pinned + hashed, see `PIN.md`) fetching `Install macOS Catalina.app` 10.15.7 directly from Apple CDN, then `codesign` / pkg signature + SHA-256 verification before any use. No third-party installer images.
- APFS prerequisite (test-4): the external `external1TB` volume must already be in an APFS container; preflight asserts this from `diskutil info` and stops, naming the filesystem, if it is not. No conversion is attempted.

## Files
- `Upgrade-to-Catalina.command` — Mac-side one-click launcher, bash 3.2, dry-run first run, state file + resume, gates above.
- `distro-entry.json` — proposed Distro catalog entry (status `in-development`, no hash invented — filled at build verification).
- `COORDINATOR-BRIEF.md` — commsv2 brief for SH-3 Coding coordinator.

## Commercial position
Who pays: nobody — internal estate tooling for the owner's own machine. Who collects: nobody. Margin/commission: $0 / none. Apple installer is Apple's, free. Distro collects $0.

## Status
Scaffold-1 + coordinator tranche 2026-11-23: launcher `bash -n` PASS post-repair; 32-bit inventory parser repaired and sample-tested; pinned-script staging fixed. G-PIN opened by owner's approval 2026-11-23 13:02 EST — `installinstallmacos.py` copied into the package at commit `ae5d4a8a…`, SHA-256 recorded in `PIN.md`, launcher enforces that hash at runtime; license attribution corrected (Apache-2.0 / Greg Neagle); the `--armed` gate bypass was removed — every invocation passes ARM + backup gates. **2026-11-23 registration update (changes/0075, snapshot v11-0075): LISTED in Distro at `testing`, prerelease test-1. 2026-11-23 17:09 EST field failure: Distro stopped the test-1 install — the archive contained no .app bundle (DistroInstaller error 14, correct behaviour); test-2 (changes/0076) re-wrapped the identical payload in CatalinaUpgrade.app. 2026-11-24 field failure: test-2's S4 run on the owner's Air could not fetch — the pinned fetcher has no `--version` option, so the launcher's fetch call was rejected by argparse, and the fetcher's disk-image output was never staged into /Applications; an `Install macOS Monterey.app` present in /Applications was launched in the same sitting and failed (Monterey is not supported on MacBookAir5,2; this package never targets it). **test-3 (2026-11-24, changes/0083) repairs the fetch path**: the fetcher carries the Academy `--version` exact-match patch (fail closed, PIN.md re-pinned), and the launcher stages the fetched image and verifies the app inside it is `Install macOS Catalina.app` before use. NOT rig-run. S1 spec ✓ · S2 build repaired, T2 still UNVERIFIED on a 10.13 host · S3 served ✓ (catalog) · S4 rig OPEN (owner's Air, his verdict only).

**test-4 (2026-12-19, Justin's ruling 13:58 EST): external-volume target.** test-3's rig run that day (13:57 EST) passed AC/APFS and stopped correctly at free space: 14 GB free on the 60 GB internal disk < 40 GB dual-volume gate. test-4 retargets the install to a new `Catalina-External` APFS volume on the 1TB external disk (`external1TB`), with the fetch workdir and staged installer on the external volume and the internal disk never written. Fetcher, pin, exact-10.15.7 selection, installer-identity and signature gates are unchanged from test-3. External filesystem/container state is discovered at runtime and fails closed — if `external1TB` is not in an APFS container, the run stops and names it; nothing is erased or converted. NOT rig-run yet: S4 verdict is the owner's (Refresh → test-4 update → dry run → ARM).
