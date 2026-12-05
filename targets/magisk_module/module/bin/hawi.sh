#!/system/bin/sh

HAWI_STATE=/data/adb/gbl-root-hawi
HAWI_PERSIST=/mnt/vendor/persist
HAWI_DEST=$HAWI_PERSIST/efisp
HAWI_BY_NAME=/dev/block/by-name
HAWI_MENU=/mnt/vendor/qmcs

hawi_hash() { sha256sum "$1" | awk '{print $1}'; }
hawi_line() { [ -f "$1" ] && IFS= read -r _hawi_line <"$1" && printf '%s\n' "$_hawi_line"; }
hawi_error() {
  printf 'error: %s\n' "$*" >&2
  return 1
}
hawi_id_valid() { case "$1" in '' | *[!0-9-]* | -* | *-) return 1 ;; esac }
hawi_current() { case "$(getprop ro.boot.slot_suffix)" in _a) echo _a ;; _b) echo _b ;; *) return 1 ;; esac }
hawi_node() {
  case "$1" in qmcs | uefisecapp_a | uefisecapp_b) ;;
  *) return 1 ;;
  esac
  [ -b "$HAWI_BY_NAME/$1" ] || return 1
  readlink -f "$HAWI_BY_NAME/$1"
}
hawi_menu_mounted() (
  hawi_menu_node=$(hawi_node qmcs) || return 1
  while read -r hawi_source hawi_point hawi_type hawi_options hawi_rest; do
    [ "$(readlink -f "$hawi_source" 2>/dev/null)" = "$hawi_menu_node" ] || continue
    [ "$hawi_point" = "$HAWI_MENU" ] && [ "$hawi_type" = vfat ] || return 1
    case ",$hawi_options," in *,rw,*) return 0 ;; *) return 1 ;; esac
  done </proc/mounts
  return 1
)
hawi_menu_prepare() {
  if hawi_menu_mounted; then
    [ ! -L "$HAWI_MENU" ] || return 1
    hawi_menu_check_geometry || return 1
    printf '%s\n' "$HAWI_MENU" >"$HAWI_WORK/qmcs.mounted" || return 1
  elif [ -f "$HAWI_WORK/qmcs.mounted" ] || grep -q " $HAWI_MENU " /proc/mounts; then
    hawi_error 'Menu filesystem is unavailable or read-only'
    return 1
  fi
}
hawi_menu_check_geometry() (
  tool="$MODDIR/bin/hawi_image"
  [ -x "$tool" ] || tool="$HAWI_STATE/hawi_image"
  raw_geometry=$("$tool" geometry "$HAWI_BY_NAME/qmcs") || exit 1
  raw_geometry=$(printf '%s' "$raw_geometry" | tr -d '\r')
  case "$raw_geometry" in '' | *[!0-9\ ]*) exit 1 ;; esac
  set -- $raw_geometry
  [ "$#" = 4 ] || exit 1
  raw_sector=$1
  raw_cluster=$2
  raw_count=$3
  raw_bytes=$4
  [ "$raw_sector" = "$(blockdev --getss "$HAWI_BY_NAME/qmcs")" ] &&
    [ "$raw_bytes" -le "$(blockdev --getsize64 "$HAWI_BY_NAME/qmcs")" ] || exit 1
  mounted_geometry=$(stat -f -c '%S %b' "$HAWI_MENU") || exit 1
  set -- $mounted_geometry
  [ "$#" = 2 ] || exit 1
  if [ "$raw_cluster" != "$1" ] || [ "$raw_count" != "$2" ]; then
    hawi_error 'Menu filesystem layout mismatch; offline recovery required'
    exit 1
  fi
)
hawi_menu_digest() (
  cd "$1" || exit 1
  {
    find . -type d -print
    find . -type f -exec sha256sum {} \;
  } | LC_ALL=C sort | sha256sum | awk '{print $1}'
)
hawi_snapshot_menu() {
  if [ ! -f "$HAWI_WORK/qmcs.mounted" ]; then
    hawi_snapshot_part qmcs
    return $?
  fi
  hawi_menu_mounted || return 1
  mkdir "$HAWI_WORK/before/qmcs-files" || return 1
  for hawi_component in EFI efisp; do
    [ ! -L "$HAWI_MENU/$hawi_component" ] || return 1
    if [ -e "$HAWI_MENU/$hawi_component" ]; then
      [ -d "$HAWI_MENU/$hawi_component" ] || return 1
      cp -r "$HAWI_MENU/$hawi_component" "$HAWI_WORK/before/qmcs-files/" || return 1
    fi
  done
  hawi_menu_digest "$HAWI_WORK/before/qmcs-files" >"$HAWI_WORK/before/qmcs-files.sha256"
}
hawi_restore_menu() (
  source_tree=$1
  phase=$2
  hawi_menu_mounted || exit 1
  hawi_menu_check_geometry || exit 1
  [ "$(hawi_line "$HAWI_WORK/qmcs.mounted")" = "$HAWI_MENU" ] || exit 1
  for component in EFI efisp; do
    stage="$HAWI_MENU/.hawi-stage-$HAWI_ID-$phase-$component"
    held="$HAWI_MENU/.hawi-held-$HAWI_ID-$phase-$component"
    [ ! -e "$stage" ] && [ ! -e "$held" ] || exit 1
    if [ -d "$source_tree/$component" ]; then
      cp -r "$source_tree/$component" "$stage" || exit 1
      sync
      [ "$(hawi_menu_digest "$source_tree/$component")" = "$(hawi_menu_digest "$stage")" ] || exit 1
    fi
    if [ -e "$HAWI_MENU/$component" ]; then mv "$HAWI_MENU/$component" "$held" || exit 1; fi
    if [ -d "$stage" ]; then mv "$stage" "$HAWI_MENU/$component" || exit 1; fi
  done
  sync
  for component in EFI efisp; do
    if [ -d "$source_tree/$component" ]; then
      [ "$(hawi_menu_digest "$source_tree/$component")" = "$(hawi_menu_digest "$HAWI_MENU/$component")" ] || exit 1
    else
      [ ! -e "$HAWI_MENU/$component" ] || exit 1
    fi
  done
)
hawi_menu_cleanup() {
  hawi_menu_mounted || return 1
  for hawi_phase in apply rollback; do
    for hawi_component in EFI efisp; do
      for hawi_kind in stage held; do
        hawi_owned="$HAWI_MENU/.hawi-$hawi_kind-$HAWI_ID-$hawi_phase-$hawi_component"
        if [ -d "$hawi_owned" ]; then rm -rf "$hawi_owned" || return 1; fi
      done
    done
  done
}
hawi_build_menu() {
  if [ -f "$HAWI_WORK/qmcs.mounted" ]; then
    mkdir -p "$HAWI_WORK/after/qmcs-files/EFI/Boot" || return 1
    cp "$MODDIR/BootMenu.efi" "$HAWI_WORK/after/qmcs-files/EFI/Boot/BootMenu.efi" || return 1
  else
    "$MODDIR/bin/hawi_image" qmcs "$HAWI_WORK/before/qmcs.img" "$MODDIR/BootMenu.efi" "$(blockdev --getss "$HAWI_BY_NAME/qmcs")" "$HAWI_WORK/after/qmcs.img" || return 1
    hawi_hash "$HAWI_WORK/after/qmcs.img" >"$HAWI_WORK/after/qmcs.sha256" || return 1
  fi
}
hawi_menu_remount() {
  [ -f "$HAWI_WORK/qmcs.mount" ] || return 0
  hawi_point=$(sed -n '1p' "$HAWI_WORK/qmcs.mount")
  hawi_options=$(sed -n '2p' "$HAWI_WORK/qmcs.mount")
  [ "$hawi_point" = /mnt/vendor/qmcs ] && [ -n "$hawi_options" ] || return 1
  grep -q " $hawi_point " /proc/mounts && return 0
  hawi_menu_node=$(hawi_node qmcs) || return 1
  mount -t vfat -o "$hawi_options" "$hawi_menu_node" "$hawi_point"
}
hawi_preflight() {
  [ "$(id -u)" = 0 ] || hawi_error 'Root required' || return 1
  [ "$(getprop ro.product.model)" = PYB110 ] || hawi_error 'Unsupported device' || return 1
  case "$(getprop ro.soc.model):$(getprop ro.board.platform)" in SM8975:* | *:hawi) ;;
  *)
    hawi_error 'Unsupported platform'
    return 1
    ;;
  esac
  hawi_current >/dev/null || return 1
  grep -q " $HAWI_PERSIST " /proc/mounts || hawi_error 'persist is not mounted' || return 1
  [ ! -L "$HAWI_STATE" ] && [ ! -L "$HAWI_DEST" ] || return 1
  for _tool in sha256sum blockdev dd cmp readlink stat sync cp mv; do
    command -v "$_tool" >/dev/null 2>&1 || return 1
  done
  hawi_serial=$(getprop ro.serialno)
  [ -n "$hawi_serial" ] || return 1
  hawi_device=$(printf '%s' "PYB110:$hawi_serial" | sha256sum | awk '{print $1}')
  if [ -f "$HAWI_STATE/device" ]; then
    [ "$hawi_device" = "$(hawi_line "$HAWI_STATE/device")" ] || hawi_error 'Backup device mismatch' || return 1
  fi
}
hawi_snapshot_part() {
  hawi_part=$1
  hawi_block=$(hawi_node "$hawi_part") || return 1
  [ ! -L "$HAWI_WORK/before/$hawi_part.img" ] || return 1
  printf '%s\n' "$hawi_block" >"$HAWI_WORK/$hawi_part.node" || return 1
  blockdev --getro "$hawi_block" >"$HAWI_WORK/$hawi_part.ro" || return 1
  dd if="$hawi_block" of="$HAWI_WORK/before/$hawi_part.img" bs=4M >/dev/null 2>&1 || return 1
  [ "$(stat -c %s "$HAWI_WORK/before/$hawi_part.img")" = "$(blockdev --getsize64 "$hawi_block")" ] || return 1
  hawi_hash "$HAWI_WORK/before/$hawi_part.img" >"$HAWI_WORK/before/$hawi_part.sha256" || return 1
  [ "$(hawi_hash "$hawi_block")" = "$(hawi_line "$HAWI_WORK/before/$hawi_part.sha256")" ]
}
hawi_check_backup() (
  hawi_saved=$1
  [ -f "$hawi_saved.img" ] && [ ! -L "$hawi_saved.img" ] &&
    [ "$(hawi_hash "$hawi_saved.img")" = "$(hawi_line "$hawi_saved.sha256")" ]
)
hawi_write_part() (
  part=$1
  image=$2
  node=$(hawi_node "$part") || exit 1
  [ "$node" = "$(hawi_line "$HAWI_WORK/$part.node")" ] || exit 1
  [ "$(stat -c %s "$image")" = "$(blockdev --getsize64 "$node")" ] || exit 1
  original_ro=$(hawi_line "$HAWI_WORK/$part.ro")
  case "$original_ro" in 0 | 1) ;; *) exit 1 ;; esac
  result=0
  blockdev --setrw "$node" || exit 1
  dd if="$image" of="$node" bs=4M conv=fsync >/dev/null 2>&1 || result=1
  sync
  [ "$(hawi_hash "$node")" = "$(hawi_hash "$image")" ] || result=1
  if [ "$original_ro" = 1 ]; then blockdev --setro "$node" || result=1; fi
  exit "$result"
)
hawi_restore_tree() {
  hawi_tree=$1
  hawi_phase=${2:-apply}
  hawi_stage="$HAWI_PERSIST/.hawi-restore-$HAWI_ID-$hawi_phase"
  [ ! -e "$hawi_stage" ] && [ ! -L "$hawi_stage" ] || return 1
  if [ -d "$hawi_tree/efisp" ]; then cp -a "$hawi_tree/efisp" "$hawi_stage" || return 1; fi
  if [ -e "$HAWI_DEST" ]; then
    [ ! -e "$HAWI_PERSIST/.hawi-recovered-$HAWI_ID-$hawi_phase" ] || return 1
    mv "$HAWI_DEST" "$HAWI_PERSIST/.hawi-recovered-$HAWI_ID-$hawi_phase" || return 1
  fi
  if [ -d "$hawi_stage" ]; then mv "$hawi_stage" "$HAWI_DEST" || return 1; fi
  sync
}
hawi_rollback() {
  hawi_failed=0
  for hawi_part in uefisecapp_a uefisecapp_b qmcs; do
    [ -f "$HAWI_WORK/$hawi_part.changing" ] || continue
    if [ "$hawi_part" = qmcs ] && [ -f "$HAWI_WORK/qmcs.mounted" ]; then
      [ "$(hawi_menu_digest "$HAWI_WORK/before/qmcs-files")" = "$(hawi_line "$HAWI_WORK/before/qmcs-files.sha256")" ] &&
        hawi_restore_menu "$HAWI_WORK/before/qmcs-files" rollback || hawi_failed=1
      continue
    fi
    hawi_check_backup "$HAWI_WORK/before/$hawi_part" &&
      hawi_write_part "$hawi_part" "$HAWI_WORK/before/$hawi_part.img" || hawi_failed=1
  done
  if [ -f "$HAWI_WORK/persist-changing" ]; then
    hawi_restore_tree "$HAWI_WORK/before" rollback || hawi_failed=1
  fi
  if [ "$hawi_failed" = 0 ]; then
    if [ -f "$HAWI_WORK/qmcs.mounted" ]; then hawi_menu_cleanup || return 1; fi
    [ -d "$HAWI_WORK/before/metadata/slots" ] || return 1
    rm -f "$HAWI_STATE/ready" "$HAWI_STATE/original" "$HAWI_STATE/slots/_a" "$HAWI_STATE/slots/_b"
    cp -a "$HAWI_WORK/before/metadata/." "$HAWI_STATE/" || return 1
    rm -f "$HAWI_STATE/pending"
    touch "$HAWI_WORK/rolled-back"
  fi
  return "$hawi_failed"
}
hawi_finish() {
  hawi_exit=$?
  if [ "$(hawi_line "$HAWI_STATE/pending")" = "$HAWI_ID" ]; then
    if ! hawi_rollback; then
      hawi_error "Recovery required: $HAWI_WORK"
      hawi_exit=1
    fi
  fi
  hawi_menu_remount || {
    hawi_error 'Menu volume could not be remounted'
    hawi_exit=1
  }
  rm -f "$HAWI_STATE/lock/pid"
  rmdir "$HAWI_STATE/lock" 2>/dev/null
  trap - EXIT
  exit "$hawi_exit"
}
hawi_prepare() {
  hawi_target=$1
  [ -z "$(find "$HAWI_DEST" -type l 2>/dev/null)" ] || hawi_error 'Linked boot files are unsupported' || return 1
  hawi_snapshot_menu && hawi_snapshot_part "uefisecapp$hawi_target" || return 1
  hawi_input="$HAWI_BY_NAME/android_esp$hawi_target"
  [ -b "$hawi_input" ] || hawi_input="$HAWI_BY_NAME/abl$hawi_target"
  [ -b "$hawi_input" ] || return 1
  mkdir "$HAWI_WORK/loader" || return 1
  "$MODDIR/bin/extractfv" -o "$HAWI_WORK/loader" "$hawi_input" || return 1
  "$MODDIR/bin/patch_abl" "$HAWI_WORK/loader/LinuxLoader.efi" "$HAWI_WORK/boot.efi" || return 1
  hawi_stock="$HAWI_WORK/before/uefisecapp$hawi_target.img"
  hawi_previous=$(hawi_line "$HAWI_STATE/slots/$hawi_target")
  if hawi_id_valid "$hawi_previous" &&
    [ -f "$HAWI_STATE/transactions/$hawi_previous/committed" ] &&
    [ "$(hawi_hash "$hawi_stock")" = "$(hawi_line "$HAWI_STATE/transactions/$hawi_previous/after/uefisecapp$hawi_target.sha256")" ]; then
    hawi_stock="$HAWI_STATE/transactions/$hawi_previous/stock-ta.img"
    hawi_check_backup "${hawi_stock%.img}" || return 1
  fi
  cp "$hawi_stock" "$HAWI_WORK/stock-ta.img" || return 1
  hawi_hash "$HAWI_WORK/stock-ta.img" >"$HAWI_WORK/stock-ta.sha256" || return 1
  "$MODDIR/bin/hawi_ta" "$HAWI_WORK/stock-ta.img" "$HAWI_WORK/after/uefisecapp$hawi_target.img" || return 1
  hawi_build_menu || return 1
  mkdir "$HAWI_WORK/efisp" || return 1
  if [ -d "$HAWI_DEST" ]; then cp -a "$HAWI_DEST/." "$HAWI_WORK/efisp/" || return 1; fi
  if [ -f "$HAWI_WORK/efisp/BOOTENTRIES" ]; then cp "$HAWI_WORK/efisp/BOOTENTRIES" "$HAWI_WORK/entries.saved" || return 1; fi
  cp -r "$MODDIR/efisp/." "$HAWI_WORK/efisp/" || return 1
  if [ -f "$HAWI_WORK/entries.saved" ]; then
    cp "$HAWI_WORK/entries.saved" "$HAWI_WORK/efisp/BOOTENTRIES" || return 1
    if ! grep -Fxq 'Android:boot.efi' "$HAWI_WORK/efisp/BOOTENTRIES"; then
      printf '\nAndroid:boot.efi\n' >>"$HAWI_WORK/efisp/BOOTENTRIES" || return 1
    fi
  fi
  cp "$HAWI_WORK/boot.efi" "$HAWI_WORK/efisp/boot.efi" || return 1
  cp "$HAWI_WORK/loader/LinuxLoader.efi" "$HAWI_WORK/efisp/boot_backup.efi" || return 1
  if [ ! -e "$HAWI_WORK/efisp/settings.fat" ]; then
    "$MODDIR/bin/hawi_image" settings "$HAWI_WORK/efisp/settings.fat" || return 1
  fi
  [ -f "$HAWI_WORK/efisp/settings.fat" ] && [ ! -L "$HAWI_WORK/efisp/settings.fat" ] || return 1
  "$MODDIR/bin/hawi_image" check-settings "$HAWI_WORK/efisp/settings.fat" || return 1
  for hawi_part in "uefisecapp$hawi_target"; do
    hawi_hash "$HAWI_WORK/after/$hawi_part.img" >"$HAWI_WORK/after/$hawi_part.sha256" || return 1
  done
}
hawi_run() (
  hawi_action=$1
  hawi_target=$2
  hawi_preflight || exit 1
  case "$hawi_target" in _a | _b) ;; *) exit 1 ;; esac
  HAWI_ID="$(date +%s)-$$"
  if [ "$hawi_action" = debug ]; then
    HAWI_WORK="$MODDIR/tmp/prepare-$HAWI_ID"
    mkdir -p "$HAWI_WORK/before" "$HAWI_WORK/after" || exit 1
    hawi_menu_prepare || exit 1
    hawi_prepare "$hawi_target"
    exit $?
  fi
  umask 077
  mkdir -p "$HAWI_STATE/transactions" "$HAWI_STATE/slots" || exit 1
  if ! mkdir "$HAWI_STATE/lock" 2>/dev/null; then
    hawi_pid=$(hawi_line "$HAWI_STATE/lock/pid")
    case "$hawi_pid" in '' | *[!0-9]*) exit 1 ;; esac
    ! kill -0 "$hawi_pid" 2>/dev/null || hawi_error 'Another operation owns the installation' || exit 1
    rm -f "$HAWI_STATE/lock/pid" && rmdir "$HAWI_STATE/lock" && mkdir "$HAWI_STATE/lock" || exit 1
  fi
  printf '%s\n' "$$" >"$HAWI_STATE/lock/pid"
  trap hawi_finish EXIT
  trap 'exit 1' INT TERM HUP
  hawi_recovery_source="$MODDIR/bin/hawi.sh"
  [ -f "$hawi_recovery_source" ] || hawi_recovery_source="$HAWI_STATE/hawi.sh"
  cp "$hawi_recovery_source" "$HAWI_STATE/hawi.sh.new" && mv "$HAWI_STATE/hawi.sh.new" "$HAWI_STATE/hawi.sh" || exit 1
  if [ -x "$MODDIR/bin/hawi_image" ]; then
    cp "$MODDIR/bin/hawi_image" "$HAWI_STATE/hawi_image.new" && mv "$HAWI_STATE/hawi_image.new" "$HAWI_STATE/hawi_image" || exit 1
    chmod 0700 "$HAWI_STATE/hawi_image" || exit 1
  fi
  cat >"$HAWI_STATE/restore.sh" <<'HAWI_RECOVERY'
