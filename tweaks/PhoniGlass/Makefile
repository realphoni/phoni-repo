ARCHS = arm64
TARGET = iphone:clang:12.4:12.0
INSTALL_TARGET_PROCESSES = SpringBoard
THEOS_PLATFORM_DEB_COMPRESSION_TYPE = gzip

include $(THEOS)/makefiles/common.mk
TWEAK_NAME = PhoniGlass
PhoniGlass_FILES = Tweak.xm PGGlass.m PGRefraction.m PGOptics.c PGSceneCapture.m PGLiveRefraction.m
PhoniGlass_CFLAGS = -fobjc-arc -Wall -Wextra
PhoniGlass_FRAMEWORKS = UIKit Foundation CoreFoundation QuartzCore
include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
