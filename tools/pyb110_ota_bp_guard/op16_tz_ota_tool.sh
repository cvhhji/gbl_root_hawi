#!/system/bin/sh
# OnePlus 16 (PYB110) 17.0.2.301 -> 17.0.2.302 手机端交互式 BP 备份/验证/回写工具 (审计加固版)
# 适用环境: Termux (su) / MT管理器终端 (Root) / adb shell su
# 严格遵循 POSIX sh / Android mksh + toybox 语法

set -u
export PATH="/system/bin:/system/xbin:/vendor/bin:/data/adb/ksu/bin:$PATH"

# 默认备份目录：优先走 /data/media/0/Download（原生 F2FS 高速，且在手机“下载”目录直接可见）
if [ -d /data/media/0/Download ]; then
  BACKUP_DIR="/data/media/0/Download/op16_bp_backup"
else
  BACKUP_DIR="/sdcard/Download/op16_bp_backup"
fi

BP_DIR="$BACKUP_DIR/bp"
EXTRA_DIR="$BACKUP_DIR/extra"
BP_MANIFEST="$BACKUP_DIR/bp_sha256.txt"
EXTRA_MANIFEST="$BACKUP_DIR/extra_sha256.txt"
MODE_FILE="$BACKUP_DIR/mode.txt"

# 默认模式: full (全部 41 个 BP 分区, 约 545 MiB)；若之前备份过，启动时自动沿用上次备份模式
MODE="full"
if [ -f "$MODE_FILE" ]; then
  _saved_mode="$(tr -d ' \t\r\n' < "$MODE_FILE" 2>/dev/null)"
  case "$_saved_mode" in
    min8|full) MODE="$_saved_mode" ;;
  esac
fi

MIN8_PARTS="tz multiimgoem tz_oem_config uefi xbl_ramdump soccp modem dsp"
EXTRA33_PARTS="xbl xbl_config xbl_ac_config tme_fw tme_config \
hyp hyp_config hyp_ac_config bl31 \
tz_qti_config tz_ac_config uefi_dtb \
aop aop_config cpucp cpucp_dtb shrm_lp5 shrm_lp6 \
keymaster secretkeeper featenabler qecp imagefv \
pdp pdp_cdb qupfw dcd_oem vplan vplan_mini \
dcb pmic_psi bluetooth engineering_cdt"

get_parts() {
  if [ "$MODE" = "full" ]; then
    echo "$MIN8_PARTS $EXTRA33_PARTS"
  else
    echo "$MIN8_PARTS"
  fi
}

get_part_count() {
  if [ "$MODE" = "full" ]; then
    echo "41"
  else
    echo "8"
  fi
}

require_root() {
  if [ "$(id -u)" != "0" ]; then
    echo "[错误] 请使用 Root 权限运行，例如: su -c \"sh $0\""
    exit 1
  fi
  for _tool in dd sha256sum blockdev getprop awk tr grep wc sync; do
    if ! command -v "$_tool" >/dev/null 2>&1; then
      echo "[致命错误] 缺少必需系统工具: $_tool"
      exit 1
    fi
  done
}

detect_env() {
  MODEL="$(getprop ro.product.model 2>/dev/null)"
  SOC="$(getprop ro.soc.model 2>/dev/null)"
  BUILD="$(getprop ro.build.display.id 2>/dev/null)"
  CUR="$(getprop ro.boot.slot_suffix 2>/dev/null)"
  case "$CUR" in
    _a) TGT="_b" ;;
    _b) TGT="_a" ;;
    *)
      echo "[致命错误] 无法识别当前活跃槽位: '$CUR'"
      exit 1
      ;;
  esac
}

# 用 tr '\0' '\n' 规避不同版本 toybox/busybox grep 处理二进制 NUL 字节的兼容隐患
bin_has_str() {
  _f="$1"
  _s="$2"
  [ -e "$_f" ] || return 1
  tr '\0' '\n' < "$_f" 2>/dev/null | grep -Fq "$_s"
}

