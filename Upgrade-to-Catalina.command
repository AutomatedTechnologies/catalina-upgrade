#!/bin/bash
# Upgrade-to-Catalina.command — Distro one-click upgrade, MacBookAir5,2 only
# Target: macOS Catalina 10.15.7 (official Apple ceiling for MacBookAir5,2)
# test-4 (2026-12-19, Justin's ruling): installs to a NEW APFS volume
# "Catalina-External" in the APFS container of the external disk holding
# the volume "external1TB". The internal disk (60 GB total, 14 GB free
# at the 2026-12-19 rig run) cannot hold a dual-volume install, and an
# in-place upgrade would destroy the High Sierra rig — so the internal
# disk is never written by this build: no internal volume is created,
# and the fetch workdir + staged installer live on external1TB.
# Fail-closed throughout: if external1TB is absent, is on the boot
# disk, is not external, is not in an APFS container, or has <40 GB
# free, this stops and names it. It never erases, repartitions, or
# converts any partition; other volumes on the external disk (for
# example an Ubuntu volume) are untouched.
# bash 3.2 compatible (stock macOS). First run = dry run; type ARM.
# Fetcher invariants from test-3 (changes/0083) are preserved: pinned
# installinstallmacos.py, exact 10.15.7 selection (fail closed), the
# fetched image's app must be exactly "Install macOS Catalina.app",
# codesign + spctl verification before anything is launched.
set -u
STATE_DIR="$HOME/Library/Logs/AcademyCatalinaUpgrade"
STATE="$STATE_DIR/state.txt"
LOG="$STATE_DIR/upgrade.log"
TARGET_VERSION="10.15.7"
TARGET_VOLUME="Catalina-External"
EXTERNAL_VOLUME="external1TB"
EXTERNAL_MOUNT="${ACADEMY_EXTERNAL_MOUNT:-/Volumes/external1TB}"
TARGET_MOUNT="${ACADEMY_TARGET_MOUNT:-/Volumes/Catalina-External}"
EXPECTED_MODEL="MacBookAir5,2"
MIN_FREE_GB=40
mkdir -p "$STATE_DIR"
exec > >(tee -a "$LOG") 2>&1
echo "=== Academy Distro One-Click Upgrade -> macOS Catalina $TARGET_VERSION (external volume) ==="
echo "Date: $(date)  Log: $LOG"
echo "Target: new APFS volume '$TARGET_VOLUME' on the external disk holding '$EXTERNAL_VOLUME' ($EXTERNAL_MOUNT). Internal High Sierra disk untouched."

fail() { echo "STOP: $1"; echo "state=STOPPED reason=$1" >> "$STATE"; exit 1; }

# Parse one "Key: value" field out of diskutil info output ($1 = text,
# $2 = key). Prints nothing when the field is absent.
info_field() {
  printf '%s\n' "$1" | awk -F: -v k="$2" '
    { key = $1; gsub(/^ +| +$/, "", key)
      if (key == k) { sub(/^[^:]*: */, ""); print; exit } }'
}

# --- Inventory ---
MODEL=$(sysctl -n hw.model 2>/dev/null || echo unknown)
RAM_BYTES=$(sysctl -n hw.memsize 2>/dev/null || echo 0)
RAM_GB=$(( RAM_BYTES / 1073741824 ))
OS_VER=$(sw_vers -productVersion 2>/dev/null || echo unknown)
echo "Model: $MODEL | RAM: ${RAM_GB} GB | Current OS: $OS_VER"
[ "$MODEL" = "$EXPECTED_MODEL" ] || fail "Model is $MODEL, this package is built only for $EXPECTED_MODEL (MacBook Air 13-inch, Mid 2012)."
[ "$RAM_GB" -ge 4 ] || fail "RAM ${RAM_GB} GB < Catalina minimum 4 GB."
case "$OS_VER" in 10.13.*) : ;; *) fail "Expected starting OS 10.13.x High Sierra, found $OS_VER." ;; esac

# --- Gates ---
# AC power
if pmset -g batt 2>/dev/null | grep -q "AC Power"; then echo "Gate AC: PASS"; else fail "Not on AC power."; fi

# Boot disk identity — the external target must never be this disk.
BOOT_INFO=$(diskutil info / 2>/dev/null) || fail "diskutil cannot read the boot volume."
BOOT_WHOLE=$(info_field "$BOOT_INFO" "Part of Whole")
[ -n "$BOOT_WHOLE" ] || fail "Cannot identify the boot disk (no 'Part of Whole' for /). Refusing to guess which disk is internal."
echo "Boot disk: $BOOT_WHOLE (High Sierra — untouched by this build)"

