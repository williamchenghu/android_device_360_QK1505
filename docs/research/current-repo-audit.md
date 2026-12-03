# Audit of `android_device_360_QK1505` Against LineageOS Bring-Up Requirements

- **Ticket**: [#4 — Audit current repo tree against LineageOS bring-up requirements](https://github.com/williamchenghu/android_device_360_QK1505/issues/4)
- **Parent Map**: [#1 — LineageOS porting blueprint for 360 N4S (QK1505)](https://github.com/williamchenghu/android_device_360_QK1505/issues/1)
- **Audited Commits**: `origin/cm-13.0` (`c187068`), `origin/lineage-15.1` (`d5452a6`), `origin/master` (`55b7b0f`)

---

## Executive Summary

The current `android_device_360_QK1505` repository is **not a working LineageOS 15.1 device tree**. It is an unfinished **CyanogenMod 13.0 (Android 6.0.1, non-Treble)** port forked from the Xiaomi Redmi 4 Prime (`markw`, MSM8953), with a single 4-file stub commit (`d5452a6`) on `lineage-15.1` that renames `lineage.mk` to `lineage_QK1505.mk`, adds `AndroidProducts.mk` / `vendorsetup.sh` / `lineage.dependencies`, and spoofs an `8.1.0` build fingerprint.

Key findings:
1. **Cannot build even on LineageOS 15.1 as-is**: `Android.mk` gates all sub-makefiles and symlinks behind `ifneq ($(filter markw,$(TARGET_DEVICE)),)` (`Android.mk:19`), so none of `rootdir`, `wifi`, `init`, `liblight`, `fingerprint`, `gps`, or `data-ipa-cfg-mgr` are built for `QK1505`. Several referenced paths (`include/`, `sepolicy/`, `rootdir/init.qiku.rc`) do not exist, and both `vendor/360/QK1505` and `kernel/360/msm8953` are missing.
2. **Stock `prebuilt/kernel` (Linux `3.18.24-perf`, Nov 2016) is a hard ceiling**: Decompressing `prebuilt/kernel` and its embedded `IKCONFIG` proves it lacks multi-domain binder (`CONFIG_ANDROID_BINDER_DEVICES`), eBPF (`CONFIG_BPF_SYSCALL`, `CONFIG_CGROUP_BPF`), `CONFIG_SDCARDFS_FS`, `CONFIG_EXT4_ENCRYPTION`, `CONFIG_CPUSETS`, and `CONFIG_MEMCG`. It **cannot boot Android 8.0+ (Treble/HIDL)** without at least a source-built kernel, and **any 3.18 kernel is hard-capped at LineageOS 18.1 (Android 11)** because Android 12+ (LineageOS 19.1–21) mandates in-kernel eBPF (`CGROUP_BPF`) replacing `xt_qtaguid`. Reaching LineageOS 19.1–21 requires porting/adopting a **Linux 4.9 MSM8953 kernel** (with QK1505's panel/touch/charger DTS) or an unofficial BPF-backported kernel.
3. **No dedicated `/vendor` partition, but 3.0 GiB `/system` is workable for pure LineageOS**: The 64 GB eMMC partition table (`partitions`) has a 3.0 GiB `/system`, 256 MiB `/cache`, 64 MiB `/oem`, and 54.5 GiB `/data`, with **no `/vendor` partition**. For pure LineageOS (no GApps), 3.0 GiB `/system` with `/system/vendor` (or repartitioning `userdata`/`system` for a real `/vendor` partition if pursuing Treble/GSI) is viable.
4. **Wi-Fi-only spare-device scope removes the worst blob debt**: Stripping RIL/IMS/CNE/DPM, the 32-bit-only legacy Camera HAL (`BOARD_QTI_CAMERA_32BIT_ONLY`), Goodix GF3208 fingerprint, and Qualcomm GPS leaves a clean MSM8953 core (display/FT8716 touch, WCNSS Pronto Wi-Fi, SMD Bluetooth, WCD933x/MSM8x16 audio, QPNP SMBCharger/FG).

---

## 1. Repository & Branch Baseline

| Branch | Head Commit | Summary |
|---|---|---|
| `origin/master` | `55b7b0f` | Initial commit (skeleton) |
| `origin/cm-13.0` | `c187068` | CM-13.0 port derived from `markw` (Redmi 4 Prime) with prebuilt stock 6.0.1 kernel |
| `origin/lineage-15.1` | `d5452a6` | 1 commit ahead of `cm-13.0` (4 files changed, +20 / -3 lines) |

Exact diff from `origin/cm-13.0` to `origin/lineage-15.1`:
- Added `AndroidProducts.mk` pointing to `lineage_QK1505.mk`.
- Added `vendorsetup.sh` with `add_lunch_combo lineage_QK1505-userdebug`.
- Added `lineage.dependencies` listing only `android_device_qcom_common`, `android_device_qcom_sepolicy`, and `android_device_lineage_sepolicy` (**no kernel repo and no vendor repo**).
- Renamed `lineage.mk` -> `lineage_QK1505.mk`, switched `vendor/cm` -> `vendor/lineage`, and changed `BUILD_FINGERPRINT` from `6.0.1/MMB29M/6.0.042.P0.161110.QK1505` to a synthetic `8.1.0/MMB29M/8.1.001.P0.190819.QK1505:userdebug/test-keys`.

Nothing in `BoardConfig.mk`, `device.mk`, `rootdir/`, `audio/`, `wifi/`, `gps/`, `liblight/`, `fingerprint/`, `init/`, or `proprietary-files.txt` was updated for Android 8.1 / LineageOS 15.1.

---

## 2. Prebuilt Kernel & Embedded Hardware Audit (`prebuilt/kernel`)

Inspecting `prebuilt/kernel` (19,690,073 bytes) shows it is an ARM64 `Image.gz-dtb` (gzip-compressed kernel image of 21,867,008 bytes decompressed, followed by 10,773,917 bytes containing **51 appended FDT/DTB blobs**).

### 2.1 Kernel Banner & Toolchain
Extracted from the decompressed kernel image:
```text
Linux version 3.18.24-perf (system1@localhost) (gcc version 4.9.x-google 20140827 (prerelease) (GCC) ) #1 SMP PREEMPT Thu Nov 10 15:09:00 UTC 2016
```
This matches the stock 360OS 2.0 Android 6.0.1 build date (`161110` in `cm-13.0`'s `BUILD_FINGERPRINT`).

### 2.2 Embedded `IKCONFIG` Audit (4,508 lines extracted from `IKCFG_ST`..`IKCFG_ED`)

| Subsystem | Kernel Config in `prebuilt/kernel` | Impact on LineageOS 15.1–21 |
|---|---|---|
| **Architecture** | `CONFIG_ARM64=y`, `CONFIG_COMPAT=y`, `CONFIG_ARM64_4K_PAGES=y`, `CONFIG_ARM64_VA_BITS=39`, `CONFIG_ARCH_MSM8953=y` | Standard 64-bit ARMv8-A + 32-bit compat. |
| **Binder** | `CONFIG_ANDROID_BINDER_IPC=y` only. **No `CONFIG_ANDROID_BINDER_DEVICES`**, **no `CONFIG_ANDROID_BINDERFS`**. | **Hard blocker for Android 8.0+ (Treble)**: AOSP Treble requires `CONFIG_ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"` ([AOSP Kernel Config](https://source.android.com/docs/core/architecture/hidl/binder-ipc)). Android 11+/12+ expects BinderFS or multi-domain binder. |
| **eBPF & Traffic Accounting** | `CONFIG_BPF=y` (classic cBPF only). **`# CONFIG_BPF_SYSCALL is not set`**, **`# CONFIG_BPF_JIT is not set`**, **`# CONFIG_NET_CLS_BPF is not set`**, no `CONFIG_CGROUP_BPF`. Uses `CONFIG_NETFILTER_XT_MATCH_QTAGUID=y`. | **Hard blocker for Android 12+ (LineageOS 19.1+)**: AOSP removed `xt_qtaguid`/`iptables` accounting and mandates in-kernel eBPF (`CGROUP_BPF`, `BPF_SYSCALL`) requiring Linux >= 4.9 ([AOSP eBPF](https://source.android.com/docs/core/architecture/kernel/bpf); [LineageOS Changelog 26](https://lineageos.org/Changelog-26/)). |
| **Cgroups & Scheduler** | `CONFIG_CGROUPS=y`, `CONFIG_CGROUP_FREEZER=y`, `CONFIG_CGROUP_CPUACCT=y`, `CONFIG_CGROUP_SCHED=y`. **No `CONFIG_CPUSETS`**, **no `CONFIG_MEMCG`**, **no `CONFIG_BLK_CGROUP`**, **no `CONFIG_SCHED_TUNE`**, **no `CONFIG_PSI`**. | `init.qcom.power.rc` and `init.target.rc` write to `/dev/cpuset/*` and `/sys/fs/cgroup/memory/*`, which silently fail without `CPUSETS`/`MEMCG`. Android 10–14 `lmkd` and task profiles rely heavily on `MEMCG`/`PSI`/`CGROUP_V2`. |
| **Filesystems & Encryption** | `CONFIG_EXT4_FS=y`, `CONFIG_EXT4_FS_SECURITY=y`, `CONFIG_FUSE_FS=y`, `CONFIG_DM_CRYPT=y`, `CONFIG_DM_VERITY=y`. **`# CONFIG_F2FS_FS is not set`**, **`# CONFIG_OVERLAY_FS is not set`**, **no `CONFIG_SDCARDFS_FS`**, **no `CONFIG_EXT4_ENCRYPTION` / `CONFIG_FS_ENCRYPTION`**. | No File-Based Encryption (FBE) support in kernel; Android 13 (LineageOS 20) completely removed Full-Disk Encryption (`encryptable=footer`) ([AOSP FDE](https://source.android.com/docs/security/features/encryption/full-disk)). No `sdcardfs` (Android 8–10) or `overlayfs`. |
| **SELinux** | `CONFIG_SECURITY_SELINUX=y`, `CONFIG_SECURITY_SELINUX_DEVELOP=y`, `CONFIG_AUDIT=y`, `CONFIG_SECCOMP=y`. | Linux 3.18 caps SELinux policydb at v29 without backports; Android 8.0+ uses policydb v30+ (extended ioctl permissions). `BoardConfig.mk:48` forces `androidboot.selinux=permissive`. |
| **Modules** | `CONFIG_MODULES=y` | Out-of-tree `pronto_wlan.ko` (`proprietary-files.txt:1546`) must match kernel vermagic `3.18.24-perf` if using prebuilt kernel. |

### 2.3 Actual QK1505 Hardware Identified from Kernel Config & Appended DTBs

Cross-referencing `IKCONFIG` and the 51 appended DTBs exposes where the QK1505 hardware differs from the `markw` device tree files:
- **Display & Touch**: DTB contains `qcom,mdss_dsi_ft8716_1080p_video` (`ft8716 1080p video mode dsi panel`, FocalTech FT8716 1080p TDDI), with `CONFIG_TOUCHSCREEN_FT8716=y` and `CONFIG_TOUCHSCREEN_SYNAPTICS_DSX=y` enabled (`# CONFIG_TOUCHSCREEN_FT5X06 is not set`). By contrast, `device.mk:169` ships `ft5x06_ts.kl` and `proprietary-files.txt:1531-1532` lists `ft5346_biel_1080p.ini` / `ft5346_oufei_1080p.ini` (copied from `markw`).
- **Wi-Fi**: `CONFIG_WCNSS_CORE=y`, `CONFIG_WCNSS_CORE_PRONTO=y` (Qualcomm WCNSS Pronto, `pronto_wlan.ko`), `# CONFIG_CNSS is not set`.
- **Bluetooth**: `CONFIG_MSM_BT_POWER=y`, `CONFIG_MSM_SMD=y`, `CONFIG_BT_RFCOMM=y`, `CONFIG_BT_HIDP=y` (Qualcomm SMD HCI transport `hci_smd`, matching `system.prop:53`).
- **Audio**: DTBs list `msm8953-snd-card-mtp` and `msm8953-tasha-snd-card`. Kernel enables `CONFIG_SND_SOC_MSM8X16=y`, `CONFIG_SND_SOC_MSM8X16_WCD=y`, `CONFIG_SND_SOC_WCD9330=y`, `CONFIG_SND_SOC_WCD9335=y`, `CONFIG_SND_SOC_WSA881X=y`.
- **Charging & Battery**: `CONFIG_QPNP_SMBCHARGER=y`, `CONFIG_SMB135X_CHARGER=y`, `CONFIG_QPNP_FG=y`, `CONFIG_BATTERY_BCL=y`.
- **Fingerprint**: DTB contains `goodix,fingerprint` / `goodix_gf3208` and kernel enables `CONFIG_FINGERPRINT_GOODIX_GF3208=y` (no FPC driver enabled in kernel config).

---

## 3. Structural Defects & Broken References in the Current Repo

Even before considering Android 8–14 architectural changes, the current tree has multiple fatal defects:

1. **Top-level `Android.mk` never executes for `QK1505`**:
   - `Android.mk:19`: `ifneq ($(filter markw,$(TARGET_DEVICE)),)` — because `full_QK1505.mk:23` sets `PRODUCT_DEVICE := QK1505`, **zero** sub-makefiles (`rootdir`, `wifi`, `init`, `liblight`, `fingerprint`, `gps`, `data-ipa-cfg-mgr`) and zero symlink targets (`wifi_symlinks`, `RFS_*_SYMLINKS`) are ever parsed.
2. **Missing directories and source files referenced by makefiles**:
   - `BoardConfig.mk:19`: `TARGET_SPECIFIC_HEADER_PATH := $(LOCAL_PATH)/include` — `include/` does not exist.
   - `BoardConfig.mk:181`: `BOARD_SEPOLICY_DIRS += $(LOCAL_PATH)/sepolicy` — `sepolicy/` does not exist.
   - `rootdir/Android.mk:46-52`: defines `LOCAL_MODULE := init.qiku.rc` (`LOCAL_SRC_FILES := init.qiku.rc`), which does not exist in `rootdir/`.
3. **Malformed kernel cmdline**:
   - `BoardConfig.mk:47`: `BOARD_KERNEL_CMDLINE := androidboot.hardware=androidboot.console=ttyHSL0 androidboot.hardware=qcom ...` — mangled `androidboot.hardware=androidboot.console=ttyHSL0` token.
4. **Broken blob extraction scripts**:
   - `extract-files.sh:20-21`: `DEVICE=360` and `VENDOR=QK1505` are **swapped** (compared to `setup-makefiles.sh:21-22`: `DEVICE=QK1505`, `VENDOR=360`).
   - Both `extract-files.sh:29` and `setup-makefiles.sh:30` source `vendor/cm/build/tools/extract_utils.sh` (removed in LineageOS 15.1+, moved to `vendor/lineage/build/tools/extract_utils.sh`).
5. **Missing external repos**:
   - `device.mk:22` and `BoardConfig.mk:198` require `vendor/360/QK1505/QK1505-vendor.mk` and `BoardConfigVendor.mk` (not present in this repo or `lineage.dependencies`).
   - `BoardConfig.mk:52` points to `TARGET_KERNEL_SOURCE := kernel/360/msm8953` with `TARGET_KERNEL_CONFIG := lineageos_QK1505_defconfig` (not present).
6. **Stale `markw` / Redmi 4 Prime carryovers**:
   - `system.prop:2` (`# system.prop for markw`), `system.prop:156` (`ro.build.display.wtid=SW_S88553AA1_V060_M21_MP_XM`), `overlay/.../power_profile.xml:28` (`battery.capacity = 4000` instead of 5000/5060 mAh; CPU speeds only up to 1.21 GHz from MSM8916), `BoardConfig.mk:149` (`BOARD_USERDATAIMAGE_PARTITION_SIZE := 9999220736` = 9.3 GiB instead of 54.5 GiB), `rootdir/fstab.qcom:15,18` (duplicate `/frp` line), and `proprietary-files.txt` (1,546 lines including OnePlus 3 `libuiblur.so`, `markw` `qdcm_calib_data_*` / `ft5346_*`, and ~950 lines of multi-device camera chromatix blobs).

---

## 4. Partition Layout & Non-Treble Storage Constraints

From `partitions` (`/proc/partitions` dump of the 64 GB eMMC `mmcblk0`, 61,071,360 × 1 KiB blocks):

| Partition | Block Device | Actual Size (`partitions`) | `BoardConfig.mk` Value | Notes |
|---|---|---|---|---|
| `boot` | `mmcblk0p30` | 64 MiB (65,536 KiB) | `0x04000000` (64 MiB) | Matches; ample for kernel + ramdisk. |
| `recovery` | `mmcblk0p31` | 64 MiB (65,536 KiB) | `0x04000000` (64 MiB) | Matches; ample for TWRP / Lineage Recovery. |
| `system` | `mmcblk0p32` | **3.0 GiB** (3,145,728 KiB) | `3221225472` (3.0 GiB) | Matches. Must hold both `/system` and `/system/vendor` unless repartitioned. |
| `cache` | `mmcblk0p34` | 256 MiB (262,144 KiB) | `268435456` (256 MiB) | Matches. |
| `persist` | `mmcblk0p35` | 32 MiB (32,768 KiB) | `33554432` (32 MiB) | Matches; holds Wi-Fi NV (`WCNSS_qcom_wlan_nv.bin`), BT, sensors, DRM. |
| `oem` | `mmcblk0p42` | 64 MiB (65,536 KiB) | *(not set)* | Mounted at `/oem` by `init.target.rc:47`; **far too small** to repurpose as `/vendor` (typical MSM8953 `/vendor` is 400–800 MiB). |
| `modem` | `mmcblk0p16` | 84 MiB (86,016 KiB) | *(not set)* | Mounted at `/firmware` (contains WCNSS/ADSP/modem firmware). |
| `dsp` | `mmcblk0p9` | 16 MiB (16,384 KiB) | *(not set)* | Mounted at `/dsp` (ADSP libraries). |
| `userdata` | `mmcblk0p51` | **54.5 GiB** (57,158,599 KiB) | `9999220736` (9.3 GiB — **wrong**) | Huge slack if dynamic/GPT repartitioning is ever desired. |
| **`vendor`** | **None** | **0** | *(not set)* | **Non-Treble stock layout.** |

### Storage & Treble Implications
- **Without repartitioning (pure LineageOS, no GApps)**: A pure LineageOS build (including `/system/vendor` via `TARGET_COPY_OUT_VENDOR := system/vendor`) fits inside **3.0 GiB `/system`** from LineageOS 15.1 through LineageOS 20/21 (~1.1–2.2 GiB depending on version and stripped blobs).
- **With Treble / GSI**: Booting a Treble GSI requires a dedicated `/vendor` partition (typically 512 MiB–1 GiB), which does not exist on stock QK1505 and cannot fit in `/oem` (64 MiB) or `/cache` (256 MiB). Using a Treble GSI would require GPT repartitioning (e.g., carving `/vendor` from `userdata` or `system`) plus building a compatible vendor image.
- **`rootdir/fstab.qcom`**: Uses Android 6.0 `voldmanaged` syntax, `encryptable=footer` (FDE, removed in Android 13 / LineageOS 20), and lacks `first_stage_mount` / `avb` / `latemount` flags expected by Android 10+ (LineageOS 17.1+).

---

## 5. Incompatibility Matrix: Current Tree vs. LineageOS 15.1 through 21

| Technical Area | Current Tree (`cm-13.0` / `lineage-15.1` stub) | LOS 15.1 (8.1) | LOS 16.0 (9) | LOS 17.1 (10) | LOS 18.1 (11) | LOS 19.1 (12L) | LOS 20 (13) | LOS 21 (14) |
|---|---|---|---|---|---|---|---|---|
| **Prebuilt 3.18.24 kernel** | `prebuilt/kernel` (no `hwbinder`/`vndbinder`, no `CPUSETS`, no `BPF_SYSCALL`, no `SDCARDFS`, no FBE) | **Blocked** (needs multi-domain binder + policydb v30) | **Blocked** | **Blocked** | **Blocked** | **Blocked** | **Blocked** | **Blocked** |
| **Source-built 3.18 kernel** | Missing `kernel/360/msm8953` | Viable (CAF LA.UM.6.6 / 3.18 with Treble patches) | Viable | Viable (needs `first_stage_mount` / cgroup patches) | Viable (last official LOS release for 3.18) | **Blocked** (eBPF `CGROUP_BPF` mandatory; 3.18 lacks eBPF) | **Blocked** | **Blocked** |
| **Source-built 4.9 MSM8953 kernel** | Requires porting QK1505 DTS (FT8716 panel/touch, charger, audio) onto community `msm-4.9` | Viable | Viable | Viable | Viable | **Viable** (with BPF backports) | **Viable** | **Viable** (4.9 still supported in LOS 21 with BPF backports) |
| **HAL Interface (VINTF)** | Legacy `hw_module_t` only (`liblight`, `fingerprint`, `gps`, `audio`, `hwcomposer`); no `manifest.xml` | **HIDL** required + `manifest.xml` (passthrough or binderized) | HIDL | HIDL | HIDL (legacy HAL1/passthrough increasingly deprecated) | HIDL / early AIDL | **AIDL** migration (Light, Power, Vibrator, Health, Audio/BT) | AIDL (legacy HIDL HALs further pruned) |
| **Audio Config** | `audio/audio_policy.conf` + `USE_CUSTOM_AUDIO_POLICY := 1` | `.conf` still works (XML preferred) | `.conf` deprecated | **Removed** — must migrate to `audio_policy_configuration.xml` | XML required | XML + HIDL/AIDL Audio HAL | XML + Audio HAL v6/v7 | XML + Audio HAL v7/AIDL |
| **Wi-Fi Stack** | Out-of-tree `pronto_wlan.ko`, `wcnss_service`, `WPA_SUPPLICANT_VERSION := VER_0_8_X`, `lib_driver_cmd_qcwcn` | Needs HIDL Wi-Fi HAL 1.0 + `wpa_supplicant` HIDL | HIDL Wi-Fi 1.2 | HIDL Wi-Fi 1.3 | HIDL Wi-Fi 1.4 | HIDL Wi-Fi 1.5 | AIDL/HIDL Wi-Fi 1.6 (`qcacld-2.0` / `prima` on 4.9) | AIDL Wi-Fi |
| **Bluetooth Stack** | `hci_qcomm_init` + `init.qcom.bt.sh` + `BLUETOOTH_HCI_USE_MCT` + `hci_smd` | Needs `android.hardware.bluetooth@1.0` HIDL (QTI or AOSP) | HIDL 1.0 | HIDL 1.0 | HIDL 1.0 | HIDL 1.0/1.1 | HIDL 1.0/1.1 or AIDL | AIDL / HIDL 1.0 |
| **Storage & Encryption** | `encryptable=footer` (FDE), no `/vendor`, no `first_stage_mount` | FDE works (or unencrypted) | FDE works | Needs `first_stage_mount` / SAR (`system-as-root`) | SAR + FDE/unencrypted | SAR + FDE/unencrypted | **FDE removed** — must use FBE (needs 4.9+ `CONFIG_FS_ENCRYPTION`) or unencrypted `userdata` | FBE or unencrypted `userdata` |
| **SELinux** | No `sepolicy/` dir; `androidboot.selinux=permissive` | Permissive works for bring-up; enforcing needs Treble split sepolicy | Same | Same | Same | Same | Same | Same |
| **Build System & Legacy Flags** | `MALLOC_IMPL := dlmalloc`, `BOARD_USES_CYANOGEN_HARDWARE`, `TARGET_LDPRELOAD := libNimsWrap.so`, `PRODUCT_BOOT_JARS`, `mkbootimg.mk`, `vendorsetup.sh` | `dlmalloc`, `CYANOGEN_HARDWARE`, `TARGET_LDPRELOAD` broken/removed | Same + `TARGET_USES_MKE2FS` | `add_lunch_combo` deprecated; `COMMON_LUNCH_CHOICES` | Soong/Android.bp migration; `PRODUCT_COPY_FILES` checks | Stricter Soong/VNDK checks | Same | `Android.mk` restrictions; `mkbootimg.mk` replaced by standard bootimage flags |
| **32-bit Camera Blobs** | `BOARD_QTI_CAMERA_32BIT_ONLY := true`, 6.0.1 `camera.msm8953.so` + `mm-qcamera-daemon` | Needs camera HIDL 2.4 provider + shim for 6.0.1 blobs (fragile) | Increasingly broken (NDK/linker namespace changes) | Very fragile / broken without 8.1+ blobs | Broken without Oreo/Pie vendor blobs | Broken | Broken | Broken |

*Primary sources*: [AOSP Treble & Binder IPC](https://source.android.com/docs/core/architecture/hidl/binder-ipc), [AOSP eBPF Traffic Monitoring](https://source.android.com/docs/core/architecture/kernel/bpf), [AOSP Full-Disk Encryption Removal](https://source.android.com/docs/security/features/encryption/full-disk), [LineageOS Changelog 26 (eBPF & 3.18 sunset)](https://lineageos.org/Changelog-26/).

---

## 6. Wi-Fi-Only Spare-Device Hardware Bar Assessment

Mapping the repo's hardware components against the parent blueprint's hardware bar:

### Must-Have Subsystems
1. **Boot & Recovery**:
   - `boot` (64 MiB) and `recovery` (64 MiB) partitions are large and standard (`pagesize 2048`, `base 0x80000000`).
   - Requires fixing `BoardConfig.mk:47` cmdline, replacing `prebuilt/kernel` with a source-built kernel, and adopting standard `fstab.qcom` + `system-as-root` (for LOS 17.1+).
2. **Display & Touch (FT8716 1080p TDDI / Synaptics DSX)**:
   - **Highest hardware-specific porting risk**: The stock kernel DTB confirms QK1505 uses a `qcom,mdss_dsi_ft8716_1080p_video` panel + `CONFIG_TOUCHSCREEN_FT8716=y` (and `synaptics,dsx`). Any community MSM8953 kernel (3.18 or 4.9) will need the exact FT8716 DSI panel timings and FT8716 touch driver/DT bindings (which can be extracted/decompiled from the stock DTBs in `prebuilt/kernel`, or taken from a community QK1505 kernel tree).
   - Adreno 506 GPU (`libEGL_adreno.so`, `a506_zap.*`) is standard across all MSM8953 devices (`mido`, `tissot`, `daisy`, `markw`, `vince`), so modern 64-bit/32-bit Adreno 506 blobs can be reused directly from MSM8953 LineageOS vendor trees!
3. **Wi-Fi (WCNSS Pronto)**:
   - Standard MSM8953 WCNSS Pronto (`WCNSS_cfg.dat`, `WCNSS_qcom_cfg.ini`, `wcnss_service`, `/persist/WCNSS_qcom_wlan_nv.bin`).
   - Well-supported on both 3.18 and 4.9 MSM8953 LineageOS kernels (`qcacld-2.0` / `prima` built in-tree or as module) and standard AOSP/LineageOS Wi-Fi HIDL/AIDL HALs.
4. **Bluetooth (Qualcomm WCNSS SMD)**:
   - Standard MSM8953 SMD Bluetooth (`ro.qualcomm.bt.hci_transport=smd`, `btnvtool`, `hci_qcomm_init`). Well-supported across MSM8953 LineageOS trees through LOS 20/21 via `android.hardware.bluetooth@1.0-impl-qti` / `wcnss_filter`.
5. **Audio (MSM8953 WCD / Tasha)**:
   - Kernel enables `WCD9330`/`WCD9335`/`MSM8x16_WCD`; DTBs reference `msm8953-snd-card-mtp` and `msm8953-tasha-snd-card`.
   - Must replace legacy `audio/audio_policy.conf` with `audio_policy_configuration.xml` and use open-source CAF `hardware/qcom-caf/msm8996/audio` (or `msm8953` audio HAL) instead of the 6.0.1 prebuilt `audio.primary.msm8953.so`, pairing it with QK1505's `mixer_paths*.xml` and ACDB calibration files (or standard MSM8953 MTP ACDBs).
6. **Charging & Battery (QPNP SMBCharger + SMB135x + QPNP FG)**:
   - Standard Qualcomm PM8953 charging/fuel-gauge stack (`CONFIG_QPNP_SMBCHARGER=y`, `CONFIG_QPNP_FG=y`, `hvdcp_opti`). Needs `power_profile.xml` corrected from 4000 mAh to 5000/5060 mAh and standard Android Health HIDL/AIDL HAL.

### Optional / Best-Effort Subsystems (Safe to Drop or Defer)
- **Cellular / RIL / IMS / CNE / DPM**: Dropping these eliminates `TARGET_LDPRELOAD := libNimsWrap.so`, `PRODUCT_BOOT_JARS` (`dpmapi`, `com.qti.dpmframework`), `qmuxd`/`netmgrd`/`rild`, and ~120 lines of 6.0.1 radio/IMS blobs in `proprietary-files.txt`. (Note: keep `rmt_storage` / `pm-service` / `qseecomd` if needed by WCNSS/ADSP subsystem bring-up.)
- **Camera**: Dropping/deferring eliminates the 32-bit-only 6.0.1 `camera.msm8953.so` + ~950 lines of chromatix blobs — the single biggest blocker when upgrading 6.0.1 MSM8953 trees past Android 8.1.
- **Fingerprint (Goodix GF3208)**: Eliminates `gx_fpd`, `FingerprintWrapper.cpp`, and 6.0.1 Goodix TEE blob incompatibilities.
- **GPS**: Eliminates the entire in-tree 6.0.1 `gps/` HAL (~60 files) and `com.qti.location.sdk` boot jar.

---

## 7. Key Takeaways for the Porting Blueprint

1. **Do not try to incrementally patch this `cm-13.0` tree forward**: It is a broken `markw` fork missing its kernel source, vendor blobs, and sepolicy. Treat this repo only as a **hardware reference** (specifically `partitions`, `prebuilt/kernel` DTBs/kconfig, `audio/mixer_paths*.xml`, `wifi/WCNSS_*`, and `liblight/lights.c`).
2. **Kernel source determines the maximum LineageOS version**:
   - **Prebuilt 3.18.24**: Unusable for LineageOS 15.1+.
   - **Community 3.18 kernel** (with Treble binder/sepolicy patches): Caps at **LineageOS 18.1 (Android 11)**.
   - **Community 4.9 MSM8953 kernel** (with QK1505 FT8716 panel/touch & charger DTS): Unlocks **LineageOS 19.1, 20, and 21 (Android 12L–14)**, reusing common MSM8953 vendor blobs (Adreno 506, WCNSS, BT, Audio, QPNP) from mature MSM8953 LineageOS trees (e.g., `mido`/`tissot`/`daisy`/`vince`).
3. **3.0 GiB `/system` is sufficient for pure LineageOS** (using `/system/vendor` without repartitioning), while avoiding GApps and stripping RIL/camera/fingerprint/GPS blobs keeps image size well under budget.
