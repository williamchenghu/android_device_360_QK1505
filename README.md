# LineageOS 21 Device Tree — 360 N4S Snapdragon (`QK1505`)

Source-built, pure **LineageOS 21 (Android 14, Linux 4.9.337)** bring-up for the **360 N4S Snapdragon (`QK1505` / `1505-A02`)**, reviving a locked 2018 Android 6.0.1 device as a clean, low-maintenance **Wi-Fi-only spare device** with **no GApps, no microG, and zero GPT repartitioning**.

> **Default working branch**: `lineage-21.0` (active across all three QK1505 repositories).
> **Read-only legacy reference**: `lineage-15.1` (locked on GitHub — preserves original stock `prebuilt/kernel` / `dtb_48.dts` and `partitions`).

---

## Hardware & Target Profile

| Attribute | Specification |
| --- | --- |
| **Device** | 360 N4S Snapdragon (`QK1505`, MSM8953 QRD SKU3, `qcom,msm-id = <0x125 0>`, `qcom,board-id = <0x2000b 0>`) |
| **SoC / GPU** | Qualcomm Snapdragon 625 (`MSM8953`) / Adreno 506 |
| **Memory / Storage** | 4 GB RAM · 64 GB eMMC (`3.0 GiB` `/system`, `64 MiB` `/boot`, `64 MiB` `/recovery`, `~54.5 GiB` `/data`) |
| **Display & Touch** | 5.5" 1080×1920 IPS TDDI FocalTech `FT8716` (`qcom,mdss_dsi_ft8716_1080p_video`), PM8953 MPP4 PWM backlight (`bl_ctrl_pwm`) |
| **Battery / PMIC** | 5000 mAh Li-Po (`Coslight_JIADE_QK-394` / `ATL_NVT_QK-394`), `PM8953` + `PMI8950` (`qpnp-smbcharger` + `qpnp-fg`) |
| **Target OS** | Pure LineageOS 21 (`lineage_QK1505-ap2a-userdebug`), rootless, native Charging Control (80% cap + hardware bypass) |
| **Kept Subsystems** | Display/PWM/Touch (`ft8716` + PM8953 `pwm@bc00`), WCNSS Pronto Wi-Fi (2.4/5 GHz), SMD Pronto Bluetooth (A2DP), `cajon_codec` Audio (`tlmm 41` 5-pulse K-class speaker PA / `tlmm 128` MBHC strap), Charging/Fuel Gauge/Thermal; `venus` HW video decode/encode, 41/41 sensors (`BMI160`/`MMC3530KJ`/`LTR579`), Widevine/ClearKey DRM |
| **Disabled / Deferred** | Capacitive navigation keys (intentionally omitted in kernel patch `0001`); 3.5 mm wired headset (untested — no headphones on hand during M2A) |
| **Stripped Subsystems** | Cellular/RIL/IMS/CNE/DPM/IPA, Camera/Chromatix/FastCV, GPS/GNSS, Fingerprint, Dolby Atmos, Consumer IR, ANT+, FM Radio, `hardware/xiaomi` |

---

## Three-Repository Architecture & Host Topology

