$(call inherit-product, $(SRC_TARGET_DIR)/product/base.mk)
$(call inherit-product, vendor/omni/config/common.mk)

PRODUCT_NAME := omni_BB
PRODUCT_DEVICE := BB
PRODUCT_BRAND := Dell
PRODUCT_MODEL := Venue 8 7840
PRODUCT_MANUFACTURER := Dell

PRODUCT_COPY_FILES += \
    device/dell/BB/recovery/init.recovery.mofd_v1.rc:recovery/root/init.recovery.mofd_v1.rc \
    device/dell/BB/prebuilt/tngdisp.ko:recovery/root/lib/modules/tngdisp.ko \
    device/dell/BB/prebuilt/rmi4.ko:recovery/root/lib/modules/rmi4.ko \
    device/dell/BB/prebuilt/thermald:recovery/root/sbin/venue_thermald
