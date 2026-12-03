# Survey of Existing QK1505 Community Trees, Kernels, ROM Ports, and Sibling MSM8953 References

> **Ticket:** [williamchenghu/android_device_360_QK1505#3](https://github.com/williamchenghu/android_device_360_QK1505/issues/3)  
> **Parent Map:** [#1 — LineageOS porting blueprint for 360 N4S (QK1505)](https://github.com/williamchenghu/android_device_360_QK1505/issues/1)  
> **Unblocks:** [#6 — Choose build vs. reuse strategy and target LineageOS version](https://github.com/williamchenghu/android_device_360_QK1505/issues/6), [#8 — Define kernel, vendor blobs, and partition strategy](https://github.com/williamchenghu/android_device_360_QK1505/issues/8)

---

## Executive Summary

1. **QK1505 community ecosystem is minimal and frozen in 2016–2017.** Only two original community device trees exist on GitHub (`Liberations` CM-13.0 and `gbdb123` CM-14.1), both paired with Android 6.0/7.1 vendor blobs and **prebuilt stock Linux 3.18 kernels**. No public QK1505 kernel source repository (3.18 or 4.9), no official TWRP/LineageOS port, and no Project Treble/GSI support exist.
2. **Critical bootloader & hardware finding from `lk2nd`:** `msm8916-mainline/lk2nd` added `360-qk1505-a02` in June 2026 ([commit `f494c016`](https://github.com/msm8916-mainline/lk2nd/commit/f494c016bca1352637870fb2715d5e2157e0d4a4)), documenting that the bootloader is locked/non-unlockable and **requires signed boot images (`SIGN_BOOTIMG=1`)**, and identifying the display panel (`qcom,mdss_dsi_ft8716_1080p_video`) and Qualcomm board ID (`QCOM_BOARD_ID(QRD, 2, 0)`).
3. **Best-maintained sibling MSM8953 references:**
   - **Modern community gold standard (Android 15 / LineageOS 22.2):** Xiaomi Redmi Note 4/4X (`mido`) by `zeelog` — runs **Linux 4.9.337** on a device that also originally shipped with Android 6.0 / Linux 3.18 / non-Treble A-only layout.
   - **Official LineageOS MSM8953 reference (Android 13–14 / LineageOS 20–21):** Xiaomi Mi A1 (`tissot`) + `android_device_xiaomi_msm8953-common` + `android_kernel_xiaomi_msm8953` (Linux 4.9.227).
   - **Active official LineageOS 22.2 sibling (SDM632 / MSM8953 family):** Motorola Moto G7 Play (`channel`) on Linux 4.9.337.
   - **Linux 3.18 upper-bound reference:** Lenovo P2 (`kuntao`) reached official LineageOS 18.1 (Android 11) on Linux 3.18.
4. **Realistic targets for QK1505:**
   - **Prebuilt 3.18 kernel:** Practical ceiling is **LineageOS 15.1 (Android 8.1)** (or unstable 16.0), with SELinux permissive and no kernel CVE/feature patches.
   - **Source-built 3.18 kernel (if reconstructed):** Ceiling is **LineageOS 18.1 (Android 11)**; blocked from Android 12+ by eBPF/NetBpfLoad requirements.
   - **Source-built 4.9 kernel (ported from `mido`/`tissot` + QK1505 board/panel/peripherals):** Realistic ceiling is **LineageOS 21–22.2 (Android 14–15)**, provided a `/vendor` partition strategy and boot-image signing (`SIGN_BOOTIMG=1` or `lk2nd`) are in place.

---

## 1. Existing 360 N4S Snapdragon (`QK1505` / `1505-A02`) Community Artifacts

### 1.1 Device Trees (GitHub)

| Repository | Branch | Android / ROM Base | Last Commit | Kernel Strategy | Notes |
| --- | --- | --- | --- | --- | --- |
| [`Liberations/android_device_360_QK1505`](https://github.com/Liberations/android_device_360_QK1505) | `cm-13.0` | Android 6.0 (CM 13.0) | 2017-03-22 (`c1870682`) | Prebuilt (`prebuilt/kernel`) | Upstream parent of `williamchenghu/android_device_360_QK1505`. Also forked by `jc654123` and `haohao3344` (both dormant 2017). |
| [`gbdb123/android_device_360_QK1505`](https://github.com/gbdb123/android_device_360_QK1505) | `cm-14.1` | Android 7.1 (CM/LOS 14.1) | 2017-12-15 (`032a8be1`) | Prebuilt (`TARGET_PREBUILT_KERNEL := $(LOCAL_PATH)/kernel`) | Single-commit tree; `lineage.dependencies` references non-existent `android_kernel_360_msm8953`. |
| [`williamchenghu/android_device_360_QK1505`](https://github.com/williamchenghu/android_device_360_QK1505) | `lineage-15.1` | Android 8.1 (LineageOS 15.1) | Current repo | Prebuilt (`prebuilt/kernel`) | Fork of `Liberations/android_device_360_QK1505` targeting LineageOS 15.1. |

### 1.2 Kernel Sources (3.18 vs. 4.9)

- **No public QK1505 kernel source exists on GitHub** (neither 3.18 nor 4.9). Searching GitHub for `android_kernel_360`, `QK1505`, `1505-A02`, and `qiku msm8953` yields zero QK1505 kernel repositories.
- Although Qihoo 360 is subject to GNU GPLv2 for its modified Linux 3.18 kernel, no lasting public GPL source drop for QK1505-A02 was archived (older `bbs.360.cn` links are defunct; the only surviving 360/QiKU Qualcomm kernel repo found on GitHub is for a later SDM630 model, [`dadyLeery/android_kernel_360qiku_1707-A01_sdm630`](https://github.com/dadyLeery/android_kernel_360qiku_1707-A01_sdm630)).
- Every existing QK1505 device tree (`Liberations`, `gbdb123`, `williamchenghu`) relies on a **prebuilt stock Linux 3.18 kernel binary**.

### 1.3 Vendor Blob Repositories

| Repository | Branch | Last Updated | Target Android Version | Notes |
| --- | --- | --- | --- | --- |
| [`Liberations/proprietary_vendor_360_QK1505`](https://github.com/Liberations/proprietary_vendor_360_QK1505) | `master` | 2016-12-29 | Android 6.0 (CM 13.0) | Marshmallow proprietary blobs (`QK1505-vendor.mk`, `BoardConfigVendor.mk`). |
| [`gbdb123/android_vendor_360_QK1505`](https://github.com/gbdb123/android_vendor_360_QK1505) | `cm-14.1` | 2017-12-15 | Android 7.1 (CM 14.1) | Nougat proprietary blobs; newest publicly archived QK1505 vendor repo. |

No Android 8.1+ or Project Treble vendor blob repository exists for QK1505.

### 1.4 TWRP / Custom Recovery

- **No official TWRP build** exists for QK1505.
- [`lichongjia/GitHubActions_AutoBuild_recovery`](https://github.com/lichongjia/GitHubActions_AutoBuild_recovery) (updated March 2022) configures a GitHub Actions workflow using `minimal-manifest-twrp/platform_manifest_twrp_omni` (`twrp-7.1`) with `gbdb123/android_device_360_QK1505` (`cm-14.1`) as the device tree (`config.json`).
- Unofficial TWRP images circulated historically on Chinese forums (移动叔叔, 奇珀网, Baidu Netdisk) and occasionally in 4PDA archives, typically flashed via Qualcomm EDL (9008) or signed recovery images; Chinese modding guides repeatedly warn to back up EFS/NVRAM/modemst partitions to avoid IMEI loss during 9008 flashing.

### 1.5 Unofficial ROMs, XDA, 4PDA, and Chinese Communities

- **XDA-Developers:** Virtually no active development threads or stable ROMs for the 360 N4S Snapdragon (`1505-A02` / `QK1505`); international developer adoption was minimal because the device was China-domestic and also had a separate MediaTek Helio X20 variant.
- **4PDA:** Occasional archived flashing/unbrick guides and stock firmware mirrors for `1505-A02`, but no maintained LineageOS or AOSP ROMs.
- **Chinese communities (CoolApk, Baidu Tieba, GitHub):**
  - [`chanyungfei/Patchrom-MIUI-device-360-1505-A02`](https://github.com/chanyungfei/Patchrom-MIUI-device-360-1505-A02) (`marshmallow`, Dec 2016) — MIUI Patchrom port for 1505-A02.
  - Early unofficial CM 13.0 / CM 14.1 builds were reported to suffer from broken or unstable camera, fingerprint, and radio/Wi-Fi; most Chinese users settled on debloated stock 360OS.
  - No official or maintained MoKee (魔趣) or LineageOS port exists.

### 1.6 Project Treble / GSI Status

- **Not supported.** Stock 360OS shipped with Android 6.0/7.1 on a legacy **non-Treble partition layout** (no dedicated `/vendor` partition) and Linux 3.18 kernel.
- No community Treble-repartitioned vendor tree exists for QK1505; flashing a GSI without first creating/repurposing a `/vendor` partition and providing Treble-compliant HALs and kernel will bootloop or brick the device.

### 1.7 Secondary Bootloader & Mainline Linux (`lk2nd`)

A major recent primary-source discovery is [`msm8916-mainline/lk2nd`](https://github.com/msm8916-mainline/lk2nd) (also mirrored in [`LineageOS/android_external_lk2nd`](https://github.com/LineageOS/android_external_lk2nd)):

- Commit [`f494c016`](https://github.com/msm8916-mainline/lk2nd/commit/f494c016bca1352637870fb2715d5e2157e0d4a4) (2026-06-24, by `Tikily`) added `360-qk1505-a02` (`Qiku 360 N4s Snapdragon`) to [`lk2nd/device/dts/msm8953/msm8953-qrd-sku3.dts`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/device/dts/msm8953/msm8953-qrd-sku3.dts).
- Key hardware and bootloader facts documented directly in that DTS:
  - **Qualcomm MSM/Board ID:** `qcom,msm-id = <QCOM_ID_MSM8953 0>;`, `qcom,board-id = <QCOM_BOARD_ID(QRD, 2, 0) 0>;`
  - **Display Panel:** `qcom,mdss_dsi_ft8716_1080p_video` (`compatible = "360,ft8716"`)
  - **Bootloader Quirk:**
    > `Warning: Bootloader is locked and cannot be unlocked. This device requires signed boot images (SIGN_BOOTIMG=1) for booting.`
- No mainline Linux kernel DTS (`msm8953-360-qk1505.dts`) has been published yet, but `lk2nd` support means a signed `lk2nd` secondary bootloader can potentially chain-load unsigned kernels/boot images or provide fastboot on a locked stock bootloader.

---

## 2. Best-Maintained Sibling MSM8953 (Snapdragon 625) LineageOS Trees

Because QK1505 has no modern device tree or kernel source, sibling MSM8953 (and closely related SDM632) LineageOS trees are essential as architecture, HAL, and kernel 4.9 bring-up references.

| Device (Codename) | SoC | Maintenance | Highest LineageOS / Android | Kernel Repo & Version | Key Reference Value for QK1505 |
| --- | --- | --- | --- | --- | --- |
| **Xiaomi Redmi Note 4/4X (`mido`)** | MSM8953 | Community ([`zeelog`](https://github.com/zeelog/android_device_xiaomi_mido)) | **LineageOS 22.2** (Android 15, active Nov 2026); Official ended at 16.0 | [`zeelog/android_kernel_xiaomi_mido`](https://github.com/zeelog/android_kernel_xiaomi_mido) — **Linux 4.9.337** | **Closest architectural analogue to QK1505:** originally shipped Android 6.0 / Linux 3.18 / non-Treble A-only, yet runs Android 15 via 4.9.337 + eBPF backports + repurposed `/vendor` partition (`BOARD_VENDORIMAGE_PARTITION_SIZE`, `PRODUCT_FULL_TREBLE_OVERRIDE := true`). Also has [`zeelog/proprietary_vendor_xiaomi`](https://github.com/zeelog/proprietary_vendor_xiaomi) (`lineage-22.2`) and [`zeelog/device_mido_twrp`](https://github.com/zeelog/device_mido_twrp) (`android-12.1`). |
| **Xiaomi Mi A1 (`tissot`) + `msm8953-common`** | MSM8953 | Official LineageOS (discontinued after 20/21) | Official Wiki: **LineageOS 20** (Android 13); GitHub branches up to **LineageOS 21** (Android 14) | [`LineageOS/android_kernel_xiaomi_msm8953`](https://github.com/LineageOS/android_kernel_xiaomi_msm8953) — **Linux 3.18.71** (`lineage-15.1`), **4.9.188** (`16.0`–`17.1`), **4.9.227** (`lineage-21`) | Cleanest official LineageOS `msm8953-common` tree ([`android_device_xiaomi_msm8953-common`](https://github.com/LineageOS/android_device_xiaomi_msm8953-common), [`android_device_xiaomi_tissot`](https://github.com/LineageOS/android_device_xiaomi_tissot)). Clearly documents the 3.18 → 4.9 transition between `lineage-15.1` and `lineage-16.0`. |
| **Motorola Moto G7 Play (`channel`)** | SDM632 (MSM8953 family) | **Active Official LineageOS** (`hudson`: `channel userdebug lineage-22.2 W`) | **LineageOS 22.2** (Android 15) | [`LineageOS/android_kernel_motorola_sdm632`](https://github.com/LineageOS/android_kernel_motorola_sdm632) — **Linux 4.9.337** | Live, officially maintained LineageOS 22.2 reference for Linux 4.9.337 + eBPF backports + modern Android 15 HALs on the MSM8953/SDM632 lineage. |
| **Lenovo P2 (`kuntao`)** | MSM8953 | Official LineageOS (discontinued) | **LineageOS 18.1** (Android 11) | `LineageOS/android_kernel_lenovo_msm8953` — **Linux 3.18** | Demonstrates the practical upper ceiling for official LineageOS on a **source-built Linux 3.18** MSM8953 kernel. |
| **Motorola Moto G5 Plus (`potter`) & G5S Plus (`sanders`)** | MSM8953 | Official stopped early (`potter`: `15.1`; kernel: `18.1`); community ports exist | Unofficial **LineageOS 22.2** on `sanders` ([`MindThaApp/lineageos-22-sanders`](https://github.com/MindThaApp/lineageos-22-sanders)) | `LineageOS/android_kernel_motorola_msm8953` (up to `18.1`); community 4.9 forks | Secondary Motorola MSM8953 references; less cohesive than `mido` / `tissot`. |

*Primary sources verified via GitHub API:*
- [`LineageOS/lineage_wiki` — `tissot.yml`](https://github.com/LineageOS/lineage_wiki/blob/main/_data/devices/tissot.yml), [`mido.yml`](https://github.com/LineageOS/lineage_wiki/blob/main/_data/devices/mido.yml), [`kuntao.yml`](https://github.com/LineageOS/lineage_wiki/blob/main/_data/devices/kuntao.yml), [`channel.yml`](https://github.com/LineageOS/lineage_wiki/blob/main/_data/devices/channel.yml)
- [`LineageOS/hudson` — `lineage-build-targets`](https://github.com/LineageOS/hudson/blob/main/lineage-build-targets)
- [`LineageOS/charter` — `device-support-requirements.md`](https://github.com/LineageOS/charter/blob/main/device-support-requirements.md)

---

## 3. Realistic Kernel & LineageOS Version Matrix for MSM8953 / QK1505

Android's increasing reliance on **eBPF** (`bpf()` syscall, cgroup/socket maps, `NetBpfLoad`/`netd`), **Project Treble / VNDK**, and **SELinux enforcing** strictly bounds which LineageOS versions can run on each kernel baseline:

| Kernel Baseline | Realistic LineageOS Target | Android Version | Key Constraints & Feasibility for QK1505 |
| --- | --- | --- | --- |
| **Prebuilt stock Linux 3.18** (no kernel source) | **LineageOS 15.1** (max ~16.0 with hacks) | Android 8.1 (max ~9) | **Lowest-effort bring-up** (reuses stock kernel + `gbdb123`/stock blobs), but violates LineageOS Charter (*"Non-GKI devices MUST NOT ship a prebuilt kernel"*), forces `androidboot.selinux=permissive`, prevents USB configfs/eBPF/CVE fixes, and blocks Android 10+. |
| **Source-built Linux 3.18** (reconstructed CAF + QK1505 DTS/drivers) | **LineageOS 15.1 – 18.1** | Android 8.1 – 11 | Proven feasible by Lenovo `kuntao` (official 18.1 on 3.18). Blocked from Android 12+ (LineageOS 19.1+) because 3.18 lacks modern eBPF/cgroup/NetBpfLoad support. High effort for an already-EOL ceiling compared to porting directly to 4.9. |
| **Source-built Linux 4.9** (ported from `zeelog/android_kernel_xiaomi_mido` or `LineageOS/android_kernel_xiaomi_msm8953`) | **LineageOS 20 – 22.2** | Android 13 – 15 | **Practical modern ceiling for MSM8953.** Proven by `tissot` (20/21), `channel` (official 22.2 on 4.9.337), and `mido` (unofficial 22.2 on 4.9.337 with eBPF backports). Requires porting QK1505 board DTS, `ft8716` display/touch, camera, fingerprint, and audio drivers, plus establishing a `/vendor` partition strategy. Note: LineageOS 23+/Android 16+ is moving minimum eBPF/kernel baselines toward 5.10, making 21–22.2 the realistic endpoint for 4.9. |

---

## 4. Implications for Downstream Tickets (#6 and #8)

1. **For #6 (Build vs. Reuse & Target LineageOS Version):**
   - There is **no reusable modern QK1505 ROM, kernel, or vendor tree** to adopt wholesale.
   - Two realistic paths exist:
     - **Fast validation / MVP bring-up:** Finish **LineageOS 15.1** using the existing tree + prebuilt 3.18 kernel + Nougat/Oreo blobs to verify flashing, signing, and basic hardware on-device.
     - **Modern usable ROM:** Target **LineageOS 21 (Android 14) or 22.2 (Android 15)** by rebasing onto `zeelog/android_device_xiaomi_mido` + `zeelog/android_kernel_xiaomi_mido` (Linux 4.9.337) or `LineageOS/android_device_xiaomi_msm8953-common` (Linux 4.9.227), accepting the non-trivial kernel driver bring-up cost for QK1505 peripherals.
   - Targeting LineageOS 17.1–18.1 on a reconstructed 3.18 kernel is poor ROI compared to porting directly to 4.9.

2. **For #8 (Kernel, Vendor Blobs, and Partition Strategy):**
   - **Bootloader signing is a hard constraint:** Confirm `SIGN_BOOTIMG=1` / AVB/Qualcomm signing behavior documented in `lk2nd`, and evaluate whether `lk2nd` can be used as a secondary bootloader for development.
   - **Partition strategy:** Stock QK1505 has no `/vendor` partition. Any LineageOS 16.0+ / Treble target will need a strategy modelled on `mido` (repurposing a spare partition or resizing partitions for `/vendor`, or using vendor-in-system with `TARGET_COPY_OUT_VENDOR := system/vendor`).
   - **Vendor blobs:** Existing QK1505 blobs (`gbdb123` CM-14.1 / Android 7.1) are too old for Android 13–15 HALs; a modern 4.9 port will need a hybrid approach (generic MSM8953 blobs from `zeelog/proprietary_vendor_xiaomi` or `tissot` combined with QK1505-specific camera/sensor/audio configs and firmware).