| Repository | Branch | Role |
| --- | --- | --- |
| [`williamchenghu/android_device_360_QK1505`](https://github.com/williamchenghu/android_device_360_QK1505) | `lineage-21.0` | Device tree (`device/360/QK1505`), `local_manifests/qk1505.xml`, Charging Control wiring, and `scripts/sign-avb1.sh` |
| [`williamchenghu/android_kernel_360_QK1505`](https://github.com/williamchenghu/android_kernel_360_QK1505) | `lineage-21.0` | Patch-stack Linux `4.9.337` kernel (`apply.sh` + `patches/0001..0016` over pinned `zeelog/android_kernel_xiaomi_mido@f530a4353` with tree-SHA verification & `PROVENANCE.md`) |
| [`williamchenghu/proprietary_vendor_360_QK1505`](https://github.com/williamchenghu/proprietary_vendor_360_QK1505) | `lineage-21.0` | Stripped Fairphone 3 Android 13 (`2024-08-05`) + CAF `LA.UM.9.6.2` + stock QK1505 `6.0.020` OEM-signed `a506_zap.*` blobs (`257` files, `79.02 MiB`) + `PROVENANCE.md` |

- **`[MBP]` Build Host**: Apple Silicon MacBook Pro running OrbStack `amd64` VM `lineage-build` (Ubuntu Jammy via Rosetta 2, `~/android/lineage`, `WITH_DEXPREOPT=false m -j8`, `ccache 50G`). **Human-operated only** — agents on Omarchy must **never** SSH into MBP; provide exact build commands for the human to run on MBP and relay the built images to Omarchy.
- **`[Omarchy]` Flashing & Dev Host**: Omarchy Linux laptop handling USB `adb` / `fastboot` / EDL `9008`, stock config pulls, AVB 1.0 signing (`boot.img` & `recovery.img`), hardware smoke/soak verification, and GitHub PRs.

---

## Hard Safety Locks

1. **Permanent `lk2nd 23.1` boot-slot discipline**: `lk2nd 23.1` stays permanently at `/boot` offset `0..512 KiB`. Android `boot.img` is capped at **`63.5 MiB`** (`66584576` bytes) and flashed **exclusively via `lk2nd` fastboot** (`fastboot flash boot`). **Always check `fastboot getvar product` returns `lk2nd-msm8953` before flashing `boot`!** Never flash `/boot` from stock Yulong ABOOT (`product: MSM8953`, `version:REFRESH`), and never flash an unmodified raw-boot `adb sideload` zip.
2. **Touchscreen flash protection**: `FTS_AUTO_UPGRADE_EN 0` and `FTS_GESTURE_EN 0` remain enforced in `drivers/input/touchscreen/focaltech_touch/focaltech_config.h` so incompatible firmware can never overwrite QK1505's FT8716 touch IC.
3. **AVB 1.0 `dt_size=0` header contract**: Stock locked `V3.0.020` `aboot` rejects any non-zero `dt_size` and requires DER `BootSignature` signed with the public AOSP test keypair (`verity.pk8` / `verity.x509.pem`, no `NULL` AlgorithmIdentifier parameter). Use `scripts/sign-avb1.sh` (`-t /boot` or `-t /recovery`) before flashing.
4. **No GPT repartitioning**: `/vendor` is folded into `/system/vendor` (`TARGET_COPY_OUT_VENDOR := system/vendor`) inside QK1505's stock `3.0 GiB` `/system` partition; `/data` uses `ext4` (`barrier=1`).
5. **Never read `/sys/kernel/debug/gpio`**: On this Linux 4.9 kernel, reading `/sys/kernel/debug/gpio` triggers an instant kernel panic and reboot.
6. **Read-only legacy reference**: `lineage-15.1` is locked read-only and never modified.

---

## Working with the Device (Commands & Expected Behavior)

All `adb` / `fastboot` commands run on **`[Omarchy]`** (USB-cabled to the phone).

| Command | Where to run | Expected Behavior |
| --- | --- | --- |
| `adb reboot bootloader` *(or `adb reboot lk2nd`)* | Booted Android or Lineage Recovery | **Hands-free entry into `lk2nd 23.1` fastboot** (kernel patch `0016` writes `PON_SOFT_RB_SPARE=0x02` for `lk2nd` and normal boot magic `0x77665501` to IMEM so stock Yulong ABOOT skips stock fastboot and chainloads `lk2nd`). |
| `adb reboot aboot` | Booted Android or Lineage Recovery | Explicit escape hatch into stock Yulong ABOOT fastboot (`product: MSM8953`, `version:REFRESH`). **Warning:** stock ABOOT rejects `fastboot reboot` and `fastboot continue` (`unknown command`) — exit by long-pressing Power, and **never** run `fastboot flash boot` there. |
| `adb reboot recovery` | Booted Android | Reboots into LineageOS Recovery. |
| `fastboot getvar product` | Fastboot | **Mandatory pre-flash check.** Must return `product: lk2nd-msm8953` (and `lk2nd:version:23.1` in `fastboot getvar all`). If it returns `MSM8953`, stop — you are in stock ABOOT, not `lk2nd`. |
| `fastboot flash boot <boot-signed.img>` | `lk2nd` fastboot | Writes `<boot-signed.img>` at `/boot+512 KiB`, preserving `lk2nd 23.1` at `/boot+0`. Image must be `< 63.5 MiB`, `dt_size=0`, AVB1-signed (`-t /boot`). |
| `fastboot flash recovery <recovery-signed.img>` | `lk2nd` fastboot | Flashes AVB1-signed (`-t /recovery`) Lineage Recovery to `/recovery`. |
| `fastboot flash system <system.img>` | `lk2nd` fastboot | Flashes sparse `system.img` (`< 3.0 GiB`, includes folded `/system/vendor`). |
| `fastboot boot <img-signed.img>` | `lk2nd` fastboot | Ephemeral one-shot boot from RAM without modifying flash. |
| `fastboot reboot` | `lk2nd` fastboot | Cleanly scrubs `PON_SOFT_RB_SPARE` and reboots into LineageOS 21 (~21 s to `sys.boot_completed=1`). |
| `fastboot oem ramoops console` | `lk2nd` fastboot | Dumps persistent `ramoops@bfe80000` (`512 KiB`, patch `0010`) kernel console log from the previous boot/crash. |
| **Physical button fallback** | Power-on / `lk2nd` splash | Hold **Volume Down** at `lk2nd` splash → `lk2nd` fastboot; hold **Volume Up** → Lineage Recovery; DIY EDL cable → Qualcomm `05c6:9008` rescue mode. |

---

## Roadmap & Progress

### Phase 0 — Porting Blueprint & Hardware Safety Gate (Completed ✅)

- **Planning Map**: [LineageOS porting blueprint for 360 N4S (QK1505)](https://github.com/williamchenghu/android_device_360_QK1505/issues/1) — **All 13 planning, research, and hardware-verification tickets closed**.
  - Verified DIY EDL `05c6:9008` cable, MSM8953 Firehose programmer, 44-file SHA-256-verified EDL safety backup, AVB 1.0 `GREEN` boot signing, and reversible `lk2nd 23.1` chainload on physical `1505-A02` ([issue #10](https://github.com/williamchenghu/android_device_360_QK1505/issues/10)).
  - Provisioned and verified `lineage-build` OrbStack `amd64` VM with shallow `lineage-21.0` sync ([issue #12](https://github.com/williamchenghu/android_device_360_QK1505/issues/12)).
- **Synthesized Specification**: [Spec: Pure LineageOS 21 (Android 14) bring-up for 360 N4S Snapdragon (QK1505)](https://github.com/williamchenghu/android_device_360_QK1505/issues/15).

### Active Execution Roadmap (Waves 0–5)

Tracked on [Execution Map: LineageOS 21 (Android 14) bring-up for 360 N4S (QK1505)](https://github.com/williamchenghu/android_device_360_QK1505/issues/16):

| Wave | Status | Host | Priority | Milestone / Ticket | Notes |
| --- | --- | --- | --- | --- | --- |
| **Wave 0** | ✅ Done | `[Omarchy]` | `P0` | [[Omarchy] Capture live stock V3.0.020 board configs via adb pull](https://github.com/williamchenghu/android_device_360_QK1505/issues/17) | Live stock configs pulled, verified, and archived on Omarchy |
| **Wave 0** | ✅ Done | `[MBP]` | `P0` | [[MBP] Fork zeelog/mido Linux 4.9.337 kernel and port QK1505 DTS + defconfig](https://github.com/williamchenghu/android_device_360_QK1505/issues/18) | `Image.gz-dtb` (`12 MiB`, `dt_size=0`) compiled & pushed (`4035f7417`) |
| **Wave 0** | ✅ Done | `[MBP]` | `P0` | [[MBP] Rebase device/360/QK1505 (lineage-21.0), Charging Control, and AVB1 signing script](https://github.com/williamchenghu/android_device_360_QK1505/issues/19) | `lunch lineage_QK1505-ap2a-userdebug` & `sign-avb1.sh` verified (`430db32`) |
| **Wave 0** | ✅ Done | `[MBP]` | `P1` | [[MBP] Curate stripped Fairphone 3 Android 13 vendor repo and PROVENANCE.md](https://github.com/williamchenghu/android_device_360_QK1505/issues/20) | `257` files (`79.02 MiB`), `0` broken `DT_NEEDED`, pushed (`e6cba6d`) |
| **Wave 1** | ✅ Done | `[MBP + Omarchy]` | `P0` | [[MBP + Omarchy] Milestone 1: Build, ephemeral-boot, and sign/flash Linux 4.9.337 + Lineage Recovery](https://github.com/williamchenghu/android_device_360_QK1505/issues/21) | Verified Lineage Recovery (`v24`/`v25`, 11.3 h overnight soak, 0 faults) |
| **Wave 1** | ✅ Done | `[Omarchy]` | `P0` | [[Omarchy] Integrate captured V3.0.020 board configs into device/360/QK1505](https://github.com/williamchenghu/android_device_360_QK1505/issues/22) | Stock `mixer_paths_mtp.xml`, `WCNSS_*`, `sensor_def_qcomdev.conf`, `thermal-engine.conf`, `power_profile.xml` landed |
| **Wave 2** | ✅ Done | `[MBP + Omarchy]` | `P0` | [[MBP + Omarchy] Milestone 2A: Build and bring up LineageOS 21 (Permissive, unencrypted ext4)](https://github.com/williamchenghu/android_device_360_QK1505/issues/23) | Closed — clean boot/reboot, display/PWM/touch, Wi-Fi, BT A2DP, loudspeaker, battery/thermals, `venus`, 41/41 sensors, DRM verified; SELinux audit captured (49 non-`odrefresh` denials) |
| **Wave 3** | ⏭️ Next *(unblocked)* | `[MBP + Omarchy]` | `P1` | [[MBP + Omarchy] Milestone 2B: Tighten SELinux to Enforcing and evaluate ext4 FBE](https://github.com/williamchenghu/android_device_360_QK1505/issues/24) | Fold captured `avc: denied` audit into Enforcing; evaluate `aes-256-xts` FBE with software Keymaster/Gatekeeper |
| **Wave 4** | ⏳ Pending | `[Omarchy]` | `P1` | [[Omarchy] Run Post-Boot Smoke-Test Matrix and 24-Hour Soak Gate](https://github.com/williamchenghu/android_device_360_QK1505/issues/25) | Quantitative 6-subsystem interactive smoke matrix + 24 h hybrid soak (`≤ 1.5%/hr` overnight Doze drain) |
| **Wave 5** | ⏳ Pending | `[Omarchy]` | `P2` | [[Omarchy] Provision Pure FOSS Spare-Device Stack, SeedVault Backup, and Recovery Hygiene](https://github.com/williamchenghu/android_device_360_QK1505/issues/26) | F-Droid/Droid-ify + Obtainium + Cromite/Fennec, 80% Charging Control, SeedVault backup & recovery checklist |

### Stop-Losses & Fallbacks

- **Milestone 1 (`ft8716` touch)**: After 1 focused debug session (~2–3 rebuilds) on `zeelog`'s `focaltech_touch`, swap in `LineageOS/android_kernel_xiaomi_msm8953` `ft8716/` + MDSS commit `91d36610`. If both fail, call **No-Go**.
- **Milestone 2A (Wi-Fi / Android 14 limits)**: Hard **No-Go** if WCNSS Wi-Fi requires reverse-engineering closed drivers; single-step **`lineage-21.0 → lineage-20.0`** fallback if Linux 4.9 + hardware work cleanly but `/system` size or Android 14 eBPF/framework limits block.
- **Charging Control & FBE**: Non-blocking fallbacks (`battery_charging_enabled` → `charging_enabled` → external smart plug; `ext4` FBE → explicit revert to unencrypted `ext4`).

---

## Quick Start

> **New here?** Follow [docs/BUILD-TO-FLASH.md](docs/BUILD-TO-FLASH.md) — the end-to-end guide from empty machine to flashed phone: host setup → `repo sync` → kernel expansion (`bootstrap.sh`) → build → artifact relay → AVB 1.0 signing → flashing → smoke test, with per-phase checkpoints. The steps below are the two most-used excerpts.

### 1. Sync & build on `lineage-build` (`[MBP]`)

```bash
cd ~/android/lineage
source build/envsetup.sh
device/360/QK1505/scripts/bootstrap.sh          # re-run after every repo sync / kernel pull
lunch lineage_QK1505-ap2a-userdebug
WITH_DEXPREOPT=false m -j8 bootimage            # or: bootimage systemimage recoveryimage
```

### 2. Sign & flash via `lk2nd 23.1` (`[Omarchy]`)

```bash
# Sign boot.img (-t /boot) or recovery.img (-t /recovery) with AVB 1.0
./scripts/sign-avb1.sh -t /boot -k ~/qk1505-builds/certs/verity.pk8 \
  -c ~/qk1505-builds/certs/verity.x509.pem \
  ~/Downloads/boot.img ~/Downloads/boot-signed.img

# Enter lk2nd fastboot hands-free (requires kernel patch 0016+)
adb reboot bootloader
fastboot getvar product                         # MUST print: product: lk2nd-msm8953
fastboot flash boot ~/Downloads/boot-signed.img
fastboot reboot
```

---

## Ways of Working (Git & Pull Requests)

All three QK1505 repositories follow a strict **PR-only, linear-history workflow** enforced via GitHub branch protection:

- **Default branch**: `lineage-21.0`.
- **Never commit or push directly to `lineage-21.0`**. Direct pushes are blocked by branch protection.
- **Always work on a short-lived feature branch** (`feat/...`, `fix/...`, `chore/...`, `docs/...`) branched from `origin/lineage-21.0`, push it, and open a Pull Request targeting `lineage-21.0`.
- **Squash-merge & delete**: Pull requests are **squash-merged only** and the feature branch is automatically deleted on merge (`gh pr merge --squash --delete-branch`).
- **Never touch `lineage-15.1`**: Locked read-only as the legacy hardware reference.
