#!/system/bin/sh

if [ -z "$MODDIR" ]; then
  MODDIR=$(CDPATH= cd -- "$(dirname "$0")/.." 2>/dev/null && pwd)
fi
if [ -z "$MODDIR" ]; then
  echo 'ERROR=MODDIR detection failed' >&2
  exit 1
fi

export MODPATH=$MODDIR
export BINDIR=$MODDIR/bin
export KSU_MODULE=${KSU_MODULE:-gbl_root_hawi}
. "$BINDIR/hawi.sh"

USER_LANG=$(ksud module config get user_lang 2>/dev/null)
case "$USER_LANG" in zh | en) ;; *) USER_LANG=$(hawi_line "$HAWI_STATE/language") ;; esac
case "$USER_LANG" in
zh | en) ;;
*)
  case "$(sed -n 's/^name=//p' "$MODDIR/module.prop")" in
  '假回锁') USER_LANG=zh ;;
  'Fake BL EFISP') USER_LANG=en ;;
  esac
  ;;
esac
case "$USER_LANG" in
zh | en) LANG=$USER_LANG ;;
*)
  SYSTEM_LOCALE=$(getprop persist.sys.locale 2>/dev/null)
  [ -n "$SYSTEM_LOCALE" ] || SYSTEM_LOCALE=$(getprop ro.product.locale 2>/dev/null)
  case "$SYSTEM_LOCALE" in
  zh*) LANG=zh ;;
  *) LANG=en ;;
  esac
  ;;
esac

if [ "$LANG" = "zh" ]; then
  TEXT_IDLE="等待操作"
  TEXT_NO_SLOT="无法识别当前槽位"
  TEXT_CURRENT_SLOT_LABEL="当前槽位"
  TEXT_FLASHING="正在处理，目标槽位"
  TEXT_PATCH_ONLY="分区修补任务运行中"
  TEXT_DEBUG_MODE="正在生成预览文件"
  TEXT_DEBUG_DONE="调试任务已完成，文件保存在"
  TEXT_PATCH_FAILED="补丁应用失败"
  TEXT_UPDATING_BDS_TOOLS="正在更新菜单"
  TEXT_BDS_TOOLS_OK="菜单更新完成"
  TEXT_SET_RW_FAILED="分区设置可写失败"
  TEXT_ALL_OK="处理完成"
  TEXT_BUSY="任务正在运行"
  TEXT_LOG_CLEARED="日志已清空"
  TEXT_PATCH_START="分区修补任务运行中"
  TEXT_PATCH_VENDORBOOT_START="修补 vendor_boot"
  TEXT_PATCH_VENDORBOOT_DONE="vendor_boot 修补完成"
  TEXT_PATCH_SUPER_START="修补 super 分区"
  TEXT_PATCH_SUPER_DONE="super 修补完成"
  TEXT_PATCH_DEBUG_SAVE="调试模式：跳过实际刷写"
  TEXT_PATCH_NO_SELECTED="未勾选任何需要修补的分区"
  TEXT_PATCH_BOTH_ERR="不能同时修补 vendor_boot 和 super"
  TEXT_PATCH_ERR="分区修补出错"
  TEXT_PATCH_DONE="分区修补任务已完成"
  TEXT_BIN_NOT_FOUND="修补文件未找到"
  TEXT_PATCH_SLOT="目标槽位"
else
  TEXT_IDLE="Waiting"
  TEXT_NO_SLOT="Cannot detect current slot"
  TEXT_CURRENT_SLOT_LABEL="Current slot"
  TEXT_FLASHING="Working on slot"
  TEXT_PATCH_ONLY="Partition patch task running"
  TEXT_DEBUG_MODE="Preparing preview files"
  TEXT_DEBUG_DONE="Debug task completed"
  TEXT_PATCH_FAILED="Patch failed"
  TEXT_UPDATING_BDS_TOOLS="Updating menu"
  TEXT_BDS_TOOLS_OK="Menu updated"
  TEXT_SET_RW_FAILED="setrw failed"
  TEXT_ALL_OK="Completed"
  TEXT_BUSY="Task running"
  TEXT_LOG_CLEARED="Log cleared"
  TEXT_PATCH_START="Partition patch task running"
  TEXT_PATCH_VENDORBOOT_START="Patch vendor_boot"
  TEXT_PATCH_VENDORBOOT_DONE="vendor_boot patched"
  TEXT_PATCH_SUPER_START="Patch super partition"
  TEXT_PATCH_SUPER_DONE="super patched"
  TEXT_PATCH_DEBUG_SAVE="Debug mode: skip actual flash"
  TEXT_PATCH_NO_SELECTED="No partition selected for patching"
  TEXT_PATCH_BOTH_ERR="Cannot patch vendor_boot and super at the same time"
  TEXT_PATCH_ERR="Partition patch error"
  TEXT_PATCH_DONE="Partition patch task completed"
  TEXT_BIN_NOT_FOUND="Binary not found"
  TEXT_PATCH_SLOT="Target slot"