# External volume present?
[ -d "$EXTERNAL_MOUNT" ] || fail "External volume '$EXTERNAL_VOLUME' is not mounted at $EXTERNAL_MOUNT. Connect the 1TB external drive and re-run. Nothing was changed."
EXT_INFO=$(diskutil info "$EXTERNAL_MOUNT" 2>/dev/null) || fail "diskutil cannot read $EXTERNAL_MOUNT."
EXT_WHOLE=$(info_field "$EXT_INFO" "Part of Whole")
EXT_LOCATION=$(info_field "$EXT_INFO" "Device Location")
EXT_FS=$(info_field "$EXT_INFO" "File System Personality")
EXT_CONTAINER=$(info_field "$EXT_INFO" "APFS Container")
echo "External volume: $EXTERNAL_MOUNT | whole disk: ${EXT_WHOLE:-unknown} | location: ${EXT_LOCATION:-unknown} | filesystem: ${EXT_FS:-unknown} | APFS container: ${EXT_CONTAINER:-none}"
[ -n "$EXT_WHOLE" ] || fail "Cannot identify the whole disk holding $EXTERNAL_MOUNT. Refusing to guess."
[ "$EXT_WHOLE" != "$BOOT_WHOLE" ] || fail "'$EXTERNAL_VOLUME' is on the boot disk ($EXT_WHOLE). This build installs only to an external disk; the internal High Sierra disk is never written. Nothing was changed."
[ "$EXT_LOCATION" = "External" ] || fail "'$EXTERNAL_VOLUME' reports Device Location '${EXT_LOCATION:-unknown}', not External. Refusing to treat a non-external disk as the target. Nothing was changed."
echo "Gate external-disk: PASS ($EXT_WHOLE is external and is not the boot disk $BOOT_WHOLE)"

# External volume must already live in an APFS container. Never erase,
# repartition, or convert — a non-APFS external is a named STOP.
case "$EXT_FS" in
  *APFS*) : ;;
  *) fail "'$EXTERNAL_VOLUME' filesystem is '${EXT_FS:-unknown}', not APFS. This build never erases, repartitions, or converts a partition (other volumes on that disk, e.g. Ubuntu, stay untouched). Convert or reformat is the owner's separate act. Nothing was changed." ;;
esac
[ -n "$EXT_CONTAINER" ] || fail "'$EXTERNAL_VOLUME' is APFS but diskutil names no APFS Container for it. Refusing to guess the container. Nothing was changed."
CONTAINER_INFO=$(diskutil info "$EXT_CONTAINER" 2>/dev/null) || fail "diskutil cannot read APFS container $EXT_CONTAINER."
CONTAINER_WHOLE=$(info_field "$CONTAINER_INFO" "Part of Whole")
if [ -n "$CONTAINER_WHOLE" ] && [ "$CONTAINER_WHOLE" != "$EXT_WHOLE" ]; then
  fail "APFS container $EXT_CONTAINER belongs to whole disk $CONTAINER_WHOLE, not the external disk $EXT_WHOLE. Refusing. Nothing was changed."
fi
echo "Gate external-APFS: PASS (container $EXT_CONTAINER on $EXT_WHOLE)"

# Free space on the external volume (APFS container pool).
FREE_KB=$(df -k "$EXTERNAL_MOUNT" | tail -1 | awk '{print $4}')
case "$FREE_KB" in ''|*[!0-9]*) fail "Cannot read free space on $EXTERNAL_MOUNT." ;; esac
FREE_GB=$(( FREE_KB / 1048576 ))
echo "External free space: ${FREE_GB} GB (need >= ${MIN_FREE_GB} GB for the Catalina volume + installer staging)"
[ "$FREE_GB" -ge "$MIN_FREE_GB" ] || fail "External free space ${FREE_GB} GB < ${MIN_FREE_GB} GB on $EXTERNAL_MOUNT. Refused; nothing was changed."
echo "Gate external-space: PASS"

# Target volume name collision / resume check, before ARM.
if [ -d "$TARGET_MOUNT" ]; then
  TGT_INFO=$(diskutil info "$TARGET_MOUNT" 2>/dev/null) || fail "A volume is mounted at $TARGET_MOUNT but diskutil cannot read it. Refusing."
  TGT_WHOLE=$(info_field "$TGT_INFO" "Part of Whole")
  [ "$TGT_WHOLE" = "$EXT_WHOLE" ] || fail "A volume named '$TARGET_VOLUME' already exists on whole disk ${TGT_WHOLE:-unknown}, not the external disk $EXT_WHOLE. Refusing to install into it. Nothing was changed."
  echo "Volume '$TARGET_VOLUME' already exists on the external disk — install stage will resume into it."