tz_ver_tag() {
  dev="$1"
  if [ ! -b "$dev" ]; then
    echo "缺失"
    return
  fi
  if bin_has_str "$dev" 'TZ.XF.6.1-00082.1-HAWI-1.180303.3'; then
    echo ".301漏洞版(1.180303.3, ARB=0)"
  elif bin_has_str "$dev" 'TZ.XF.6.1-00082.1-HAWI-1.180303.5'; then
    echo ".302封堵版(1.180303.5, ARB=1)"
  else
    echo "未知版本"
  fi
}

file_size() {
  wc -c < "$1" 2>/dev/null | tr -d ' \t\r\n'
}

sha256_of() {
  sha256sum "$1" 2>/dev/null | awk '{print $1}'
}

sha256_head() {
  head -c "$2" "$1" 2>/dev/null | sha256sum | awk '{print $1}'
}

manifest_get_hash() {
  mfile="$1"
  key="$2"
  [ -f "$mfile" ] || return 1
  awk -v k="$key" '$2 == k {print $1; exit}' "$mfile"
}

check_free_space_mb() {
  _dir="$1"
  _need_mb="$2"
  _avail_kb="$(df -k "$_dir" 2>/dev/null | awk 'NF>=4 {a=$(NF-2)} END {print a}')"
  case "$_avail_kb" in
    ''|*[!0-9]*) return 0 ;;
  esac
  _avail_mb=$((_avail_kb / 1024))
  if [ "$_avail_mb" -lt "$_need_mb" ]; then
    echo "[阻止] 可用存储空间不足: 当前 ${_avail_mb} MiB，至少需要 ${_need_mb} MiB"
    return 1
  fi
  return 0
}

pause_enter() {
  printf "\n按回车键返回主菜单..."
  read -r _dummy
}

