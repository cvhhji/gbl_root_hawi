BOOTMENU_DIR ?= ../../submodules/uefi/build

build:
	rm -rf build/toolkit build/toolkit_windows.zip
	mkdir -p build/toolkit/bin build/toolkit/images
	cp -r resources/. build/toolkit/
	$(MAKE) -C ../../submodules/hawi_ta build_windows
	$(MAKE) -C ../../submodules/hawi_image build_windows
	$(MAKE) -C ../../submodules/patcher build_windows
	$(MAKE) -C ../../submodules/ablfvextractor build_windows
	cp $(BOOTMENU_DIR)/BDS.efi build/toolkit/bds.efi
	cp $(BOOTMENU_DIR)/ArbTools.efi $(BOOTMENU_DIR)/BLTools.efi $(BOOTMENU_DIR)/RebootTools.efi build/toolkit/efisp/tools/
	cp ../../submodules/hawi_ta/build/hawi_ta.exe build/toolkit/bin/hawi_ta.exe
	cp ../../submodules/hawi_image/build/hawi_image.exe build/toolkit/bin/hawi_image.exe
	cp ../../submodules/patcher/build/patch_abl.exe build/toolkit/bin/patch_abl.exe
	cp ../../submodules/ablfvextractor/build/extractfv.exe build/toolkit/bin/extractfv.exe
	printf '%s\n' hawi-menu-v1 > build/toolkit/efisp/MENU.ID
	python3 ../../tools/strip_comments.py build/toolkit
	cd build/toolkit && zip -r ../toolkit_windows.zip .

clean:
	rm -rf build

.PHONY: build clean
