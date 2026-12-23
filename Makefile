# Air Strike 3D — Theos 32-bit iOS 6 Makefile
# Internal software framebuffer: 568x320 RGB565 (1024x512 GL texture)
# Build .app: make
# Build .deb: make package FINALPACKAGE=1
# Stage .ipa: ./scripts/build_ipa.sh

TARGET := iphone:clang:6.1:6.0
ARCHS := armv7 armv7s
THEOS_PACKAGE_DIR_NAME := packages

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME := AirStrike3D

AirStrike3D_FILES := \
	ios/main.m \
	ios/AppDelegate.m \
	ios/AirStrikeView.m \
	ios/as_ios_bridge.c \
	ios/as_ios_audio.c \
	engine/raster.c \
	engine/world.c \
	engine/game.c \
	engine/font.c \
	engine/vm.c \
	engine/ents.c \
	engine/ui.c \
	engine/snd.c

AirStrike3D_FRAMEWORKS := UIKit Foundation CoreGraphics QuartzCore OpenGLES AudioToolbox AVFoundation
AirStrike3D_CFLAGS := -O2 -fno-strict-aliasing -std=gnu99 -Iengine -Iios -DIOS_PORT=1 -DAS_SCR_W=568 -DAS_SCR_H=320 -DAS_MAX_PART=900 -DAS_PS_DENSITY=1.0f
AirStrike3D_OBJCFLAGS := -O2 -fno-strict-aliasing -fno-objc-arc -Iengine -Iios -DIOS_PORT=1 -DAS_SCR_W=568 -DAS_SCR_H=320
AirStrike3D_CODESIGN_FLAGS := -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk

# Copyrighted game assets are left out unless ALLOW_DATA=1.
ALLOW_DATA ?= 0
REQUIRED_DATA := data/ui.dat data/missions.txt data/mission1.awl

before-all::
ifeq ($(ALLOW_DATA),1)
	@for f in $(REQUIRED_DATA); do \
		if [ ! -s "$$f" ]; then \
			echo "Error: $$f is missing or empty. Run: ./scripts/build_ios6_deb.sh /path/to/AirStrike3D" >&2; \
			exit 1; \
		fi; \
	done
endif

after-stage::
	@cp ios/Info.plist $(THEOS_STAGING_DIR)/Applications/AirStrike3D.app/Info.plist
	@if [ -d ios/icons ]; then \
		for f in Icon.png Icon@2x.png Icon-72.png Icon-72@2x.png Icon-Small.png Icon-Small@2x.png Icon-Small-50.png Icon-Small-50@2x.png; do \
			if [ -f "ios/icons/$$f" ]; then cp "ios/icons/$$f" "$(THEOS_STAGING_DIR)/Applications/AirStrike3D.app/$$f"; fi; \
		done; \
	fi
	@if [ -f ios/Default-568h@2x.png ]; then \
		cp ios/Default-568h@2x.png $(THEOS_STAGING_DIR)/Applications/AirStrike3D.app/Default-568h@2x.png; \
	elif [ -f Default-568h@2x.png ]; then \
		cp Default-568h@2x.png $(THEOS_STAGING_DIR)/Applications/AirStrike3D.app/Default-568h@2x.png; \
	fi
	@if [ "$(ALLOW_DATA)" = "1" ]; then \
		mkdir -p $(THEOS_STAGING_DIR)/Applications/AirStrike3D.app/data; \
		cp -R data/. $(THEOS_STAGING_DIR)/Applications/AirStrike3D.app/data/; \
	fi