# ==========================================================
# 功能 1：备份当前活跃槽 BP 分区 + 伪回锁留底分区，并立即校验
# ==========================================================
do_backup() {
  echo ""
  echo "=========================================="
  echo "  [1] 备份当前活跃槽 ($CUR) 分区 [模式: $MODE]"
  echo "=========================================="

  if [ "$MODEL" != "PYB110" ]; then
    echo "[阻止] 机型为 '$MODEL'，不是 PYB110，拒绝执行！"
    return 1
  fi

  tz_cur_tag="$(tz_ver_tag "/dev/block/by-name/tz${CUR}")"
  echo "源槽 tz${CUR} 状态: $tz_cur_tag"
  case "$tz_cur_tag" in
    *1.180303.3*) ;;
    *)
      echo "[警告] 当前活跃槽 tz${CUR} 不是 .301 (1.180303.3)！"
      printf "仍要强制备份当前槽吗？输入 YES 继续，其他取消: "
      read -r ans
      [ "$ans" = "YES" ] || { echo "已取消备份。"; return 1; }
      ;;
  esac

  mkdir -p "$BP_DIR" "$EXTRA_DIR" || { echo "[错误] 无法创建目录: $BACKUP_DIR"; return 1; }
  check_free_space_mb "$BACKUP_DIR" 1024 || return 1

  # 写入临时清单，全部通过后再替换正式清单
  tmp_bp="$BP_MANIFEST.tmp"
  tmp_ex="$EXTRA_MANIFEST.tmp"
  : > "$tmp_bp"
  : > "$tmp_ex"

  PARTS="$(get_parts)"
  TOTAL="$(get_part_count)"
  IDX=0
  FAIL=0

  echo ""
  echo "--- 开始备份 $TOTAL 个 BP 分区到 $BP_DIR ---"
  for p in $PARTS; do
    IDX=$((IDX + 1))
    src="/dev/block/by-name/${p}${CUR}"
    dst="$BP_DIR/${p}.img"
    if [ ! -b "$src" ]; then
      echo "[FAIL] 缺少分区节点: $src"
      FAIL=$((FAIL + 1))
      break
    fi

    printf "[%02d/%02d] 备份 %-16s ... " "$IDX" "$TOTAL" "$p"
    if ! dd if="$src" of="$dst" bs=4M conv=fsync 2>/dev/null; then
      echo "FAIL (dd 失败)"
      FAIL=$((FAIL + 1))
      break
    fi
    sync

    h_src="$(sha256_of "$src")"
    h_dst="$(sha256_of "$dst")"
    if [ -z "$h_src" ] || [ "$h_src" != "$h_dst" ]; then
      echo "MISMATCH! (源=$h_src 备=$h_dst)"
      FAIL=$((FAIL + 1))
      break
    fi
    printf "OK (%s)\n" "$(echo "$h_dst" | cut -c1-16)"
    echo "$h_dst  ${p}.img" >> "$tmp_bp"
  done

  if [ "$FAIL" != "0" ]; then
    rm -f "$tmp_bp" "$tmp_ex"
    echo "[失败] BP 备份中断，未更新正式校验清单！"
    return 1
  fi

  mv -f "$tmp_bp" "$BP_MANIFEST"
  echo "$MODE" > "$MODE_FILE"

  echo ""
  echo "--- 额外留底备份伪回锁与启动分区到 $EXTRA_DIR（仅供留底，刷入步骤不会动它们）---"
  EX_LIST="uefisecapp${CUR} uefisecapp${TGT} android_esp${CUR} init_boot${CUR} vendor_boot${CUR} qmcs"
  for ep in $EX_LIST; do
    src="/dev/block/by-name/${ep}"
    dst="$EXTRA_DIR/${ep}.img"
    [ -b "$src" ] || continue
    printf "[留底] %-20s ... " "$ep"
    if dd if="$src" of="$dst" bs=4M conv=fsync 2>/dev/null; then
      sync
      hs="$(sha256_of "$src")"
      hd="$(sha256_of "$dst")"
      if [ -n "$hs" ] && [ "$hs" = "$hd" ]; then
        printf "OK (%s)\n" "$(echo "$hd" | cut -c1-16)"
        echo "$hd  ${ep}.img" >> "$tmp_ex"
      else
        echo "MISMATCH"
      fi
    else
      echo "FAIL"
    fi
  done
  mv -f "$tmp_ex" "$EXTRA_MANIFEST"
  sync

  echo ""
  echo "[完成] 全部 $TOTAL 个 BP 分区备份并校验通过！"
  echo "备份路径: $BACKUP_DIR"
  echo "校验清单: $BP_MANIFEST"
}

