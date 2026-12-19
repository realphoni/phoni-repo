ARCHS = arm64
TARGET = iphone:clang:12.4:12.0
include $(THEOS)/makefiles/common.mk
BUNDLE_NAME = PhoniGlassPrefs
PhoniGlassPrefs_FILES = PGRootListController.m ../PGGlass.m ../PGRefraction.m ../PGOptics.c ../PGLiveRefraction.m
PhoniGlassPrefs_CFLAGS = -fobjc-arc -Wall -Wextra
PhoniGlassPrefs_FRAMEWORKS = UIKit Foundation CoreFoundation QuartzCore
PhoniGlassPrefs_PRIVATE_FRAMEWORKS = Preferences
PhoniGlassPrefs_INSTALL_PATH = /Library/PreferenceBundles
PhoniGlassPrefs_RESOURCE_DIRS = Resources
include $(THEOS_MAKE_PATH)/bundle.mk
