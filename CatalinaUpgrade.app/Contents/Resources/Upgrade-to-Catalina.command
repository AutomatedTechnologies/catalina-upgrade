#!/bin/bash
# Upgrade-to-Catalina.command — Distro one-click upgrade, MacBookAir5,2 only
# Target: macOS Catalina 10.15.7 (official Apple ceiling for MacBookAir5,2)
# test-7 (2026-12-20 identity re-deploy: both version strings
# test-7, native Mach-O launcher; mechanism, gates, surgery
# guards and fetcher pin unchanged from test-6, which
# installed Catalina on the MacBookAir5,2 rig).
# test-6 (2026-12-19 remedy; test-5 fetch defect — legacy block
# gated on host Sequoia 15.6+, PIN.md re-pinned; rulings 13:58 +
# 14:01 EST): installs
# Catalina to a NEW APFS volume "Catalina-External" on the external
# disk holding the volume "external1TB". Rig readout 14:01 EST:
# external1TB is Journaled HFS+ (disk2s2, 949.9 GB, 824.9 GB free,
# SATA HDD) with an encrypted CoreStorage Ubuntu partition beside it
# and NO APFS container. Justin ruled: "Automate it: shrink
# external1TB, add 100 GB APFS partition." So after ARM (never in the
# dry run) this launcher shrinks external1TB by exactly 100 GB and
# creates the 100 GB APFS Catalina-External volume in the freed
# space, in one diskutil resizeVolume operation, then reads the
# partition table back and verifies: external1TB shrunk, APFS target
# present on the external disk, Ubuntu/CoreStorage partition
# unchanged. Any mismatch = STOP, no retry, no further changes.
# If external1TB is already in an APFS container, surgery is skipped
# and the volume is added to that container; if Catalina-External
# already exists on the external disk, install resumes into it. The internal disk (60 GB total, 14 GB free
# at the 2026-12-19 rig run) cannot hold a dual-volume install, and an
# in-place upgrade would destroy the High Sierra rig — so the internal
# disk is never written by this build: no internal volume is created,
# and the fetch workdir + staged installer live on external1TB.
# Fail-closed throughout: if external1TB is absent, is on the boot
# disk, is not external, has an unexpected filesystem or size class,
# or has too little free space, this stops and names it. The only
# partition change ever made is the ruled shrink+APFS-add on the
# external1TB partition itself, after ARM; it never erases or
# converts any partition, and other volumes on the external disk
# (the Ubuntu/CoreStorage partition) are never touched.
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
SURGERY_GB=100
SURGERY_MIN_FREE_GB=200
SURGERY_MIN_SIZE_GB=900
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

# External filesystem decides the path:
#  - APFS container already present -> add Catalina-External there.
#  - Journaled HFS+ at readout size class -> ruled surgery after ARM:
#    shrink external1TB by 100 GB, add 100 GB APFS Catalina-External.
#  - Anything else -> named STOP. Never erase or convert.
EXT_ID=$(info_field "$EXT_INFO" "Device Identifier")
EXT_SIZE_FIELD=$(info_field "$EXT_INFO" "Disk Size")
EXT_SIZE_BYTES=$(printf '%s' "$EXT_SIZE_FIELD" | awk -F'[()]' '{print $2}' | awk '{print $1}')
case "$EXT_SIZE_BYTES" in ''|*[!0-9]*) EXT_SIZE_BYTES=0 ;; esac
EXT_SIZE_GB=$(( EXT_SIZE_BYTES / 1000000000 ))
FREE_KB=$(df -k "$EXTERNAL_MOUNT" | tail -1 | awk '{print $4}')
case "$FREE_KB" in ''|*[!0-9]*) fail "Cannot read free space on $EXTERNAL_MOUNT." ;; esac
FREE_GB=$(( FREE_KB / 1048576 ))
echo "External volume: $EXT_ID, ${EXT_SIZE_GB} GB total, ${FREE_GB} GB free"
# Partition-table snapshot before anything: Ubuntu/CoreStorage
# identity is verified unchanged after any surgery.
BEFORE_LIST=$(diskutil list "$EXT_WHOLE" 2>/dev/null) || fail "diskutil cannot list external disk $EXT_WHOLE."
UBUNTU_ID=$(printf '%s\n' "$BEFORE_LIST" | awk '/Apple_CoreStorage/ {print $NF}' | head -1)
if [ -n "$UBUNTU_ID" ]; then echo "Neighbour partition noted (never touched): Apple_CoreStorage $UBUNTU_ID"; fi
MODE=""
case "$EXT_FS" in
  *APFS*)
    [ -n "$EXT_CONTAINER" ] || fail "'$EXTERNAL_VOLUME' is APFS but diskutil names no APFS Container for it. Refusing to guess the container. Nothing was changed."
    CONTAINER_INFO=$(diskutil info "$EXT_CONTAINER" 2>/dev/null) || fail "diskutil cannot read APFS container $EXT_CONTAINER."
    CONTAINER_WHOLE=$(info_field "$CONTAINER_INFO" "Part of Whole")
    if [ -n "$CONTAINER_WHOLE" ] && [ "$CONTAINER_WHOLE" != "$EXT_WHOLE" ]; then
      fail "APFS container $EXT_CONTAINER belongs to whole disk $CONTAINER_WHOLE, not the external disk $EXT_WHOLE. Refusing. Nothing was changed."
    fi
    MODE="apfs-container"
    echo "Gate external-APFS: PASS (container $EXT_CONTAINER on $EXT_WHOLE; no partition surgery needed)"
    [ "$FREE_GB" -ge "$MIN_FREE_GB" ] || fail "External free space ${FREE_GB} GB < ${MIN_FREE_GB} GB on $EXTERNAL_MOUNT. Refused; nothing was changed."
    ;;
  *HFS+*)
    MODE="surgery-hfs"
    [ -n "$EXT_ID" ] || fail "Cannot identify the external1TB partition identifier. Refusing to guess (never a hardcoded disk2s2). Nothing was changed."
    [ "$EXT_SIZE_GB" -ge "$SURGERY_MIN_SIZE_GB" ] || fail "'$EXTERNAL_VOLUME' is ${EXT_SIZE_GB} GB, below the ${SURGERY_MIN_SIZE_GB} GB readout class (949.9 GB on 2026-12-19). A smaller HFS+ volume may already have been shrunk; refusing a second shrink. Nothing was changed."
    [ "$FREE_GB" -ge "$SURGERY_MIN_FREE_GB" ] || fail "External free space ${FREE_GB} GB < ${SURGERY_MIN_FREE_GB} GB required before shrinking '$EXTERNAL_VOLUME' by ${SURGERY_GB} GB. Refused; nothing was changed."
    echo "Gate external-surgery-plan: PASS ($EXT_ID HFS+ ${EXT_SIZE_GB} GB, ${FREE_GB} GB free; after ARM: shrink by ${SURGERY_GB} GB, add ${SURGERY_GB} GB APFS '$TARGET_VOLUME')"
    ;;
  *)
    fail "'$EXTERNAL_VOLUME' filesystem is '${EXT_FS:-unknown}' — neither APFS nor Journaled HFS+. This build never erases or converts a partition. Nothing was changed."
    ;;