# ==========================================================
# 功能 2：纯只读验证（A. 验证本地备份完整性 + B. 验证目标槽重启前状态）
# ==========================================================
do_verify() {
  echo ""
  echo "=========================================="
  echo "  [2] 备份完整性校验 & 重启前目标槽 ($TGT) 总检"
  echo "=========================================="

  PARTS="$(get_parts)"
  BACKUP_FAIL=0
  SLOT_FAIL=0

  echo ""
  echo "--- A. 检查本地备份文件 ($BACKUP_DIR) ---"
  if [ ! -f "$BP_MANIFEST" ]; then
    echo "[FAIL] 未找到备份校验清单: $BP_MANIFEST（请先执行 1 进行备份）"
    BACKUP_FAIL=1
  else
    for p in $PARTS; do
      img="$BP_DIR/${p}.img"
      exp="$(manifest_get_hash "$BP_MANIFEST" "${p}.img")"
      if [ -z "$exp" ] || [ ! -f "$img" ]; then
        echo "[FAIL] 缺少备份文件或记录: ${p}.img（当前模式为 $MODE）"
        BACKUP_FAIL=$((BACKUP_FAIL + 1))
        continue
      fi
      got="$(sha256_of "$img")"
      if [ "$got" != "$exp" ]; then
        echo "[FAIL] 备份文件损坏: ${p}.img (期望=$exp 实际=$got)"
        BACKUP_FAIL=$((BACKUP_FAIL + 1))
      fi
    done

    if [ -f "$BP_DIR/tz.img" ]; then
      if bin_has_str "$BP_DIR/tz.img" 'TZ.XF.6.1-00082.1-HAWI-1.180303.3'; then
        echo "[PASS] 备份 tz.img 确认为 .301 漏洞版 (1.180303.3)"
      else
        echo "[FAIL] 备份 tz.img 不是 1.180303.3！"
        BACKUP_FAIL=$((BACKUP_FAIL + 1))
      fi
    fi

    if [ "$BACKUP_FAIL" = "0" ]; then
      echo "[PASS] 本地备份完整无损（$MODE 全部 $(get_part_count) 个 BP 镜像 SHA-256 校验通过）"
    fi
  fi

  echo ""
  echo "--- B. 检查目标槽 ($TGT) 重启前安全状态（只读）---"

  # B0. 确认 .302 OTA 确实已经写入目标槽（通过 vbmeta 前 8192 字节精确哈希判定）
  h_vbm_t="$(sha256_head "/dev/block/by-name/vbmeta${TGT}" 8192)"
  case "$h_vbm_t" in
    d1644d0841cf4440*)
      echo "[PASS] vbmeta${TGT} 确认为 .302 新版（确认 OTA 已写入 ${TGT} 槽）"
      ;;
    *)
      echo "[FAIL] vbmeta${TGT} 不是 .302 版本 (hash=$(echo "$h_vbm_t" | cut -c1-16))，OTA 尚未安装完成！"
      SLOT_FAIL=$((SLOT_FAIL + 1))
      ;;
  esac

  # B1. tz 防熔断检查（先清块缓存，确保读取的是 UFS 真实落盘数据）
  blockdev --flushbufs "/dev/block/by-name/tz${TGT}" 2>/dev/null || true
  h_tz_c="$(sha256_of "/dev/block/by-name/tz${CUR}")"
  h_tz_t="$(sha256_of "/dev/block/by-name/tz${TGT}")"
  if [ "$h_tz_c" = "$h_tz_t" ] && bin_has_str "/dev/block/by-name/tz${TGT}" 'TZ.XF.6.1-00082.1-HAWI-1.180303.3' && ! bin_has_str "/dev/block/by-name/tz${TGT}" 'TZ.XF.6.1-00082.1-HAWI-1.180303.5'; then
    echo "[PASS] tz${TGT} 与 tz${CUR} 一致且为 .301 漏洞版 (不触发 ARB=1 熔断)"
  else
    echo "[FAIL] tz${TGT} 未回退为 .301 漏洞版！当前状态: $(tz_ver_tag "/dev/block/by-name/tz${TGT}")"
    SLOT_FAIL=$((SLOT_FAIL + 1))
  fi

  # B2. 全部目标 BP 分区与活跃槽一致（同时校验块缓存清刷后的真实数据）
  bp_diff=0
  for p in $PARTS; do
    blockdev --flushbufs "/dev/block/by-name/${p}${TGT}" 2>/dev/null || true
    hc="$(sha256_of "/dev/block/by-name/${p}${CUR}")"
    ht="$(sha256_of "/dev/block/by-name/${p}${TGT}")"
    if [ "$hc" != "$ht" ]; then
      echo "[FAIL] BP 分区未同步: $p (${CUR}=$(echo "$hc" | cut -c1-12) vs ${TGT}=$(echo "$ht" | cut -c1-12))"
      bp_diff=$((bp_diff + 1))
    fi
  done
  if [ "$bp_diff" = "0" ]; then
    echo "[PASS] 全部 $(get_part_count) 个 BP 分区 (${MODE}) 在 ${TGT} 槽与 ${CUR} 槽 100% 一致"
  else
    SLOT_FAIL=$((SLOT_FAIL + bp_diff))
  fi

  # B3. uefisecapp 目标槽伪回锁补丁检查
  blockdev --flushbufs "/dev/block/by-name/uefisecapp${TGT}" 2>/dev/null || true
  if bin_has_str "/dev/block/by-name/uefisecapp${TGT}" 'HAWITA02'; then
    echo "[PASS] uefisecapp${TGT} 已包含 HAWITA02 伪回锁补丁"
  else
    echo "[FAIL] uefisecapp${TGT} 未检测到 HAWITA02（需先运行 gbl_root_hawi 目标槽修补）"
    SLOT_FAIL=$((SLOT_FAIL + 1))
  fi

  # B4. qmcs & persist/efisp 启动文件检查
  if [ -s /mnt/vendor/qmcs/EFI/Boot/bds.efi ] && [ -s /mnt/vendor/persist/efisp/boot.efi ]; then
    echo "[PASS] bds.efi 与 persist/efisp/boot.efi 均存在且非空"
  else
    echo "[FAIL] 缺少 /mnt/vendor/qmcs/EFI/Boot/bds.efi 或 /mnt/vendor/persist/efisp/boot.efi"
    SLOT_FAIL=$((SLOT_FAIL + 1))
  fi

  # B5. init_boot 目标槽是否已脱离 .302 原厂哈希（已装 KernelSU）
  h_ib_t="$(sha256_head "/dev/block/by-name/init_boot${TGT}" 8388608)"
  case "$h_ib_t" in
    "")
      echo "[FAIL] 无法读取 init_boot${TGT}"
      SLOT_FAIL=$((SLOT_FAIL + 1))
      ;;
    b5e2f1ad90767505*)
      echo "[FAIL] init_boot${TGT} 仍为 .302 原厂镜像（未安装 KernelSU 到目标槽）"
      SLOT_FAIL=$((SLOT_FAIL + 1))
      ;;
    *)
      echo "[PASS] init_boot${TGT} 已修改（非 .302 原厂哈希: $(echo "$h_ib_t" | cut -c1-16)）"
      ;;
  esac

  # B6. vendor_boot 目标槽是否已脱离 .302 原厂哈希（已屏蔽 oplus_secure_guard_new）
  h_vb_t="$(sha256_head "/dev/block/by-name/vendor_boot${TGT}" 100663296)"
  case "$h_vb_t" in
    "")
      echo "[FAIL] 无法读取 vendor_boot${TGT}"
      SLOT_FAIL=$((SLOT_FAIL + 1))
      ;;
    ab2537cb2f97f2e6*)
      echo "[FAIL] vendor_boot${TGT} 仍为 .302 原厂镜像（未屏蔽 oplus_secure_guard_new）"
      SLOT_FAIL=$((SLOT_FAIL + 1))
      ;;
    *)
      echo "[PASS] vendor_boot${TGT} 已修补（非 .302 原厂哈希: $(echo "$h_vb_t" | cut -c1-16)）"
      ;;
  esac

  # B7. 打印模块日志尾部
  if [ -f /data/adb/modules/gbl_root_hawi/tmp/flash.log ]; then
    echo ""
    echo "--- gbl_root_hawi 最近日志 ---"
    tail -n 10 /data/adb/modules/gbl_root_hawi/tmp/flash.log
  fi

  sync
  echo ""
  echo "=========================================="
  if [ "$SLOT_FAIL" = "0" ]; then
    echo "  最终判定: READY_TO_REBOOT=YES (全部检查通过，可以重启)"
  else
    echo "  最终判定: READY_TO_REBOOT=NO (发现 $SLOT_FAIL 项未通过！绝对不要重启！)"
  fi
  echo "=========================================="
}

