#!/system/bin/sh
MODDIR=${0%/*}
export MODDIR
if [ -f /data/adb/gbl-root-hawi/ready ] || [ -f /data/adb/gbl-root-hawi/pending ]; then
  sh "$MODDIR/bin/bl_flasher.sh" restore || exit 1
fi
