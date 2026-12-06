#
# Copyright (C) 2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from those products. Most specific first.
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base.mk)

# Inherit from QK1505 device
$(call inherit-product, device/360/QK1505/device.mk)

# Inherit some common LineageOS stuff (phone UI ergonomics; Wi-Fi-only overlays + RemovePackages strip telephony)
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# Device identifier. This must come after all inclusions
PRODUCT_DEVICE := QK1505
PRODUCT_NAME := lineage_QK1505
PRODUCT_BRAND := 360
PRODUCT_MODEL := 360 N4S
PRODUCT_MANUFACTURER := 360
TARGET_VENDOR := 360
BOARD_VENDOR := 360

PRODUCT_BUILD_PROP_OVERRIDES += \
    PRIVATE_BUILD_DESC="QK1505-user 6.0.1 MMB29M 6.0.020.P0.180810.QK1505 release-keys"

BUILD_FINGERPRINT := "360/QK1505/QK1505:6.0.1/MMB29M/6.0.020.P0.180810.QK1505:user/release-keys"
