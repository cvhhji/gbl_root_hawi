#!/system/bin/sh
set -eu
cd "$(dirname "$0")"
ta=${1:-images/uefisecapp.img}
loader=${2:-images/android_esp.img}
qmcs=${3:--}
out=${4:-output}
if [ ! -f "$ta" ] || [ ! -f "$loader" ]; then
  echo "Usage: sh build.sh <uefisecapp.img> <loader.efi|android_esp.img> [qmcs.img|-] [new-output-dir]"
  exit 1
fi
mkdir "$out" || {
  echo 'Output directory must be new'
  exit 1
}
mkdir -p "$out/efisp/tools" "$out/qmcs/EFI/Boot"
cp -r efisp/. "$out/efisp/"
cp bds.efi "$out/qmcs/EFI/Boot/bds.efi"
chmod 0700 bin/*
./bin/hawi_ta "$ta" "$out/uefisecapp.img"
if [ "$(dd if="$loader" bs=2 count=1 2>/dev/null)" = MZ ]; then
  ./bin/patch_abl "$loader" "$out/efisp/boot.efi"
else
  mkdir "$out/extracted"
  ./bin/extractfv -o "$out/extracted" "$loader"
  ./bin/patch_abl "$out/extracted/LinuxLoader.efi" "$out/efisp/boot.efi"
  rm -rf "$out/extracted"
fi
./bin/hawi_image settings "$out/efisp/settings.fat"
if [ "$qmcs" != - ]; then
  [ -f "$qmcs" ] || {
    echo 'qmcs input not found'
    exit 1
  }
  geometry=$(./bin/hawi_image geometry "$qmcs")
  set -- $geometry
  ./bin/hawi_image qmcs "$qmcs" bds.efi "$1" "$out/qmcs.img"
fi
echo "Completed: $out/uefisecapp.img, $out/efisp/, $out/qmcs/"