fi

RUNTIME_DIR="$MODDIR/tmp"
BY_NAME_DIR="/dev/block/by-name"
PERSIST_MNT="/mnt/vendor/persist"
EFISP_DIR="$PERSIST_MNT/efisp"
BDS_EFI="$MODDIR/BootMenu.efi"
IMAGE_NAMES="qmcs uefisecapp"
LOG_FILE="$HAWI_STATE/operation.log"
COMMAND_LOG="$RUNTIME_DIR/command.log"
STATE_FILE="$RUNTIME_DIR/state"
MESSAGE_FILE="$RUNTIME_DIR/message"
UPDATED_FILE="$RUNTIME_DIR/updated"
TASK_FILE="$RUNTIME_DIR/task_id"
PID_FILE="$RUNTIME_DIR/flash.pid"
LOCK_DIR="$RUNTIME_DIR/flash.lock"
export PATH=/data/adb/ksu/bin:/system/bin:/system/xbin:$PATH
RUNTIME_READY=0

timestamp() { date '+%Y-%m-%d %H:%M:%S'; }
read_line() { [ -f "$1" ] && IFS= read -r _line <"$1" && printf "%s\n" "$_line"; }
emit() { printf "%s\n" "$1"; }

ensure_runtime() {
  [ "$RUNTIME_READY" = "1" ] && return
  [ ! -L "$HAWI_STATE" ] || return 1
  (
    umask 077
    mkdir -p "$RUNTIME_DIR" "$HAWI_STATE"
  ) || return 1
  [ -f "$LOG_FILE" ] || : >"$LOG_FILE"
  [ -f "$STATE_FILE" ] || echo idle >"$STATE_FILE"
  [ -f "$MESSAGE_FILE" ] || echo "$TEXT_IDLE" >"$MESSAGE_FILE"
  [ -f "$UPDATED_FILE" ] || timestamp >"$UPDATED_FILE"
  [ -f "$TASK_FILE" ] || echo 0 >"$TASK_FILE"
  RUNTIME_READY=1
}

write_state() {
  ensure_runtime
  echo "$1" >"$STATE_FILE"
  echo "$2" >"$MESSAGE_FILE"
  timestamp >"$UPDATED_FILE"
}

write_log() {
  ensure_runtime
  echo "[$(timestamp)] $*" >>"$LOG_FILE"
}

log_failure_reason() {
  _failure_label="$1"
  _failure_file="$2"
  _failure_reason=""
  if [ -s "$_failure_file" ]; then
    _failure_reason=$(sed '/^[[:space:]]*$/d' "$_failure_file" | tail -n 1 | tr '\r\n' ' ' | cut -c 1-240)
  fi
  if [ -n "$_failure_reason" ]; then
    write_log "$_failure_label: $_failure_reason"
  else
    write_log "$_failure_label"
  fi
}

run_quiet() (
  _quiet_failure="$1"
  shift
  : >"$COMMAND_LOG"
  "$@" >"$COMMAND_LOG" 2>&1
  _quiet_result=$?
  if [ "$_quiet_result" -ne 0 ]; then
    log_failure_reason "$_quiet_failure" "$COMMAND_LOG"
  fi
  rm -f "$COMMAND_LOG"
  return "$_quiet_result"
)

detect_current_slot() {
  case "$(getprop ro.boot.slot_suffix 2>/dev/null)" in
  _a) echo _a ;;
  _b) echo _b ;;
  *) return 1 ;;
  esac
}

