#!/system/bin/sh
set -eu
cd "$(dirname "$0")" || exit 1

automatic=0
if [ "$#" = 0 ]; then
  automatic=1
  finish() {
    result=$?
    trap - EXIT
    if [ "$result" != 0 ]; then
      printf '\nPatch failed (%s).\n' "$result"
      [ -z "${out:-}" ] || printf 'Details: %s\n' "$out"
    fi
    if [ -t 0 ]; then printf '\nPress Enter to close...'; read -r reply || true; fi
    exit "$result"
  }
  trap finish EXIT
fi
[ "$#" -le 4 ] || { echo 'Too many arguments'; exit 1; }
ta=${1:-images/uefisecapp.img}
loader=${2:-images/android_esp.img}
qmcs=${3:--}
out=${4:-output}
if [ "$automatic" = 1 ]; then
  [ -f "$ta" ] || ta=-
  if [ ! -f "$loader" ] && [ -f images/abl.img ]; then loader=images/abl.img; fi
  if [ ! -f "$loader" ] && [ -f images/LinuxLoader.efi ]; then loader=images/LinuxLoader.efi; fi
  [ -f "$loader" ] || loader=-
  [ ! -f images/qmcs.img ] || qmcs=images/qmcs.img
  out=.hawi-work-1
  number=1
  while [ -e "$out" ] || [ -L "$out" ]; do number=$((number + 1)); out=".hawi-work-$number"; done
fi
for input in "$ta" "$loader" "$qmcs"; do
  [ "$input" = - ] || [ -f "$input" ] || { echo "Input not found: $input"; exit 1; }
done
if [ "$ta" = - ] && [ "$loader" = - ] && [ "$qmcs" = - ]; then
  echo 'No supported images found. Put uefisecapp.img, android_esp.img (or abl.img / LinuxLoader.efi), or qmcs.img in images, then run build.sh.'
  exit 1
fi
mkdir "$out" || { echo 'Output directory must be new'; exit 1; }
if [ "$automatic" = 0 ]; then
  mkdir -p "$out/efisp/tools" "$out/qmcs/EFI/Boot"
  cp efisp/BOOTENTRIES "$out/efisp/"
  cp -r efisp/tools/. "$out/efisp/tools/"
  cp bds.efi "$out/qmcs/EFI/Boot/bds.efi"
fi
chmod 0700 bin/*
if [ "$ta" != - ]; then
  ./bin/hawi_ta "$ta" "$out/uefisecapp.img"
else
  echo 'Skipped: uefisecapp.img'
fi
if [ "$loader" != - ]; then
  mkdir -p "$out/efisp"
  if [ "$(dd if="$loader" bs=2 count=1 2>/dev/null)" = MZ ]; then
    cp "$loader" "$out/ABL_original.efi"
  else
    mkdir "$out/extracted"
    ./bin/extractfv -o "$out/extracted" "$loader"
    mv "$out/extracted/LinuxLoader.efi" "$out/ABL_original.efi"
    rmdir "$out/extracted" 2>/dev/null || true
  fi
  if ! ./bin/patch_abl "$out/ABL_original.efi" "$out/efisp/boot.efi" >"$out/patch_log.txt" 2>&1; then
    cat "$out/patch_log.txt"
    exit 1
  fi
  cat "$out/patch_log.txt"
  ./bin/hawi_image settings "$out/efisp/settings.fat"
else
  echo 'Skipped: android_esp.img / abl.img / LinuxLoader.efi'
fi
if [ "$qmcs" != - ]; then
  geometry=$(./bin/hawi_image geometry "$qmcs")
  set -- $geometry
  ./bin/hawi_image qmcs "$qmcs" bds.efi "$1" "$out/qmcs.img"
  mkdir -p "$out/qmcs/EFI/Boot"
  cp bds.efi "$out/qmcs/EFI/Boot/bds.efi"
else
  echo 'Skipped: qmcs.img'
fi
if [ "$automatic" = 1 ]; then
  [ ! -f "$out/uefisecapp.img" ] || mv -f "$out/uefisecapp.img" uefisecapp.img
  if [ -f "$out/efisp/boot.efi" ]; then
    mkdir -p efisp
    mv -f "$out/efisp/boot.efi" efisp/boot.efi
    if [ ! -e efisp/settings.fat ]; then mv "$out/efisp/settings.fat" efisp/settings.fat; else rm "$out/efisp/settings.fat"; fi
    mv -f "$out/ABL_original.efi" ABL_original.efi
    mv -f "$out/patch_log.txt" patch_log.txt
  fi
  if [ -f "$out/qmcs.img" ]; then
    mkdir -p qmcs/EFI/Boot
    mv -f "$out/qmcs.img" qmcs.img
    mv -f "$out/qmcs/EFI/Boot/bds.efi" qmcs/EFI/Boot/bds.efi
  fi
  rmdir "$out/efisp" "$out/qmcs/EFI/Boot" "$out/qmcs/EFI" "$out/qmcs" "$out" 2>/dev/null || true
  out=.
fi
[ "$ta" = - ] || echo "Completed: $out/uefisecapp.img"
[ "$loader" = - ] || echo "Completed: $out/efisp/boot.efi"
[ "$qmcs" = - ] || echo "Completed: $out/qmcs.img"