#!/system/bin/sh
HAWI_RECOVERY_DIR=${0%/*}
MODDIR=$HAWI_RECOVERY_DIR
. "$HAWI_RECOVERY_DIR/hawi.sh"
hawi_target=$(hawi_current) || exit 1
hawi_run restore "$hawi_target"
HAWI_RECOVERY
  chmod 0700 "$HAWI_STATE/hawi.sh" "$HAWI_STATE/restore.sh" || exit 1
  if [ ! -f "$HAWI_STATE/device" ]; then printf '%s\n' "$hawi_device" >"$HAWI_STATE/device" || exit 1; fi
  if [ -f "$HAWI_STATE/pending" ]; then
    [ "$hawi_action" = restore ] || hawi_error 'Restore the interrupted operation first' || exit 1
    HAWI_ID=$(hawi_line "$HAWI_STATE/pending")
    hawi_id_valid "$HAWI_ID" || exit 1
    HAWI_WORK="$HAWI_STATE/transactions/$HAWI_ID"
    hawi_menu_prepare || exit 1
    hawi_rollback || exit 1
    exit 0
  fi
  HAWI_WORK="$HAWI_STATE/transactions/$HAWI_ID"
  mkdir "$HAWI_WORK" && mkdir "$HAWI_WORK/before" "$HAWI_WORK/after" || exit 1
  mkdir -p "$HAWI_WORK/before/metadata/slots" || exit 1
  for hawi_meta in original ready slots/_a slots/_b; do
    if [ -f "$HAWI_STATE/$hawi_meta" ]; then cp "$HAWI_STATE/$hawi_meta" "$HAWI_WORK/before/metadata/$hawi_meta" || exit 1; fi
  done
  hawi_menu_prepare || exit 1
  [ -z "$(find "$HAWI_DEST" -type l 2>/dev/null)" ] || hawi_error 'Linked boot files are unsupported' || exit 1
  if [ -d "$HAWI_DEST" ]; then cp -a "$HAWI_DEST" "$HAWI_WORK/before/efisp" || exit 1; fi
  case "$hawi_action" in
  install | ota)
    if [ "$hawi_action" = ota ]; then [ -f "$HAWI_STATE/ready" ] || exit 1; fi
    hawi_prepare "$hawi_target" || exit 1
    ;;
  menu)
    [ -f "$HAWI_STATE/ready" ] || exit 1
    hawi_snapshot_menu && hawi_build_menu || exit 1
    mkdir "$HAWI_WORK/efisp" && cp -a "$HAWI_DEST/." "$HAWI_WORK/efisp/" || exit 1
    cp -r "$MODDIR/efisp/tools" "$HAWI_WORK/efisp/" || exit 1
    ;;
  restore)
    hawi_original=$(hawi_line "$HAWI_STATE/original")
    hawi_id_valid "$hawi_original" || exit 1
    hawi_origin="$HAWI_STATE/transactions/$hawi_original/before"
    hawi_snapshot_menu || exit 1
    if [ -f "$HAWI_WORK/qmcs.mounted" ]; then
      if [ -d "$hawi_origin/qmcs-files" ]; then
        [ "$(hawi_menu_digest "$hawi_origin/qmcs-files")" = "$(hawi_line "$hawi_origin/qmcs-files.sha256")" ] || exit 1
        cp -r "$hawi_origin/qmcs-files" "$HAWI_WORK/after/qmcs-files" || exit 1
      else
        hawi_check_backup "$hawi_origin/qmcs" || exit 1
        "$HAWI_STATE/hawi_image" export-boot "$hawi_origin/qmcs.img" "$HAWI_WORK/after/qmcs-files" || exit 1
      fi
    else
      hawi_check_backup "$hawi_origin/qmcs" || exit 1
      cp "$hawi_origin/qmcs.img" "$HAWI_WORK/after/qmcs.img" || exit 1
    fi
    for hawi_slot in _a _b; do
      hawi_previous=$(hawi_line "$HAWI_STATE/slots/$hawi_slot")
      [ -n "$hawi_previous" ] || continue
      hawi_id_valid "$hawi_previous" || exit 1
      hawi_saved="$HAWI_STATE/transactions/$hawi_previous"
      [ -f "$hawi_saved/committed" ] && hawi_check_backup "$hawi_saved/stock-ta" || exit 1
      [ "$(hawi_hash "$HAWI_BY_NAME/uefisecapp$hawi_slot")" = "$(hawi_line "$hawi_saved/after/uefisecapp$hawi_slot.sha256")" ] || hawi_error 'Firmware changed; use its matching backup' || exit 1
      hawi_snapshot_part "uefisecapp$hawi_slot" || exit 1
      cp "$hawi_saved/stock-ta.img" "$HAWI_WORK/after/uefisecapp$hawi_slot.img" || exit 1
    done
    if [ -d "$hawi_origin/efisp" ]; then cp -a "$hawi_origin/efisp" "$HAWI_WORK/efisp" || exit 1; fi
    ;;
  *) exit 1 ;;
  esac
  printf '%s\n' "$HAWI_ID" >"$HAWI_STATE/pending.new" && mv "$HAWI_STATE/pending.new" "$HAWI_STATE/pending" || exit 1
  sync
  touch "$HAWI_WORK/persist-changing" || exit 1
  hawi_restore_tree "$HAWI_WORK" || exit 1
  if [ -d "$HAWI_WORK/after/qmcs-files" ]; then
    touch "$HAWI_WORK/qmcs.changing" && sync || exit 1
    hawi_restore_menu "$HAWI_WORK/after/qmcs-files" apply || exit 1
  fi
  for hawi_part in qmcs uefisecapp_a uefisecapp_b; do
    [ -f "$HAWI_WORK/after/$hawi_part.img" ] || continue
    touch "$HAWI_WORK/$hawi_part.changing" && sync || exit 1
    hawi_write_part "$hawi_part" "$HAWI_WORK/after/$hawi_part.img" || exit 1
  done
  touch "$HAWI_WORK/committed" || exit 1
  if [ "$hawi_action" = restore ]; then
    rm -f "$HAWI_STATE/ready" "$HAWI_STATE/slots/_a" "$HAWI_STATE/slots/_b" "$HAWI_STATE/original"
  else
    if [ ! -f "$HAWI_STATE/original" ]; then printf '%s\n' "$HAWI_ID" >"$HAWI_STATE/original" || exit 1; fi
    if [ "$hawi_action" != menu ]; then
      printf '%s\n' "$HAWI_ID" >"$HAWI_STATE/slots/$hawi_target.new" &&
        mv "$HAWI_STATE/slots/$hawi_target.new" "$HAWI_STATE/slots/$hawi_target" || exit 1
    fi
    touch "$HAWI_STATE/ready" || exit 1
  fi
  sync
  rm -f "$HAWI_STATE/pending" || exit 1
  if [ -d "$HAWI_PERSIST/.hawi-recovered-$HAWI_ID-apply" ]; then
    rm -rf "$HAWI_PERSIST/.hawi-recovered-$HAWI_ID-apply"
  fi
  if [ -f "$HAWI_WORK/qmcs.mounted" ]; then
    hawi_menu_cleanup || exit 1
  fi
)