other_slot() {
  case "$1" in
  _a) echo _b ;;
  _b) echo _a ;;
  *) return 1 ;;
  esac
}

slot_suffix_to_letter() {
  echo "${1#_}"
}

partition_path() { echo "$BY_NAME_DIR/$1$2"; }

set_partition_writable() {
  _partition="$1"
  if [ ! -b "$_partition" ]; then
    write_log "block device not found: $_partition"
    return 1
  fi

  _attempt=1
  while [ "$_attempt" -le 3 ]; do
    : >"$COMMAND_LOG"
    if blockdev --setrw "$_partition" >"$COMMAND_LOG" 2>&1; then
      rm -f "$COMMAND_LOG"
      return 0
    fi
    sync
    sleep 1
    _attempt=$((_attempt + 1))
  done
  log_failure_reason "$TEXT_SET_RW_FAILED: $_partition" "$COMMAND_LOG"
  rm -f "$COMMAND_LOG"
  return 1
}

current_pid() {
  [ -f "$PID_FILE" ] || return 1
  pid=$(tr -d '[:space:]' <"$PID_FILE")
  case "$pid" in '' | *[!0-9]*) return 1 ;; esac
  kill -0 "$pid" 2>/dev/null && echo "$pid" && return 0
  rm -f "$PID_FILE"
  rmdir "$LOCK_DIR" 2>/dev/null
  return 1
}

cleanup_lock() { rm -rf "$LOCK_DIR" "$PID_FILE" "$COMMAND_LOG" "$RUNTIME_DIR/patch.log"; }

print_status() {
  ensure_runtime
  current_slot=$(detect_current_slot)
  target_slot=$(other_slot "$current_slot")
  _state=$(read_line "$STATE_FILE")
  running=0
  pid=""
  case "$_state" in
  success | warning | error) ;;
  *)
    pid=$(current_pid)
    [ -n "$pid" ] && running=1
    ;;
  esac
  _msg=$(read_line "$MESSAGE_FILE")
  _upd=$(read_line "$UPDATED_FILE")
  _task=$(read_line "$TASK_FILE")

  out="CURRENT_SLOT=$current_slot|TARGET_SLOT=$target_slot|RUNNING=$running|PID=$pid|STATE=$_state|MESSAGE=$_msg|UPDATED_AT=$_upd|TASK_ID=$_task|USER_LANG=$LANG|INSTALLED=$([ -f "$HAWI_STATE/ready" ] && echo 1 || echo 0)|RECOVERY_REQUIRED=$([ -f "$HAWI_STATE/pending" ] && echo 1 || echo 0)"
  emit "$out"
}

exec_patch_by_args() {
  arg_str="$1"
  slot_override="$2"

  arg_super=0
  arg_vendor_boot=0
  arg_debug=0
  case ",$arg_str," in *,super=1,*) arg_super=1 ;; esac
  case ",$arg_str," in *,vendor_boot=1,*) arg_vendor_boot=1 ;; esac
  case ",$arg_str," in *,debug=1,*) arg_debug=1 ;; esac

  if [ "$arg_super" = "1" ] && [ "$arg_vendor_boot" = "1" ]; then
    write_log "$TEXT_PATCH_BOTH_ERR"
    return 1
  fi

  if [ "$arg_super" != "1" ] && [ "$arg_vendor_boot" != "1" ]; then
    write_log "$TEXT_PATCH_NO_SELECTED"
    return 2
  fi

  if [ -n "$slot_override" ]; then
    target_slot_suffix="$slot_override"
  else
    target_slot_suffix=$(detect_current_slot)
    [ -z "$target_slot_suffix" ] && {
      write_log "$TEXT_NO_SLOT"
      return 1
    }
  fi
  slot_letter=$(slot_suffix_to_letter "$target_slot_suffix")

  if [ "$arg_debug" != "1" ]; then
    patch_partition=$(partition_path vendor_boot "$target_slot_suffix")
    set_partition_writable "$patch_partition" || return 1
  fi

  _old_pwd="$PWD"
  cd "$BINDIR" || {
    write_log "$TEXT_BIN_NOT_FOUND: $BINDIR"
    return 1
  }

  if [ "$arg_vendor_boot" = "1" ]; then
    _patch_start=$TEXT_PATCH_VENDORBOOT_START
    _patch_done=$TEXT_PATCH_VENDORBOOT_DONE
    set -- patch_vendor "$slot_letter"
  else
    _patch_start=$TEXT_PATCH_SUPER_START
    _patch_done=$TEXT_PATCH_SUPER_DONE
    set -- patch_vendor "$slot_letter" super
  fi
  write_log "$_patch_start ($TEXT_PATCH_SLOT: $target_slot_suffix)"
  if [ "$arg_debug" = "1" ]; then
    write_log "$TEXT_PATCH_DEBUG_SAVE"
  else
    if [ -x "$BINDIR/patch_tools" ]; then
      if ! run_quiet "$TEXT_PATCH_ERR" "$BINDIR/patch_tools" "$@"; then
        cd "$_old_pwd"
        return 1
      fi
    else
      write_log "$TEXT_BIN_NOT_FOUND: patch_tools"
      cd "$_old_pwd"
      return 1
    fi
  fi
  write_log "$_patch_done ($TEXT_PATCH_SLOT: $target_slot_suffix)"

  cd "$_old_pwd"
}

