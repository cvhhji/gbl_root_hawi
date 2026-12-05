PYTHON ?= python3
CLANG ?= clang
ELF_LD ?= ld.lld
CC ?= gcc
WINDOWS_CC ?= x86_64-w64-mingw32-gcc
ANDROID_CC ?= $(NDK_PATH)/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android31-clang
CFLAGS := -O2 -Wall -Wextra -Werror -Ibuild

build/payload.h: payload.c entry.S payload.ld build_payload.py
	$(PYTHON) build_payload.py --clang "$(CLANG)" --linker "$(ELF_LD)" --output build

build/hawi_ta: main.c sha384.c sha384.h build/payload.h
	$(CC) $(CFLAGS) main.c sha384.c -o $@

build/hawi_ta.exe: main.c sha384.c sha384.h build/payload.h
	$(WINDOWS_CC) $(CFLAGS) main.c sha384.c -o $@

build/hawi_ta_android: main.c sha384.c sha384.h build/payload.h
	$(ANDROID_CC) $(CFLAGS) main.c sha384.c -o $@

build: build/hawi_ta
build_windows: build/hawi_ta.exe
build_android: build/hawi_ta_android

.PHONY: build build_windows build_android
