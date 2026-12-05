BOOTMENU_DIR ?= ../../submodules/uefi/build

build:
	rm -rf build/module build/module_android.zip
	mkdir -p build/module
	cp -r module/. build/module/
	set -a; . ../../VERSION; set +a; \
	  sed -e "s/@VERSION@/$$VERSION/" -e "s/@VERSION_CODE@/$$VERSION_CODE/" \
	  module/module.prop.in > build/module/module.prop
	rm build/module/module.prop.in
	$(MAKE) -C ../../submodules/hawi_ta build_android
	$(MAKE) -C ../../submodules/hawi_image build_android
	$(MAKE) -C ../../submodules/patcher build_android
	$(MAKE) -C ../../submodules/ablfvextractor build_android
	$(MAKE) -C ../../submodules/magisk_tools build_android
	cp $(BOOTMENU_DIR)/BDS.efi build/module/BootMenu.efi
	cp $(BOOTMENU_DIR)/ArbTools.efi $(BOOTMENU_DIR)/BLTools.efi $(BOOTMENU_DIR)/RebootTools.efi build/module/efisp/tools/
	cp ../../submodules/hawi_ta/build/hawi_ta_android build/module/bin/hawi_ta
	cp ../../submodules/hawi_image/build/hawi_image_android build/module/bin/hawi_image
	cp ../../submodules/patcher/build/patch_abl_android build/module/bin/patch_abl
	cp ../../submodules/ablfvextractor/build/extractfv_android build/module/bin/extractfv
	cp ../../submodules/magisk_tools/build/patch_tools build/module/bin/patch_tools
	mkdir -p build/module/META-INF/com/google/android
	cp ../../submodules/magisk_tools/build/magisk-src/scripts/module_installer.sh build/module/META-INF/com/google/android/update-binary
	printf '#MAGISK\n' > build/module/META-INF/com/google/android/updater-script
	cp ../../LICENSE ../../NOTICE.md build/module/
	mkdir -p build/module/LICENSES
	cp ../../submodules/magisk_tools/build/magisk-src/LICENSE build/module/LICENSES/Magisk.txt
	cp ../../submodules/uefi/edk2/License.txt build/module/LICENSES/EDK2.txt
	python3 -c 'from pathlib import Path; s=Path("../../submodules/uefi/edk2/QcomModulePkg/Application/LinuxLoader/LinuxLoader.c").read_text(); Path("build/module/LICENSES/Qualcomm.txt").write_text(s.split("#include",1)[0])'
	python3 ../../tools/strip_comments.py build/module
	git -C ../.. rev-parse HEAD > build/module/SOURCE_REVISION
	cd build/module && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
	cd build/module && zip -r ../module_android.zip .

clean:
	rm -rf build

.PHONY: build clean