run_patch() {
  arg_str="$1"

  ensure_runtime
  mkdir "$LOCK_DIR" 2>/dev/null || {
    write_log "$TEXT_BUSY"
    exit 1
  }
  echo $$ >"$PID_FILE"
  trap cleanup_lock EXIT INT TERM HUP
  : >"$LOG_FILE"

  current_slot=$(detect_current_slot)
  [ -z "$current_slot" ] && {
    write_log "$TEXT_NO_SLOT"
    write_state error "$TEXT_NO_SLOT"
    exit 1
  }
  write_state running "$TEXT_PATCH_START ($TEXT_CURRENT_SLOT_LABEL: $current_slot)"

  exec_patch_by_args "$arg_str"
  res=$?

  if [ $res -eq 1 ]; then
    write_state error "$TEXT_PATCH_ERR"
    exit 1
  elif [ $res -eq 2 ]; then
    write_state error "$TEXT_PATCH_NO_SELECTED"
    exit 0
  fi

  write_log "$TEXT_PATCH_DONE ($TEXT_CURRENT_SLOT_LABEL: $current_slot)"
  write_state success "$TEXT_PATCH_DONE ($TEXT_CURRENT_SLOT_LABEL: $current_slot)"
  exit 0
}

start_patch() {
  ensure_runtime
  [ -n "$(current_pid)" ] && {
    emit "ALREADY_RUNNING=1"
    return
  }
  task_id="$(date +%s)-$$"
  echo "$task_id" >"$TASK_FILE"
  write_state running "$TEXT_PATCH_START"
  setsid sh "$0" patch "$1" >/dev/null 2>&1 </dev/null &
  sleep 1
  if [ -n "$(current_pid)" ]; then
    emit "STARTED=1|TASK_ID=$task_id"
  else
    st=$(read_line "$STATE_FILE")
    [ -n "$st" ] && emit "FINISHED=$st|TASK_ID=$task_id" || emit "STARTED=0"
  fi
}

start_flash() {
  ensure_runtime
  [ -n "$(current_pid)" ] && {
    emit "ALREADY_RUNNING=1"
    return
  }
  task_id="$(date +%s)-$$"
  echo "$task_id" >"$TASK_FILE"
  case "$1" in
  update-bds-tools*) _start_msg="$TEXT_UPDATING_BDS_TOOLS" ;;
  skip-efisp*) _start_msg="$TEXT_PATCH_ONLY" ;;
  debug*) _start_msg="$TEXT_DEBUG_MODE" ;;
  *) _start_msg="$TEXT_FLASHING" ;;
  esac
  write_state running "$_start_msg"
  setsid sh "$0" flash "$1" >/dev/null 2>&1 </dev/null &
  sleep 1
  if [ -n "$(current_pid)" ]; then
    emit "STARTED=1|TASK_ID=$task_id"
  else
    st=$(read_line "$STATE_FILE")
    [ -n "$st" ] && emit "FINISHED=$st|TASK_ID=$task_id" || emit "STARTED=0"
  fi
}

print_log() { cat "$LOG_FILE"; }
tail_log() { tail -n200 "$LOG_FILE" | awk '{printf "%s@NL@", $0}'; }