esac
echo "Gate external-space: PASS (${FREE_GB} GB free)"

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
if [ "$MODE" = "surgery-hfs" ]; then
  echo "PARTITION SURGERY (only after ARM): shrink '$EXTERNAL_VOLUME' ($EXT_ID, ${EXT_SIZE_GB} GB) by ${SURGERY_GB} GB"
  echo "and add a ${SURGERY_GB} GB APFS partition/volume '$TARGET_VOLUME' in the freed space, on external disk $EXT_WHOLE."
  echo "Data on external1TB is preserved by the shrink; the Ubuntu/CoreStorage partition is not touched;"
  echo "the internal High Sierra disk ($BOOT_WHOLE) is not written. Partition table is read back and verified"
  echo "after surgery; any mismatch stops the run with no further changes."
else
  echo "create APFS volume '$TARGET_VOLUME' in container $EXT_CONTAINER on external disk $EXT_WHOLE,"
  echo "and install Catalina there. The internal High Sierra disk ($BOOT_WHOLE) is not written."
fi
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
  PIN_SHA="c6d4e16158e465826088456e94feac2d1421f6db3bde96c7124649540e56ef41"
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

# --- Ensure target volume on the EXTERNAL disk ---
# Resume: target already mounted on the external disk -> use it.
# APFS-container mode: addVolume. Surgery mode: one resizeVolume
# operation shrinks external1TB and creates the APFS partition in
# the freed space; then the partition table is read back and every
# expectation verified before install is pointed at the volume.
TARGET_READY=0
if [ -d "$TARGET_MOUNT" ]; then
  TGT_INFO=$(diskutil info "$TARGET_MOUNT" 2>/dev/null) || fail "diskutil cannot read $TARGET_MOUNT."
  if [ "$(info_field "$TGT_INFO" "Part of Whole")" = "$EXT_WHOLE" ]; then
    echo "Volume '$TARGET_VOLUME' already exists on external disk $EXT_WHOLE — skipping partition surgery, resuming install stage."
    TARGET_READY=1
  else
    fail "A volume named '$TARGET_VOLUME' exists on a different disk. Refusing to install into it."
  fi
fi
if [ "$TARGET_READY" = 0 ] && [ "$MODE" = "apfs-container" ]; then
  echo "External APFS container: $EXT_CONTAINER (whole disk $EXT_WHOLE)"
  if diskutil apfs list "$EXT_CONTAINER" 2>/dev/null | grep -q "Name:.*$TARGET_VOLUME"; then
    echo "Volume '$TARGET_VOLUME' already exists in $EXT_CONTAINER — resuming install stage."
  else
    diskutil apfs addVolume "$EXT_CONTAINER" APFS "$TARGET_VOLUME" || fail "Could not create APFS volume $TARGET_VOLUME in external container $EXT_CONTAINER."
  fi