# ==========================================================
# 功能 3：把已备份的 BP 分区刷入目标槽 ($TGT) 并逐分区立即清缓存读回验证
# ==========================================================
do_flash_and_verify() {
  echo ""
  echo "=========================================="
  echo "  [3] 把备份刷入目标槽 ($TGT) 并同时校验 [模式: $MODE]"
  echo "=========================================="

  if [ "$MODEL" != "PYB110" ]; then
    echo "[阻止] 机型为 '$MODEL'，不是 PYB110，拒绝写入！"
    return 1
  fi

  if [ ! -f "$BP_MANIFEST" ]; then
    echo "[阻止] 未找到备份清单 $BP_MANIFEST，请先执行 1 备份！"
    return 1
  fi

  PARTS="$(get_parts)"
  TOTAL="$(get_part_count)"

  echo "--- 写前安全预检（校验本地备份镜像完整性、tz 版本与目标分区尺寸）---"
  if [ ! -f "$BP_DIR/tz.img" ] || ! bin_has_str "$BP_DIR/tz.img" 'TZ.XF.6.1-00082.1-HAWI-1.180303.3'; then
    echo "[阻止] 备份中的 tz.img 缺失或不是 .301 (1.180303.3)！拒绝刷入！"
    return 1
  fi

  for p in $PARTS; do
    img="$BP_DIR/${p}.img"
    dst="/dev/block/by-name/${p}${TGT}"
    exp="$(manifest_get_hash "$BP_MANIFEST" "${p}.img")"
    if [ -z "$exp" ] || [ ! -f "$img" ]; then
      echo "[阻止] 缺少备份文件: ${p}.img（请先在 $MODE 模式下执行 1 完整备份）"
      return 1
    fi
    if [ ! -b "$dst" ]; then
      echo "[阻止] 目标块设备不存在: $dst"
      return 1
    fi
    sz_img="$(file_size "$img")"
    sz_dst="$(blockdev --getsize64 "$dst")"
    if [ "$sz_img" != "$sz_dst" ]; then
      echo "[阻止] 尺寸不匹配: $p 镜像=${sz_img}B 分区=${sz_dst}B"
      return 1
    fi
    got_img="$(sha256_of "$img")"
    if [ "$got_img" != "$exp" ]; then
      echo "[阻止] 本地备份文件校验失败（已损坏）: ${p}.img"
      return 1
    fi
  done
  echo "[OK] 全部 $TOTAL 个备份镜像完整无损且尺寸与目标槽 $TGT 100% 匹配"

  h_vbm_t="$(sha256_head "/dev/block/by-name/vbmeta${TGT}" 8192)"
  tz_tgt_tag="$(tz_ver_tag "/dev/block/by-name/tz${TGT}")"
  echo "目标槽 tz${TGT} 当前状态   : $tz_tgt_tag"
  case "$h_vbm_t" in
    d1644d0841cf4440*)
      echo "[OK] 检测到目标槽 vbmeta${TGT} 为 .302 新版，确认 OTA 已写入目标槽。"
      ;;
    *)
      echo "[警告] 目标槽 vbmeta${TGT} 不是 .302 新版！请确认 OTA 已安装到 100% 且未重启！"
      ;;
  esac

  echo ""
  echo "即将把 $BACKUP_DIR/bp 中的 $TOTAL 个 .301 BP 分区写入目标槽 ($TGT)。"
  echo "（本操作绝不会改动 super / vbmeta* / init_boot / vendor_boot / uefisecapp / boot / android_esp）"
  printf "确认继续刷入请输入大写 YES，其他任意键取消: "
  read -r confirm
  if [ "$confirm" != "YES" ]; then
    echo "已取消刷入，未写入任何数据。"
    return 0
  fi

  echo ""
  echo "--- 开始刷入目标槽 ($TGT) 并逐分区清缓存读回校验 ---"
  IDX=0
  FAILED=0
  for p in $PARTS; do
    IDX=$((IDX + 1))
    img="$BP_DIR/${p}.img"
    dst="/dev/block/by-name/${p}${TGT}"
    exp="$(manifest_get_hash "$BP_MANIFEST" "${p}.img")"

    printf "[%02d/%02d] 刷入 %-16s ... " "$IDX" "$TOTAL" "${p}${TGT}"
    if ! blockdev --setrw "$dst" 2>/dev/null; then
      echo "FAIL (setrw 失败)"
      FAILED=1
      break
    fi
    if ! dd if="$img" of="$dst" bs=4M conv=fsync 2>/dev/null; then
      echo "FAIL (dd 写入失败)"
      FAILED=1
      break
    fi
    sync
    blockdev --flushbufs "$dst" 2>/dev/null || true

    got_dst="$(sha256_of "$dst")"
    if [ -z "$got_dst" ] || [ "$got_dst" != "$exp" ]; then
      echo "MISMATCH! (期望=$exp 读回=$got_dst)"
      FAILED=1
      break
    fi
    printf "OK & VERIFIED (%s)\n" "$(echo "$got_dst" | cut -c1-16)"
  done

  sync
  echo ""
  if [ "$FAILED" = "0" ]; then
    echo "=========================================="
    echo "  [全部成功] $TOTAL 个 BP 分区已刷入 ${TGT} 槽且真实落盘读回校验 100% 一致！"
    echo "=========================================="
    echo "接下来仍【不要重启】，按顺序完成最后 3 步："
    echo "  1. 打开 KernelSU 管理器 -> 安装 -> 安装到未使用的槽位 (OTA 后)"
    echo "  2. 打开 gbl_root_hawi (v1.1.28) -> OTA 目标槽位修补（开启更新 qmcs + 勾选 vendor_boot，按需勾选 first_stage）"
    echo "  3. 回到本脚本输入 2 执行重启前总检，确认 READY_TO_REBOOT=YES 后再重启！"
  else
    echo "=========================================="
    echo "  [危险] 刷入或读回校验失败！绝对不要重启手机！"
    echo "  请排查存储/权限问题后重新执行 3 直到全部 OK！"
    echo "=========================================="
    return 1
  fi
}

