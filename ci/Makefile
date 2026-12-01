# Tweak dylib only, built on macOS by ci/build.yml.
# Xcode's linker is needed for the arm64e slice ; the Linux toolchain cannot make it.
TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WatchPair11
WatchPair11_FILES = Tweak.xm
WatchPair11_CFLAGS = -fobjc-arc -Wno-error=unused-function
WatchPair11_FRAMEWORKS = Foundation CoreFoundation
WatchPair11_LIBRARIES = substrate
WatchPair11_LDFLAGS = -ldl

include $(THEOS_MAKE_PATH)/tweak.mk