fi

# Time Machine recency OR override handled at ARM prompt below
LAST_TM=$(tmutil latestbackup 2>/dev/null || echo "")
echo "Latest Time Machine backup: ${LAST_TM:-none found}"

# --- 32-bit app warning (Catalina is 64-bit only) ---
echo "--- 32-bit apps that will NOT run on Catalina ---"
system_profiler SPApplicationsDataType 2>/dev/null | awk '/^    [^ ]/ { name=$0; sub(/^ +/, "", name); sub(/:$/, "", name) } /Kind: 32-Bit/ { print "  - " name }' | head -50 || echo "(inventory unavailable — check manually)"
echo "--- end 32-bit list ---"

# --- Dry run / ARM ---
# No bypass: every invocation passes the ARM confirmation and the backup gate.
WORK="$EXTERNAL_MOUNT/AcademyCatalinaUpgrade"
INSTALLER_APP="$WORK/Install macOS Catalina.app"
echo "DRY RUN complete. No changes made."
echo "Plan: fetch the official Catalina $TARGET_VERSION installer to $WORK (external),"
echo "create APFS volume '$TARGET_VOLUME' in container $EXT_CONTAINER on external disk $EXT_WHOLE,"
echo "and install Catalina there. The internal High Sierra disk ($BOOT_WHOLE) is not written."
echo "After install: keep the external drive connected; reboot holding Option and pick '$TARGET_VOLUME'"
echo "for Catalina (USB boot — slower than internal), or pick High Sierra to return to the rig."
printf "Type ARM to proceed, anything else to stop: "
read -r ANSWER
[ "$ANSWER" = "ARM" ] || { echo "Not armed. Exiting clean."; exit 0; }
if [ -z "$LAST_TM" ]; then
  printf "No Time Machine backup found. Type OVERRIDE to proceed without one: "
  read -r OVERRIDE
  [ "$OVERRIDE" = "OVERRIDE" ] || fail "No backup and no override."
fi

# Re-verify the external mount is still the same disk after ARM —
# a swapped drive between dry run and ARM must not inherit the plan.
[ -d "$EXTERNAL_MOUNT" ] || fail "External volume '$EXTERNAL_VOLUME' disappeared after ARM. Nothing was changed."
EXT_INFO2=$(diskutil info "$EXTERNAL_MOUNT" 2>/dev/null) || fail "diskutil cannot re-read $EXTERNAL_MOUNT after ARM."
[ "$(info_field "$EXT_INFO2" "Part of Whole")" = "$EXT_WHOLE" ] || fail "External disk identity changed after ARM (was $EXT_WHOLE). Refusing. Nothing was changed."
[ "$(info_field "$EXT_INFO2" "Device Location")" = "External" ] || fail "External disk no longer reports Device Location External after ARM. Refusing. Nothing was changed."

# --- Fetch official installer (Apple CDN via installinstallmacos.py) ---
# Workdir and staged installer live on the external volume: the
# internal disk has no room for the DMG + staged app, and stays
# untouched.
mkdir -p "$WORK" || fail "Cannot create $WORK on the external volume."
cd "$WORK" || fail "Cannot enter $WORK"
if [ ! -d "$INSTALLER_APP" ]; then
  echo "Fetching Install macOS Catalina $TARGET_VERSION from Apple via installinstallmacos.py ..."
  SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
  if [ -f "$SCRIPT_DIR/installinstallmacos.py" ]; then cp "$SCRIPT_DIR/installinstallmacos.py" ./installinstallmacos.py; fi
  [ -f ./installinstallmacos.py ] || fail "installinstallmacos.py not bundled. Distro build must ship the pinned, hash-verified copy beside this launcher."
  # Pinned copy verification (PIN.md): munki/macadmin-scripts @ ae5d4a8a
  # + Academy patch 2026-11-24 (--version exact-match selection), Apache-2.0, (c) Greg Neagle
  PIN_SHA="8df321573028266e19bb9d872097c0acf5ea63f0154fc058cd60208cb0a50f38"
  ACTUAL_SHA=$(shasum -a 256 ./installinstallmacos.py | awk '{print $1}')
  [ "$ACTUAL_SHA" = "$PIN_SHA" ] || fail "installinstallmacos.py SHA-256 mismatch (got $ACTUAL_SHA, pinned $PIN_SHA). Refusing to run an unpinned fetcher."
  echo "Gate fetcher-pin: PASS (SHA-256 matches PIN.md)"
  sudo python ./installinstallmacos.py --workdir "$WORK/build" --version "$TARGET_VERSION" || fail "Installer fetch failed."
  # Hand-off (test-3 repair): the fetcher writes a disk image
  # Install_macOS_$TARGET_VERSION-<build>.dmg into the workdir.
  # Stage the app from the image, and only if the image's app is
  # exactly the Catalina app.
  DMG=$(ls "$WORK/build/Install_macOS_${TARGET_VERSION}"-*.dmg 2>/dev/null | head -1)
  [ -n "$DMG" ] || fail "Fetcher produced no Install_macOS_${TARGET_VERSION} disk image in $WORK/build. Refusing to look anywhere else for an installer."
  echo "Staging installer from $(basename "$DMG") ..."
  MOUNT=$(hdiutil attach -readonly -nobrowse "$DMG" 2>/dev/null | awk '/\/Volumes\// {print substr($0, index($0, "/Volumes/"))}' | head -1)
  [ -n "$MOUNT" ] && [ -d "$MOUNT" ] || fail "Could not mount the fetched installer image."
  FOUND_APP=$(find "$MOUNT" -maxdepth 2 -name "*.app" -type d 2>/dev/null | head -1)
  if [ "$FOUND_APP" != "$MOUNT/Install macOS Catalina.app" ]; then
    hdiutil detach "$MOUNT" >/dev/null 2>&1
    fail "Fetched image contains '${FOUND_APP##*/}', not 'Install macOS Catalina.app'. Refusing to install any macOS other than Catalina $TARGET_VERSION."
  fi
  ditto "$FOUND_APP" "$INSTALLER_APP" || { hdiutil detach "$MOUNT" >/dev/null 2>&1; fail "Could not stage the Catalina installer into $WORK on the external volume."; }
  hdiutil detach "$MOUNT" >/dev/null 2>&1 || true
  [ -d "$INSTALLER_APP" ] || fail "Installer app not present after fetch."