clear_log() {
  ensure_runtime
  [ -n "$(current_pid)" ] && {
    emit "BUSY=1"
    return
  }
  : >"$LOG_FILE"
  write_state idle "$TEXT_LOG_CLEARED"
  emit "CLEARED=1"
}

set_language() {
  case "$1" in
  zh)
    _language_name="GBL Root Hawi"
    _language_description="启动菜单、系统升级与恢复"
    ;;
  en)
    _language_name="GBL Root Hawi"
    _language_description="Boot menu, system updates and recovery"
    ;;
  *) return 1 ;;
  esac
  if command -v ksud >/dev/null 2>&1; then
    ksud module config set user_lang "$1" >/dev/null 2>&1 || true
  fi
  [ ! -L "$HAWI_STATE" ] || return 1
  (
    umask 077
    mkdir -p "$HAWI_STATE" && printf '%s\n' "$1" >"$HAWI_STATE/language"
  ) || return 1
  sed -i "s|^name=.*|name=$_language_name|" "$MODDIR/module.prop" || return 1
  sed -i "s|^description=.*|description=$_language_description|" "$MODDIR/module.prop" || return 1
  emit "LANG=$1"
}

run_flash() {
  mode_full=$1
  base_mode=${mode_full%%,*}
  patch_args=""
  case "$mode_full" in *,*) patch_args=${mode_full#*,} ;; esac
  current_slot=$(detect_current_slot)
  target_slot=$(other_slot "$current_slot")
  [ -n "$current_slot" ] && [ -n "$target_slot" ] || return 1
  case "$base_mode" in
  install)
    operation=install
    target_slot=$current_slot
    ;;
  restore)
    operation=restore
    target_slot=$current_slot
    ;;
  update-bds-tools)
    operation=menu
    target_slot=$current_slot
    ;;
  debug)
    operation=debug
    [ -f "$HAWI_STATE/ready" ] || target_slot=$current_slot
    ;;
  update-efisp) operation=ota ;;
  skip-efisp) operation=patch ;;
  *) return 1 ;;
  esac
  ensure_runtime
  current_pid >/dev/null 2>&1 || true
  mkdir "$LOCK_DIR" 2>/dev/null || {
    emit 'ALREADY_RUNNING=1'
    return 1
  }
  echo $$ >"$PID_FILE"
  trap cleanup_lock EXIT
  trap 'exit 1' INT TERM HUP
  : >"$LOG_FILE"
  write_state running "$TEXT_FLASHING $target_slot"
  hawi_preflight >>"$LOG_FILE" 2>&1 || {
    write_state error "$TEXT_PATCH_FAILED"
    return 1
  }
  if [ "$operation" != patch ]; then
    if ! hawi_run "$operation" "$target_slot" >>"$LOG_FILE" 2>&1; then
      write_state error "$TEXT_PATCH_FAILED"
      return 1
    fi
  fi
  selected_patch=0
  case ",$patch_args," in *,vendor_boot=1,* | *,super=1,*) selected_patch=1 ;; esac
  if [ "$selected_patch" = 1 ] || [ "$operation" = patch ]; then
    if ! exec_patch_by_args "$patch_args" "$target_slot"; then
      write_state error "$TEXT_PATCH_ERR"
      return 1
    fi
  fi
  if [ "$operation" = debug ]; then
    write_state success "$TEXT_DEBUG_DONE"
  elif [ "$operation" = menu ]; then
    write_state success "$TEXT_BDS_TOOLS_OK"
  elif [ "$operation" = restore ]; then
    write_state success "$([ "$LANG" = zh ] && echo 恢复完成 || echo 'Restore completed')"
  else
    write_state success "$TEXT_ALL_OK"
  fi
}

case "$1" in
status) print_status ;;
install) run_flash install ;;
restore) run_flash restore ;;
flash) run_flash "$2" ;;
start) start_flash "$2" ;;
patch) run_patch "$2" ;;
start-patch) start_patch "$2" ;;
log)
  ensure_runtime
  print_log
  ;;
tail)
  ensure_runtime
  tail_log
  ;;
clear-log) clear_log ;;
set-language) set_language "$2" ;;
*) exit 1 ;;
esac
