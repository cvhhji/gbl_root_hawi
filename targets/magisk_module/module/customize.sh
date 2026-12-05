#!/system/bin/sh
SKIPMOUNT=true
case "$ARCH" in arm64) ;; *) abort "Unsupported architecture" ;; esac
MODDIR=$MODPATH
export MODDIR
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm_recursive "$MODPATH/bin" 0 0 0700 0700
install_lang=$(cat /data/adb/gbl-root-hawi/language 2>/dev/null)
case "$install_lang" in zh | en) ;;
*) case "$(getprop persist.sys.locale)" in zh*) install_lang=zh ;; *) install_lang=en ;; esac ;;
esac
ui_print "请选择语言 / Select language"
ui_print "Vol+ 中文 | Vol- English | 10s: $install_lang"
language_start=$(date +%s)
while [ "$(($(date +%s) - language_start))" -lt 10 ]; do
  keyevent=$(timeout 0.5 getevent -l 2>/dev/null)
  case "$keyevent" in
  *KEY_VOLUMEUP*)
    install_lang=zh
    break
    ;;
  *KEY_VOLUMEDOWN*)
    install_lang=en
    break
    ;;
  esac
done
sh "$MODPATH/bin/bl_flasher.sh" set-language "$install_lang" >/dev/null || abort "Cannot save language"
ui_print "- 正在检查并安装 / Checking and installing"
if ! sh "$MODPATH/bin/bl_flasher.sh" install; then
  install_error=$(tail -n 1 /data/adb/gbl-root-hawi/operation.log 2>/dev/null)
  [ -z "$install_error" ] || ui_print "! $install_error"
  abort "安装失败，备份与日志已保留 / Installation failed; backups and logs retained"
fi
touch "$MODPATH/skip_mount" || abort "Cannot save module state"
ui_print "- 安装完成 / Installation completed"
