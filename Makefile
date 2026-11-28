APP_NAME := JaySplash
SDK      := $(shell xcrun --sdk iphoneos --show-sdk-path)
MIN_IOS  := 12.0

all: build/$(APP_NAME).dylib

build/$(APP_NAME).dylib: src/Splash.m
	@mkdir -p build
	xcrun --sdk iphoneos clang \
		-arch arm64 \
		-miphoneos-version-min=$(MIN_IOS) \
		-isysroot "$(SDK)" \
		-fobjc-arc -fblocks \
		-O2 -Wall \
		-dynamiclib \
		-framework UIKit -framework Foundation -framework AVFoundation \
		-Wl,-install_name,@executable_path/$(APP_NAME).dylib \
		-o $@ $<
	codesign --force --sign - $@
	@echo "built: $@"

clean:
	rm -rf build

.PHONY: all clean