fi
if [ "$TARGET_READY" = 0 ] && [ "$MODE" = "surgery-hfs" ]; then
  # Partial-surgery guard: a marker on external1TB records that
  # surgery was started; finding it without a target volume means a
  # previous run died mid-surgery — stop, never shrink twice.
  MARKER="$EXTERNAL_MOUNT/.AcademyCatalinaSurgery"
  if [ -f "$MARKER" ]; then
    fail "Surgery marker $MARKER exists but no '$TARGET_VOLUME' volume is present — a previous run stopped mid-surgery. Refusing a second shrink. State: external1TB partition table needs owner inspection (diskutil list $EXT_WHOLE)."
  fi
  NEW_SIZE_BYTES=$(( EXT_SIZE_BYTES - SURGERY_GB * 1000000000 ))
  echo "PARTITION SURGERY: shrinking $EXT_ID from ${EXT_SIZE_GB} GB by ${SURGERY_GB} GB and adding APFS '$TARGET_VOLUME' in the freed space..."
  echo "started $(date) ext_id=$EXT_ID ext_whole=$EXT_WHOLE orig_bytes=$EXT_SIZE_BYTES" > "$MARKER" || fail "Cannot write surgery marker on $EXTERNAL_MOUNT. Refusing surgery without a resume guard."
  if ! diskutil resizeVolume "$EXT_ID" "${NEW_SIZE_BYTES}B" APFS "$TARGET_VOLUME" 0b; then
    fail "diskutil resizeVolume failed on $EXT_ID. STOP — no retry, no further changes. Marker left at $MARKER; inspect with: diskutil list $EXT_WHOLE"
  fi
  echo "resizeVolume reported success. Reading partition table back..."
  AFTER_LIST=$(diskutil list "$EXT_WHOLE" 2>/dev/null) || fail "Surgery ran but diskutil cannot list $EXT_WHOLE for read-back. STOP — no further changes."
  printf '%s\n' "$AFTER_LIST"
  if [ -n "$UBUNTU_ID" ]; then
    printf '%s\n' "$AFTER_LIST" | grep -q "$UBUNTU_ID" || fail "Read-back: Ubuntu/CoreStorage partition $UBUNTU_ID no longer listed on $EXT_WHOLE after surgery. STOP — no further changes."
    echo "Read-back: Ubuntu/CoreStorage partition $UBUNTU_ID unchanged in partition list."
  fi
  EXT_INFO3=$(diskutil info "$EXTERNAL_MOUNT" 2>/dev/null) || fail "Surgery ran but diskutil cannot re-read $EXTERNAL_MOUNT. STOP — no further changes."
  NEW_SIZE_FIELD=$(info_field "$EXT_INFO3" "Disk Size")
  NEW_ACTUAL_BYTES=$(printf '%s' "$NEW_SIZE_FIELD" | awk -F'[()]' '{print $2}' | awk '{print $1}')
  case "$NEW_ACTUAL_BYTES" in ''|*[!0-9]*) fail "Read-back: cannot parse shrunk external1TB size ('$NEW_SIZE_FIELD'). STOP — no further changes." ;; esac
  SHRUNK_GB=$(( (EXT_SIZE_BYTES - NEW_ACTUAL_BYTES) / 1000000000 ))
  echo "Read-back: external1TB now $(( NEW_ACTUAL_BYTES / 1000000000 )) GB (shrunk by ${SHRUNK_GB} GB, expected ~${SURGERY_GB} GB)."
  if [ "$SHRUNK_GB" -lt 95 ] || [ "$SHRUNK_GB" -gt 105 ]; then
    fail "Read-back: external1TB shrunk by ${SHRUNK_GB} GB, not ~${SURGERY_GB} GB. STOP — no further changes."
  fi
  rm -f "$MARKER"
  echo "Gate surgery-readback: PASS"
fi
# The target volume must mount at the expected path, belong to the
# external disk, and be APFS before startosinstall is pointed at it.
TRIES=0
while [ ! -d "$TARGET_MOUNT" ] && [ "$TRIES" -lt 15 ]; do sleep 1; TRIES=$(( TRIES + 1 )); done
[ -d "$TARGET_MOUNT" ] || fail "Volume '$TARGET_VOLUME' did not mount at $TARGET_MOUNT. Refusing to guess its path. No install attempted."
TGT_INFO=$(diskutil info "$TARGET_MOUNT" 2>/dev/null) || fail "diskutil cannot read $TARGET_MOUNT."
[ "$(info_field "$TGT_INFO" "Part of Whole")" = "$EXT_WHOLE" ] || fail "Volume at $TARGET_MOUNT is not on the external disk $EXT_WHOLE. Refusing to install into it."
case "$(info_field "$TGT_INFO" "File System Personality")" in
  *APFS*) : ;;
  *) fail "Volume at $TARGET_MOUNT is not APFS. Refusing to install into it." ;;
esac
echo "Gate target-volume: PASS ($TARGET_MOUNT, APFS, external disk $EXT_WHOLE)"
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