toggle_mode() {
  if [ "$MODE" = "min8" ]; then
    MODE="full"
    echo "已切换为: full 模式（全部 41 个 BP 分区，约 545 MiB）"
  else
    MODE="min8"
    echo "已切换为: min8 模式（仅 8 个核心耦合分区，约 468 MiB）"
  fi
}

# ==========================================================
# 主循环
# ==========================================================
require_root
detect_env

while true; do
  echo ""
  echo "=========================================="
  echo "  一加16 (PYB110) 保TZ漏洞升302 工具箱"
  echo "=========================================="
  echo "  机型 / 系统 : $MODEL / $BUILD"
  echo "  活跃槽位    : $CUR   [tz: $(tz_ver_tag "/dev/block/by-name/tz${CUR}")]"
  echo "  目标槽位    : $TGT   [tz: $(tz_ver_tag "/dev/block/by-name/tz${TGT}")]"
  echo "  当前范围    : $MODE ($(get_part_count) 个 BP 分区)"
  echo "  备份目录    : $BACKUP_DIR"
  echo "------------------------------------------"
  echo "  1. 备份当前活跃槽 ($CUR) BP 分区并生成校验清单"
  echo "  2. 验证本地备份完整性 + 重启前目标槽 ($TGT) 总检 (只读)"
  echo "  3. 把备份刷入目标槽 ($TGT) 并逐分区立即读回验证"
  if [ "$MODE" = "min8" ]; then NEXT_MODE="full"; else NEXT_MODE="min8"; fi
  echo "  4. 切换范围模式 (当前: $MODE <-> $NEXT_MODE)"
  echo "  0. 退出"
  echo "=========================================="
  printf "请输入数字 [0-4]: "
  read -r choice
  case "$choice" in
    1) do_backup; pause_enter ;;
    2) do_verify; pause_enter ;;
    3) do_flash_and_verify; pause_enter ;;
    4) toggle_mode ;;
    0) echo "已退出。"; exit 0 ;;
    *) echo "无效输入，请输入 0 到 4。" ;;
  esac
done
