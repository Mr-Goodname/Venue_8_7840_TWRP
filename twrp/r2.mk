# Incremental x86 build for the r2 release. Run via build-r2.py.
B := $(CURDIR)
A := $(B)/android
R := $(B)/source/bootable/recovery
C := $(A)/system/core
D := $(A)/bionic
T := $(A)/prebuilts/clang/host/linux-x86/clang-r353983d
CRT := $(A)/prebuilts/ndk/r18/platforms/android-28/arch-x86/usr/lib
CXX := $(T)/bin/clang++.real
CC := $(T)/bin/clang.real
CFLAGS := --target=i686-linux-android28 -march=silvermont -mstackrealign -mssse3 -mfpmath=sse \
    -fno-strict-aliasing -fstack-protector-strong -fno-short-enums -fPIC -ffunction-sections \
    -fdata-sections -Os -DNDEBUG -DANDROID -D__ANDROID_API__=28 -D_FORTIFY_SOURCE=2 -nostdlibinc \
    -isystem $(D)/libc/include -isystem $(D)/libc/kernel/uapi -isystem \
    $(D)/libc/kernel/uapi/asm-x86 -isystem $(D)/libc/kernel/android/uapi -isystem \
    $(D)/libc/kernel/android/scsi -isystem $(D)/libc/kernel/android/asm-x86 -I$(D) -I$(R) \
    -I$(C)/include -I$(C)/base/include -I$(C)/libcutils/include -I$(C)/liblog/include \
    -I$(C)/libsystem/include -I$(C)/libutils/include -I$(C)/libziparchive/include \
    -I$(C)/libpixelflinger/include -I$(C)/libusbhost/include -I$(C)/libsparse/include \
    -I$(C)/libsparse -I$(C)/adb -I$(R)/bootloader_message_twrp/include -I$(R)/otautil/include \
    -I$(A)/external/selinux/libselinux/include -I$(A)/external/zlib \
    -I$(A)/external/boringssl/src/include -I$(A)/system/extras \
    -I$(A)/system/extras/ext4_utils/include -I$(A)/hardware/libhardware/include \
    -I$(A)/external/e2fsprogs/lib -I$(R)/crypto/ext4crypt -I$(R)/libtar -Wno-unused-value \
    -Wno-format -Wno-deprecated-declarations -Wno-macro-redefined
CXXFLAGS := -std=gnu++17 -fno-exceptions -fno-rtti -nostdinc++ -I$(A)/external/libcxx/include \
    -I$(A)/external/libcxxabi/include -D_LIBCPP_ENABLE_CXX17_REMOVED_AUTO_PTR
DEFS := -DTW_DEVICE_VERSION='"-Venue7840-r2"' -DTW_GIT_REVISION='"a1e8a0f2-local"' \
    -DPLATFORM_SDK_VERSION=28 -DSDK_VERSION=28 -DRECOVERY_API_VERSION=3 -DTW_HAS_LEGACY_MTP \
    -DTW_HAS_MTP -DTW_NO_USB_STORAGE -DTW_NO_SCREEN_BLANK -DTW_INCLUDE_CRYPTO \
    -DTW_BRIGHTNESS_PATH=/sys/class/backlight/psb-bl/brightness \
    -DTW_CUSTOM_BATTERY_PATH=/sys/class/power_supply/max17047_battery -DTW_MAX_BRIGHTNESS=100 \
    -DTW_DEFAULT_BRIGHTNESS=65 -DHAVE_CAPABILITIES -DTW_USE_NEW_MINADBD -DTW_DEFAULT_LANGUAGE=en \
    -DTW_EXCLUDE_NANO -DTWRES='"/twres/"' -DTWHTCD_PATH='"/twres/htcd/"'
GUIFLAGS := -DTW_OZIP_DECRYPT_KEY=0 -DTW_NO_SCREEN_BLANK -DTW_EXCLUDE_NANO -DTWRES='"/twres/"'
MTPFLAGS := -D_FILE_OFFSET_BITS=64 -DMTP_DEVICE -DMTP_HOST -DHAS_USBHOST_TIMEOUT -I$(R)/mtp/legacy \
    -I$(D)/libc/private
MAIN := twrp fixContexts twrpTar exclude find_file infomanager data partition partitionmanager \
    progresstracking twinstall twrp-functions twrpDigestDriver openrecoveryscript tarWrite \
    twrpAdbBuFifo twrpRepacker BasePartition
GUI := $(patsubst $(R)/%.cpp,%,$(wildcard $(R)/gui/*.cpp))
MTP := $(patsubst $(R)/%.cpp,%,$(wildcard $(R)/mtp/legacy/*.cpp))
MAIN_O := $(addprefix obj/,$(addsuffix .o,$(MAIN)))
GUI_O := $(addprefix obj/,$(addsuffix .o,$(GUI)))
MTP_O := $(addprefix obj/,$(addsuffix .o,$(MTP)))
LDFLAGS := --target=i686-linux-android28 -fuse-ld=lld -nostdlib \
    -Wl,--gc-sections,--hash-style=both,-z,relro,-z,now,--build-id=md5,--no-undefined,-s \
    -L$(B)/base/sbin -L$(B)/bin
BUILTINS := $(T)/runtimes_ndk_cxx/libclang_rt.builtins-i686-android.a
LIBS := -lc++ -lcutils -lstdc++ -lc -lm -ldl -llog -lbase -lselinux -lz $(BUILTINS)

.PHONY: all
all: bin/recovery bin/twrp
obj/orscmd.o: $(R)/orscmd/orscmd.cpp
	$(CXX) $(CXXFLAGS) $(CFLAGS) $(DEFS) -c $< -o $@
bin/twrp: obj/orscmd.o
	$(CC) $(LDFLAGS) -pie -Wl,--dynamic-linker,/sbin/linker $(CRT)/crtbegin_dynamic.o $^ -lc -lm -ldl \
	    $(BUILTINS) $(CRT)/crtend_android.o -o $@
$(MAIN_O): EXTRA := $(DEFS)
$(GUI_O): EXTRA := $(GUIFLAGS)
$(MTP_O): EXTRA := $(MTPFLAGS)
obj/%.o: $(R)/%.cpp
	$(CXX) $(CXXFLAGS) $(CFLAGS) $(EXTRA) -c $< -o $@
obj/%.o: $(R)/%.c
	$(CC) -std=gnu11 $(CFLAGS) $(EXTRA) -c $< -o $@
bin/libtwrpmtp-legacy.so: $(MTP_O)
	$(CC) $(LDFLAGS) -shared -Wl,-soname,libtwrpmtp-legacy.so $(CRT)/crtbegin_so.o $^ -lusbhost \
	    -lutils -laosprecovery $(LIBS) $(CRT)/crtend_so.o -o $@
bin/recovery: $(MAIN_O) $(GUI_O) bin/libtwrpmtp-legacy.so
	$(CC) $(LDFLAGS) -pie -Wl,--dynamic-linker,/sbin/linker $(CRT)/crtbegin_dynamic.o $(MAIN_O) \
	    $(GUI_O) -ltwrpmtp-legacy -laosprecovery -ltar -lblkid -lminuitwrp -lminadbd -lmtdutils \
	    -ltwadbbu -lbootloader_message_twrp -lcrecovery -ltwrpdigest -lcrypto -lziparchive -lsparse \
	    -lcryptfsfde -lgpt_twrp -lopenaes $(LIBS) $(CRT)/crtend_android.o -o $@