fi
# This tool only ever uses the Catalina installer staged at the fixed
# external path above. Any other "Install macOS *.app" anywhere (for
# example a Monterey installer in /Applications) is ignored by
# design -- never opened, never run.
echo "Verifying installer signature..."
codesign --verify --deep --strict "$INSTALLER_APP" || fail "Installer codesign verification FAILED."
spctl --assess --type execute "$INSTALLER_APP" || fail "Installer Gatekeeper assessment FAILED."
echo "state=INSTALLER_VERIFIED" >> "$STATE"

# --- Create target volume in the EXTERNAL container ---
echo "External APFS container: $EXT_CONTAINER (whole disk $EXT_WHOLE)"
if diskutil apfs list "$EXT_CONTAINER" 2>/dev/null | grep -q "Name:.*$TARGET_VOLUME"; then
  echo "Volume '$TARGET_VOLUME' already exists in $EXT_CONTAINER — resuming install stage."
else
  diskutil apfs addVolume "$EXT_CONTAINER" APFS "$TARGET_VOLUME" || fail "Could not create APFS volume $TARGET_VOLUME in external container $EXT_CONTAINER."
fi
# The new volume must mount at the expected path and belong to the
# external disk before startosinstall is pointed at it.
TRIES=0
while [ ! -d "$TARGET_MOUNT" ] && [ "$TRIES" -lt 10 ]; do sleep 1; TRIES=$(( TRIES + 1 )); done
[ -d "$TARGET_MOUNT" ] || fail "Volume '$TARGET_VOLUME' did not mount at $TARGET_MOUNT. Refusing to guess its path."
TGT_INFO=$(diskutil info "$TARGET_MOUNT" 2>/dev/null) || fail "diskutil cannot read $TARGET_MOUNT after volume creation."
[ "$(info_field "$TGT_INFO" "Part of Whole")" = "$EXT_WHOLE" ] || fail "Volume at $TARGET_MOUNT is not on the external disk $EXT_WHOLE. Refusing to install into it."
echo "state=VOLUME_READY" >> "$STATE"

# --- Install to the external volume ---
echo "Installing Catalina to $TARGET_MOUNT (external disk $EXT_WHOLE; internal High Sierra disk $BOOT_WHOLE untouched)..."
sudo "$INSTALLER_APP/Contents/Resources/startosinstall" \
  --agreetolicense --nointeraction --volume "$TARGET_MOUNT" \
  || fail "startosinstall failed — see $LOG. Internal High Sierra volume is untouched; reboot holding Option to return to it."
echo "state=INSTALL_LAUNCHED" >> "$STATE"
echo "Install launched. Keep the external drive connected through the install and first boot."
echo "On reboot: hold Option and pick '$TARGET_VOLUME' for Catalina (USB boot), or High Sierra for the rig."
echo "Post-install verification: sw_vers = 10.15.7 on the external volume, TLS check; report PASS/FAIL."
