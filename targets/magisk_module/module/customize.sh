#!/system/bin/sh
SKIPMOUNT=false
case "$ARCH" in arm64) ;; *) abort "Unsupported architecture" ;; esac
MODDIR=$MODPATH
export MODDIR
export KSU_MODULE=gbl_root_hawi
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm_recursive "$MODPATH/bin" 0 0 0700 0700
cd "$MODPATH" || abort "Cannot open module directory"
sha256sum -c SHA256SUMS >/dev/null 2>&1 || abort "Module integrity check failed"
read_key_once() {
  timeout 0.5 getevent -l 2>/dev/null | sed -n '/KEY_VOLUMEUP.*DOWN/{s/.*/up/p;q;}; /KEY_VOLUMEDOWN.*DOWN/{s/.*/down/p;q;}'
}
install_lang=$(ksud module config get user_lang 2>/dev/null)
case "$install_lang" in zh | en) ;; *) install_lang=$(cat /data/adb/modules/gbl_root_hawi/tmp/language 2>/dev/null) ;; esac
case "$install_lang" in zh | en) ;;
*) case "$(getprop persist.sys.locale)" in zh*) install_lang=zh ;; *) install_lang=en ;; esac ;;
esac
ui_print "请选择语言 / Select language"
ui_print "Vol+ 中文 | Vol- English | 10s: $install_lang"
language_start=$(date +%s)
while [ "$(($(date +%s) - language_start))" -lt 10 ]; do
  keyevent=$(read_key_once)
  case "$keyevent" in
  up)
    install_lang=zh
    break
    ;;
  down)
    install_lang=en
    break
    ;;
  esac
done
sh "$MODPATH/bin/bl_flasher.sh" set-language "$install_lang" >/dev/null || abort "Cannot save language"
read_volume_key() {
  while true; do
    event=$(read_key_once)
    [ -z "$event" ] || {
      printf '%s\n' "$event"
      return
    }
  done
}
say() { if [ "$install_lang" = zh ]; then ui_print "$1"; else ui_print "$2"; fi; }
say "正在验证设备型号" "Verifying device model"
[ "$(getprop ro.product.model)" = PYB110 ] || abort "Unsupported device"
say "设备验证完成：$(getprop ro.product.model)" "Device verified: $(getprop ro.product.model)"
say "是否修补额外分区？音量+ 选择，音量- 跳过" "Extra partition patch? Vol+ select, Vol- skip"
extra_args=""
if [ "$(read_volume_key)" = up ]; then
  say "音量+ vendor_boot，音量- super" "Vol+ vendor_boot, Vol- super"
  if [ "$(read_volume_key)" = up ]; then extra_args=vendor_boot=1; else extra_args=super=1; fi
fi
if [ -n "$extra_args" ]; then
  say "正在修补当前槽位分区" "Patching current slot"
  sh "$MODPATH/bin/bl_flasher.sh" patch "$extra_args" || abort "Partition patch failed"
fi
say "请选择是否第一次安装" "Is this your first installation?"
say "音量上：是，安装启动文件" "Vol+ YES: install boot files"
say "音量下：否，只安装 OTA 更新模块" "Vol- NO: install OTA update module only"
install_mode=skip-qmcs
if [ "$(read_volume_key)" = up ]; then install_mode=install; fi
say "正在检查并安装" "Checking and installing"
if [ "$install_mode" = install ]; then
  install_command=install
  install_action=flash
else
  install_command=""
fi
if [ -n "$install_command" ] && ! sh "$MODPATH/bin/bl_flasher.sh" "$install_action" "$install_command"; then
  install_error=$(tail -n 1 "$MODPATH/tmp/flash.log" 2>/dev/null)
  [ -z "$install_error" ] || ui_print "! $install_error"
  abort "安装失败 / Installation failed"
fi
if [ -d /data/adb/gbl-root-hawi ] && [ ! -L /data/adb/gbl-root-hawi ]; then
  rm -rf /data/adb/gbl-root-hawi || abort "Cannot remove old runtime directory"
fi
rm -f "$MODPATH/SHA256SUMS" "$MODPATH/skip_mount" || abort "Cannot finish installation"
rm -rf "$MODPATH/META-INF" || abort "Cannot finish installation"
say "安装完成" "Installation completed"
