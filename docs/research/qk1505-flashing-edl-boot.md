# QK1505 (`1505-A02`) Flashing, EDL 9008 Entry, and Bootloader / Signed-Boot Bypass Path

> **Ticket:** [williamchenghu/android_device_360_QK1505#9](https://github.com/williamchenghu/android_device_360_QK1505/issues/9)  
> **Parent Map:** [#1 — LineageOS porting blueprint for 360 N4S (QK1505)](https://github.com/williamchenghu/android_device_360_QK1505/issues/1)  
> **Unblocks:** [#6 — Choose build vs. reuse strategy and target LineageOS version](https://github.com/williamchenghu/android_device_360_QK1505/issues/6), [#8 — Define kernel, vendor blobs, and partition strategy](https://github.com/williamchenghu/android_device_360_QK1505/issues/8)

---

## Executive Summary

1. **No bootloader unlock exists for `1505-A02`, and stock `version:REFRESH` fastboot is YGDP-only.** Binary inspection of 360's sibling Yulong/QiKU LK (`emmc_appsboot.mbn`) proves that `version:REFRESH` + `yl_udiskname:userdata` is Yulong's proprietary YGDP/QGDP download mode (`qk_common/base/qiku_wraps.c`: `TOOL=YGDP`, `StartDownMode`, `downmode-verify`, `flash-pkt:`). Standard AOSP fastboot unlock/reboot/continue commands are stripped; only `oem product/hardver/subhardver/param` are registered. Standard `fastboot flash` cannot be used to install custom images.
2. **Locked `1505-A02` boots custom code via AVB 1.0 self-signed images (`SIGN_BOOTIMG=1`, YELLOW state).** Qualcomm's CAF LK (`platform/msm_shared/boot_verifier.c`, verified verbatim in `msm8916-mainline/lk2nd` and confirmed present in 360's `emmc_appsboot.mbn`) crashes (`ASSERT(0)`) on unsigned boot/recovery images when locked, but when OEM keystore verification fails it falls back to verifying the RSA-2048 SHA-256 `BootSignature` against the **X.509 certificate embedded inside the image itself**, transitioning to **YELLOW** state and booting. `lk2nd`'s `SIGN_BOOTIMG=1` appends this AVB 1.0 signature using AOSP 13 test keys (`verity.pk8` / `verity.x509.pem`) via `bootsignature.py` + `SEANDROIDENFORCE`.
3. **All initial custom flashing goes through Qualcomm EDL (`05c6:9008`), and `lk2nd` unlocks fastboot afterward.** Historically, the 360 N4S Snapdragon community never unlocked or replaced `aboot`; they entered EDL `9008` and flashed TWRP `recovery.img` via QFIL (`prog_emmc_firehose_8953_ddr.mbn` + `rawprogram0.xml`). For LineageOS bring-up, flashing AVB1-signed `lk2nd` once via EDL to `boot` (`edl w boot lk2nd.img`) gives us full unlocked standard Fastboot (`fastboot boot`, `fastboot flash boot` auto-offset at `+512 KiB`, `fastboot flash recovery/system`, `fastboot oem reboot-edl`, `ramoops`), while **direct AVB1 signing** of `boot.img` (`-t /boot`) and `recovery.img` (`-t /recovery`) supports standalone Android/TWRP OTA flashing without overwriting `lk2nd`.
4. **Two critical physical-device (HITL) unknowns must be verified before committing to a ROM build strategy:**
   - **EDL `9008` entry on stock `V3.0.020` (`6.0.020.P0.180810`):** Early builds (`<= V2.0.042`) allowed `adb reboot edl`, which `V3.0.020` blocks. Candidate entry paths on `V3.0.020` in order of invasiveness: (a) `Power off + Vol Down + USB`, (b) `*20121220#` Engineering Mode -> USB `9001` Diag -> `qc_diag.py download` (`DIAG_DLOAD_F = 0x3a`), (c) local OTA downgrade to `<= V2.0.042`, (d) EDL deep-flash USB cable (`D+` shorted to `GND`), (e) motherboard EDL test points.
   - **Firehose `PK_HASH` & `V3.0.020` YELLOW-state check:** `1505-A02` reports `secure:yes`, so PBL in 9008 mode enforces Firehose MBN certificate verification. `bkerler/Loaders` has generic/factory MSM8953 loaders (`000460e100000000_*`, including a 350 KB `b77e94657e8ad917` loader), but no explicit `1505`/`yulong` MSM8953 loader — meaning we must run a read-only Sahara handshake to see the device's fused `HWID`/`PK_HASH` (or unpack a stock `1505-A02` `.cpb` to extract its 360-signed `prog_emmc_firehose_8953_ddr.mbn`), and confirm `V3.0.020` LK still allows AVB1 YELLOW boot.

---

## 1. Signed Boot (`SIGN_BOOTIMG=1`), CAF LK AVB 1.0, and `lk2nd` Chainloading

### 1.1 `msm8916-mainline/lk2nd` Support for `360-qk1505-a02`

In June 2026, contributor `Tikily` added `360-qk1505-a02` to `msm8916-mainline/lk2nd` in [PR #716](https://github.com/msm8916-mainline/lk2nd/pull/716) / [commit `f494c016`](https://github.com/msm8916-mainline/lk2nd/commit/f494c016bca1352637870fb2715d5e2157e0d4a4), merged by Nikita Travkin (`TravMurav`). The device node in [`lk2nd/device/dts/msm8953/msm8953-qrd-sku3.dts`](https://github.com/msm8916-mainline/lk2nd/blob/f494c016bca1352637870fb2715d5e2157e0d4a4/lk2nd/device/dts/msm8953/msm8953-qrd-sku3.dts) explicitly states:

```dts
	360-qk1505-a02 {
		model = "360 N4s Snapdragon";
		compatible = "360,qk1505";

		/*
		 * Warning: Bootloader is locked and cannot be unlocked.
		 * This device requires signed boot images (SIGN_BOOTIMG=1) for booting.
		 */

		lk2nd,dtb-files = "msm8953-360-qk1505";
		lk2nd,match-panel;

		panel {
			compatible = "360,qk1505-panel", "lk2nd,panel";

			qcom,mdss_dsi_ft8716_1080p_video{
				compatible = "360,ft8716";
			};
		};
	};
```

The matching entry in [`Documentation/devices.md`](https://github.com/msm8916-mainline/lk2nd/blob/f494c016bca1352637870fb2715d5e2157e0d4a4/Documentation/devices.md) flags it as quirky and references those DTS comments. Note the contrast with [`lk2nd/device/dts/msm8953/msm8953-oppo-r9s.dts`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/device/dts/msm8953/msm8953-oppo-r9s.dts), which explicitly notes *"Generic AVB signatures via SIGN_BOOTIMG do not work!"* — whereas `360-qk1505-a02` specifically prescribes `SIGN_BOOTIMG=1`.

### 1.2 Exact Cryptographic Mechanism of `SIGN_BOOTIMG=1`

`SIGN_BOOTIMG` was added in [PR #381](https://github.com/msm8916-mainline/lk2nd/pull/381) / [commit `e29488c1`](https://github.com/msm8916-mainline/lk2nd/commit/e29488c12dbc1747dd86af7198bbb017de2a5a43). Inspecting [`lk2nd/project/lk2nd.mk`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/project/lk2nd.mk), [`lk2nd/device/2nd/rules.mk`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/device/2nd/rules.mk), [`lk2nd/scripts/bootsignature.py`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/scripts/bootsignature.py), [`lk2nd/certs/README.md`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/certs/README.md), and [`Documentation/building.md`](https://github.com/msm8916-mainline/lk2nd/blob/main/Documentation/building.md) shows the exact pipeline:

1. **Format:** **Android Verified Boot 1.0 (AVB1)** (`BootSignature` ASN.1 DER structure appended immediately after the page-aligned Android `boot.img`), **NOT** Qualcomm MBN/ELF signing and **NOT** AVB 2.0 (`vbmeta`).
2. **Default keys:** AOSP Android 13 test verity keypair checked into `lk2nd/certs/`:
   - `BOOTIMG_CERT ?= lk2nd/certs/verity.x509.pem` (X.509 PEM certificate from AOSP `build/target/product/security/verity.x509.pem`)
   - `BOOTIMG_KEY ?= lk2nd/certs/verity.pk8` (PKCS#8 RSA-2048 private key from AOSP `build/target/product/security/verity.pk8`)
3. **Signing command (`lk2nd/device/2nd/rules.mk`):**
   ```make
   lk2nd/scripts/bootsignature.py \
       -s -t "/boot" \
       -c "$(BOOTIMG_CERT)" -k "$(BOOTIMG_KEY)" \
       -i $@ -o $@.signed
   mv $@.signed $@
   echo -n SEANDROIDENFORCE >> $@
   ```
4. **ASN.1 structure & hash (`lk2nd/scripts/bootsignature.py`, originally from `bkerler/android_universal`):**
   - Computes `signable_size` = page-aligned `header + kernel + ramdisk + second + dt`.
   - Constructs `AuthenticatedAttributes ::= SEQUENCE { target PrintableString ("/boot"), length INTEGER (signable_size) }`.
   - Computes `SHA-256(image[0:signable_size] || DER(AuthenticatedAttributes))` and signs with RSA PKCS#1 v1.5 (`sha256WithRSAEncryption`).
   - Appends `BootSignature ::= SEQUENCE { formatVersion (1), certificate (X.509), algorithmIdentifier, authenticatedAttributes, signature }`.

> **Critical target-name requirement:** For a recovery image flashed to `/recovery` on a non-A/B device, `bootsignature.py` **must** be invoked with `-t "/recovery"`, NOT `-t "/boot"` (verified below in CAF LK `aboot.c`).

### 1.3 Why Stock Locked CAF LK (`secure:yes`) Accepts Test-Key-Signed Images (AVB1 YELLOW State)

Tracing Qualcomm's CAF LK (`lk.lnx.1.0.r54-rel`) source code inside `msm8916-mainline/lk2nd` ([`app/aboot/aboot.c`](https://github.com/msm8916-mainline/lk2nd/blob/main/app/aboot/aboot.c) and [`platform/msm_shared/boot_verifier.c`](https://github.com/msm8916-mainline/lk2nd/blob/main/platform/msm_shared/boot_verifier.c)) explains the exact mechanism:

1. In `verify_signed_bootimg()` (`aboot.c:1388-1486`), when `VERIFIED_BOOT=1` and the device is locked (`device.is_unlocked == 0`), LK invokes `boot_verify_image(addr, size, boot_into_recovery ? "/recovery" : "/boot", &bootstate)`.
2. In `boot_verify_image()` (`boot_verifier.c:716-766`):
   - It reads the DER sequence starting at `img_addr + img_size` via `read_der_message_length()`.
   - **If the image is unsigned** (no `0x30` ASN.1 DER sequence at `img_addr + img_size`), `sig_len == 0` triggers `ASSERT(0)` — **an immediate hard crash/halt**.
   - If the `target` string (`"/boot"` or `"/recovery"`) or `len` mismatches, verification fails (`RED`).
3. In `verify_image_with_sig()` (`boot_verifier.c:235-343`):
   - First, LK verifies the RSA-SHA256 signature against the baked-in `oem_keystore`. On match -> `BOOTIMG_KEYSTORE_VERIFICATION_PASS` -> **GREEN** state (as seen on our stock `1505-A02`: `ro.boot.verifiedbootstate=green`).
   - **If `oem_keystore` verification fails**, CAF LK logs `"Verification with oem keystore failed. Use embedded certificate for verification"`, extracts the RSA public key directly from `sig->certificate` (`X509_get_pubkey(sig->certificate)`), and verifies the signature against that **embedded self-signed certificate**.
   - On match -> `BOOTIMG_EMBEDDED_CERT_VERIFICATION_PASS` -> state transitions `GREEN -> YELLOW` (`boot_verifier.c:775-777`).
   - In **YELLOW** state (`aboot.c:1473-1482`), CAF LK displays a 5-second warning (*"Your device has loaded a different operating system"*) and **proceeds to boot the image despite the locked bootloader**.
   - Only if the signature fails against the embedded cert does LK enter **RED** state (`shutdown_device()` under `ENABLE_VB_ATTEST`).
4. **Verification against 360's own binary LK:** String inspection of an unpacked 360OS V3.0 `emmc_appsboot.mbn` ([`siaaattt/360_qk1607_3.0-039-cpb-`](https://github.com/siaaattt/360_qk1607_3.0-039-cpb-/blob/master/emmc_appsboot.mbn)) confirms 360 compiles standard CAF `platform/msm_shared/boot_verifier.c` **including** the embedded-certificate path (`"RSA is null from the embedded certificate"`, `"boot_verifier: verification failure due to target name mismatch"`, `"boot_verifier: Error while reading signature length."`).
5. **Side effect to note:** Under `send_rot_command()` (`boot_verifier.c:690-709`), booting a non-`GREEN` image on a `secure:yes` device may instruct QSEE/TZ to set `HLOS_IMG_TAMPER_FUSE` if TZ supports it. This is a status/attestation flag and does not prevent restoring stock firmware later.
6. **HITL caveat for `V3.0.020` (`1.01.001.P0.180810`):** While `lk2nd` commit `f494c016` confirms `SIGN_BOOTIMG=1` works on `360-qk1505-a02`, we must verify on-device (or by inspecting the EDL-dumped `aboot` of our `V3.0.020` unit) that 360 did not disable YELLOW-state boot in the final August 2018 `V3.0.020` update.

### 1.4 Flashing `lk2nd` and Chainloading Android / LineageOS

- **How `lk2nd` is flashed onto `360-qk1505-a02`:** Because stock `version:REFRESH` fastboot rejects standard `fastboot flash`, `lk2nd` must be flashed via Qualcomm EDL as documented in [`lk2nd/README.md`](https://github.com/msm8916-mainline/lk2nd/blob/main/README.md) and [`msm8953-oppo-r9s.dts`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/device/dts/msm8953/msm8953-oppo-r9s.dts):
  ```bash
  make TOOLCHAIN_PREFIX=arm-none-eabi- SIGN_BOOTIMG=1 lk2nd-msm8953
  edl w boot build-lk2nd-msm8953/lk2nd.img
  ```
- **Can `lk2nd` chainload Android / LineageOS?** **Yes.** Verified directly in `lk2nd` source:
  - [`lk2nd/device/2nd/partition.c`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/device/2nd/partition.c) & [`lk2nd/project/lk2nd.mk`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/project/lk2nd.mk): `lk2nd` splits the physical `boot` partition into a virtual `lk2nd` partition (`[0, 512 KiB)`) and a shifted `boot` partition (`[512 KiB, end)`). On `QK1505`, `BOARD_BOOTIMAGE_PARTITION_SIZE` is `0x04000000` (64 MiB), leaving **63.5 MiB** for the Android `boot.img`.
  - [`lk2nd/boot/boot.c`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/boot/boot.c) & [`Documentation/boot.md`](https://github.com/msm8916-mainline/lk2nd/blob/main/Documentation/boot.md): On boot, `lk2nd` scans for `/extlinux/extlinux.conf`; when none is found, it logs `"Reverting to android boot"` and calls CAF `boot_linux_from_mmc()` on the `+512 KiB` `boot` partition (or `recovery` when holding **Vol Up**).
  - [`app/aboot/aboot.c:1086-1225`](https://github.com/msm8916-mainline/lk2nd/blob/main/app/aboot/aboot.c) & [`lk2nd/device/device.c:202-217`](https://github.com/msm8916-mainline/lk2nd/blob/main/lk2nd/device/device.c): Because `lk2nd` checks `strstr(cmdline, "androidboot")` (`BOOT_ANDROID`), `lk2nd_device_update_cmdline()` concatenates the Android `boot.img`'s cmdline with the full primary-bootloader cmdline (`lk2nd_dev.cmdline`), preserving `mdss_mdp.panel=...`, `androidboot.serialno=...`, `androidboot.baseband=...`, etc.
  - **Development advantages of `lk2nd`:** Holding **Vol Down** after stock LK hands off enters a full **unlocked standard AOSP/CAF Fastboot** supporting `fastboot boot boot.img` (RAM boot without flashing!), `fastboot flash boot` (auto-writes at `+512 KiB`), `fastboot flash recovery/system`, `fastboot flash lk2nd`, `fastboot oem reboot-edl`, `fastboot oem log`, `fastboot oem dtb`, and `lk2nd.pass-ramoops` for kernel panic debugging ([`Documentation/fastboot.md`](https://github.com/msm8916-mainline/lk2nd/blob/main/Documentation/fastboot.md)).
  - **Production / OTA caveat:** Any installer running *inside* Android or TWRP (e.g., a LineageOS flashable ZIP or Magisk) writing directly to `/dev/block/bootdevice/by-name/boot` writes at physical offset `0` and **will overwrite `lk2nd`**. Therefore:
    - Use **`lk2nd` (signed with `SIGN_BOOTIMG=1`)** during kernel/ROM bring-up for instant USB `fastboot boot` and `ramoops` debugging.
    - Integrate **direct AVB1 signing** (`bootsignature.py` or AOSP `boot_signer` in `mkbootimg.mk`, with `-t /boot` for `boot.img` and `-t /recovery` for `recovery.img`) for standalone LineageOS/TWRP builds so stock locked LK boots them directly in YELLOW state even if `lk2nd` is not installed.

---

## 2. EDL (`05c6:9008`) Entry, `version:REFRESH` Fastboot, Firehose Loader, and Host Tooling

### 2.1 Why Stock `version:REFRESH` Fastboot Cannot Flash Custom Images

Binary string extraction from 360OS V3.0's `emmc_appsboot.mbn` ([`siaaattt/360_qk1607_3.0-039-cpb-/emmc_appsboot.mbn`](https://github.com/siaaattt/360_qk1607_3.0-039-cpb-/blob/master/emmc_appsboot.mbn), offsets `0x6effa`–`0x6f230`) reveals the exact Yulong/Coolpad/360 fastboot implementation in `qk_common/base/qiku_wraps.c`:

- Fastboot variables `version:REFRESH` and `yl_udiskname:userdata` belong to Yulong's proprietary **YGDP / QGDP download protocol** (`TOOL=YGDP`, `MODE=DOWN`, `StartDownMode`, `downmode-verify`, `auth_code = %s`, `StartDownload`, `flash-pkt:`, `StopDownload`, `getvar:emmcid`, `getvar:cpuid`, `get-fuse`).
- The only OEM commands registered in `qiku_wraps.c` are `product`, `hardver`, `subhardver`, and `param` — matching our physical `1505-A02`'s `fastboot oem help` output identically.
- Entry into this mode on 360 Qualcomm phones is **Power off -> hold Vol Up (+) -> plug USB -> press Vol Up again to confirm** (or `adb reboot bootloader`) ([`360rom/doc/srcmd/b.md`](https://github.com/360rom/doc/blob/main/srcmd/b.md)).
- Because standard `fastboot oem unlock`, `fastboot flashing unlock`, `fastboot reboot`, `fastboot continue`, and unauthenticated `fastboot flash` are absent or locked behind YGDP's `downmode-verify` auth handshake, **stock fastboot is strictly for YGDP/QGDP `.cpb` flashing** (and official 360 QGDP auth servers are defunct, requiring cracked/offline QGDP builds on Windows to use `.cpb` fastboot mode).

### 2.2 Entering Qualcomm EDL (`05c6:9008`) on `1505-A02` (`QK1505`)

Primary-source documentation from [`360rom/doc/srcmd/twrp.md`](https://github.com/360rom/doc/blob/main/srcmd/twrp.md), [`360rom/doc/srcmd/b.md`](https://github.com/360rom/doc/blob/main/srcmd/b.md), and [`bkerler/edl`](https://github.com/bkerler/edl/blob/master/edlclient/Tools/qc_diag.py) identifies six distinct EDL entry methods, ranked from least to most invasive:

| Priority | Method | Details & Primary Source | Status on Our `1505-A02` (`V3.0.020`) |
| --- | --- | --- | --- |
| **1** | **Power off + Vol Down ONLY + USB** | Documented for sibling 360 MSM89xx (N6 Lite) in [`360rom/doc/srcmd/twrp.md`](https://github.com/360rom/doc/blob/main/srcmd/twrp.md) (distinct from `Vol Up + USB` = Fastboot, and `Vol Up + Vol Down + USB` = off-mode charging `2c73:6803`). | **Untested (HITL)** — 10-second zero-risk test. |
| **2** | **Dialer `*20121220#` -> USB `9001` Diag -> `qc_diag.py download`** | [`360rom/doc/srcmd/b.md`](https://github.com/360rom/doc/blob/main/srcmd/b.md): Dial `*20121220#` -> `通信类设置 -> 其他信息 -> USB切换 -> 切换到测试场景` (password: `YYYYMMDD` + last 4 digits of IMEI) -> enable USB debugging & select Test Mode -> exposes Qualcomm `9001` Diag port. Then [`bkerler/edl/edlclient/Tools/qc_diag.py`](https://github.com/bkerler/edl/blob/master/edlclient/Tools/qc_diag.py) (`DIAG_DLOAD_F = 0x3a`, `download` subcommand) sends the Diag-to-EDL switch command. | **Untested (HITL)** — purely software, zero disassembly; worth testing if Vol Down fails. |
| **3** | **Local OTA downgrade to `<= V2.0.042` -> `adb reboot edl`** | [`360rom/doc/srcmd/twrp.md`](https://github.com/360rom/doc/blob/main/srcmd/twrp.md) (Step 1 & 5 for `N4S骁龙版`): Downgrade 360OS via Settings -> System Update -> Local Update to `< V042`, where `adb reboot edl` reboots straight to `05c6:9008` (blinking LED). | **Confirmed blocked on `V3.0.020`** (`adb reboot edl` ignored); requires acquiring an early `< V042` OTA zip and verifying stock recovery permits downgrade. |
| **4** | **Deep-Flash EDL USB Cable (`D+` shorted to `GND`)** | Standard Qualcomm MSM8953 SBL deep-flash cable (green `D+` wire shorted to black `GND` via switch while plugging USB and holding Power 5–8s; release switch as soon as `05c6:9008` enumerates). | **Untested (HITL)** — cheap/DIY non-invasive hardware path; works unless 360 stripped SBL `D+/GND` detection in `V3.0.020` `sbl1`. |
| **5** | **Motherboard EDL Test Points (Shorting Pins)** | Open back cover, **disconnect battery flex**, short the two PCB EDL test points with metal tweezers while plugging USB until `05c6:9008` enumerates, then remove tweezers. | **Guaranteed hardware fallback** — enforced in immutable Qualcomm PBL ROM; cannot be blocked by software. |
| **—** | ~~`adb reboot edl` on `V3.0.020` / `Vol Up + Vol Down + USB`~~ | Already tested on physical unit during Ticket #2: `adb reboot edl` reboots to Android; `Vol Up + Vol Down + USB` enters off-mode charging (`2c73:6803`). | **Ruled out on `V3.0.020`.** |

> **Hardware button reference for `1505-A02` ([`360rom/doc`](https://github.com/360rom/doc/blob/main/srcmd/c.md)):**
> - **Fastboot (`version:REFRESH`):** Power off -> hold `Vol Up` -> plug USB -> press `Vol Up` to confirm.
> - **Recovery / TWRP:** Unplug USB -> hold `Power + Vol Up + Vol Down` -> release `Power` at 360 logo -> keep holding `Vol Up + Vol Down` until Recovery appears.
> - **Engineering / Test menus (dialer):** `*20121220#` (Engineering Mode), `*#9527*#` (Hardware Test Mode).

### 2.3 Firehose Programmer (`prog_emmc_firehose_8953_ddr.mbn`) & Secure Boot Verification

1. **Confirmed filename & size for `1505-A02`:** Direct visual inspection of the N4S Snapdragon TWRP QFIL package screenshot in [`360rom/doc/pic/n4s骁龙版-twrp文件.png`](https://github.com/360rom/doc/blob/main/pic/n4s%E9%AA%81%E9%BE%99%E7%89%88-twrp%E6%96%87%E4%BB%B6.png) and [`QFIL-N4S骁龙版进度.png`](https://github.com/360rom/doc/blob/main/pic/QFIL-N4S%E9%AA%81%E9%BE%99%E7%89%88%E8%BF%9B%E5%BA%A6.png) confirms `1505-A02` uses **`prog_emmc_firehose_8953_ddr.mbn` (350 KB, dated 2016-11-03)** with QFIL `Flat Build`.
2. **Qualcomm PBL Secure Boot (`PK_HASH`) analysis:**
   - Our physical `1505-A02` reports `secure:yes` in fastboot, indicating blown Qualcomm `SEC_BOOT` QFuses. Under Qualcomm Secure Boot, the immutable PBL in EDL `9008` mode verifies the Firehose programmer's MBN X.509 certificate chain against the SoC's fused `OEM_PK_HASH` (and `OEM_ID`/`MODEL_ID`).
   - Cryptographic inspection of sibling 360 QK1607 (N5S, MSM8976) [`prog_emmc_firehose_8976_ddr.mbn`](https://github.com/siaaattt/360_qk1607_3.0-039-cpb-/blob/master/prog_emmc_firehose_8976_ddr.mbn) and [`PhoneInfo.yl`](https://github.com/siaaattt/360_qk1607_3.0-039-cpb-/blob/master/PhoneInfo.yl) (`SecureBoot = true`) shows 360 signs its programmers via **Qualcomm Product Security Architecture (QPSA)** with `OEM_ID=0x0000`, `MODEL_ID=0x1607`, and a project-specific QPSA Root CA (`SHA-256 = be25350d434fdf0a...`), which appears in `bkerler/Loaders` as [`qualcomm/factory/msm8976/009900e100001607_be25350d434fdf0a_fhprg_peek.bin`](https://github.com/bkerler/Loaders/tree/main/qualcomm/factory/msm8976).
3. **Current availability in [`bkerler/Loaders`](https://github.com/bkerler/Loaders):**
   - `yulong_coolpad/` contains loaders for older Coolpad/Yulong SoCs (`OEM_ID=0x0048`, MSM8909/8916/8917/8936/8976/8992), **none for MSM8953 (`000460e1`)**.
   - `qualcomm/factory/msm8953/` contains **6 factory loaders** (`000460e100000000_*`, `000460e100007705_*`, `000460e100290021_*`, `000660e100000000_*`) — notably [`000460e100000000_b77e94657e8ad917_fhprg_peek.bin`](https://github.com/bkerler/Loaders/tree/main/qualcomm/factory/msm8953) (357,528 B = **350 KB** rounded) — plus 2 `qualcomm/model_generic/msm8953/` loaders (`0000000000000000_*`).
   - **No explicit `000460e100001505_*` or `000460e100480000_*` loader exists in `bkerler/Loaders`.**
   - **Resolution path:** Once `1505-A02` enters `05c6:9008`, a **read-only Sahara handshake** (`edl printgpt --debugmode`) immediately prints the exact fused `HWID` (`MSM_ID`, `OEM_ID`, `MODEL_ID`) and `PK_HASH` without writing a single byte. If `PK_HASH` does not match one of `bkerler/Loaders`'s factory `000460e1*` loaders, we extract the exact 360-signed `prog_emmc_firehose_8953_ddr.mbn` from a stock `1505-A02` `.cpb` / QFIL package (Section 3.2).

### 2.4 Host Tooling: `bkerler/edl` & `qualcomm/qdl` on macOS Apple Silicon vs. Linux / Windows

Inspecting [`bkerler/edl`](https://github.com/bkerler/edl) source code and issues reveals **four concrete macOS Apple Silicon caveats**:

1. **`pylzma` compilation failure on Xcode 15.3+ / Apple clang** ([`bkerler/edl#547`](https://github.com/bkerler/edl/issues/547), [`#584`](https://github.com/bkerler/edl/issues/584), [`#633`](https://github.com/bkerler/edl/issues/633)): Standard `pip install .` fails building `pylzma`. Workaround: install patched `git+https://github.com/rickmark/pylzma@struct_fix` or run directly via `uv run` omitting `pylzma`.
2. **Hardcoded `libusb-1.0.so` in `usblib.py` on macOS (`darwin`):** [`edlclient/Library/Connection/usblib.py:85-86`](https://github.com/bkerler/edl/blob/master/edlclient/Library/Connection/usblib.py#L85-L86) runs:
   ```python
   if sys.platform.startswith('freebsd') or sys.platform.startswith('linux') or sys.platform.startswith('darwin'):
       self.backend = usb.backend.libusb1.get_backend(find_library=lambda x: "libusb-1.0.so")
   ```
   Homebrew on Apple Silicon installs `/opt/homebrew/lib/libusb-1.0.dylib` (not `.so`), causing `self.backend` to evaluate to `None` unless `DYLD_LIBRARY_PATH=/opt/homebrew/lib` is exported or `usblib.py` is patched to resolve `libusb-1.0.dylib`.
3. **Upstream `master` regression in commit `2ce7cf2` (2026-11-26)** ([`bkerler/edl#848`](https://github.com/bkerler/edl/issues/848)): `seriallib.py` raises `NameError: name 'ModuleType' is not defined` at import time on all platforms; pin to a commit prior to `2ce7cf2` or patch the missing `from types import ModuleType` import.
4. **ARM/macOS USB bulk transfer timeouts** ([`bkerler/edl#671`](https://github.com/bkerler/edl/issues/671), [`#547`](https://github.com/bkerler/edl/issues/547)): Several Apple Silicon users report Firehose upload timeouts or failed USB claim on macOS and fall back to Linux or Windows.

**Recommended host tooling matrix:**
- **macOS Apple Silicon (native):**
  - **[`qualcomm/qdl`](https://github.com/qualcomm/qdl)** (`brew install qdl`) — native C + `libusb`, official Qualcomm EDL client, zero Python dependency friction; ideal for XML-based flashing (`rawprogram0.xml` + `patch0.xml`).
  - **`bkerler/edl`** (pinned before `2ce7cf2`, `brew install libusb`, `DYLD_LIBRARY_PATH=/opt/homebrew/lib`, `uv` without `pylzma`) — best for **full partition dumping/reading** (`edl r boot boot.img`, `edl r aboot aboot.img`, `edl rl backup/`) and automatic `HWID`/`PK_HASH` detection.
- **Fallback if macOS USB transfers time out:** Bare-metal Linux (e.g., Raspberry Pi / x86 Linux with `ModemManager` stopped — note OrbStack Linux VMs on macOS do not support raw USB device passthrough) or Windows with **QFIL (QPST)** / `edl` + **UsbDk**.

---

## 3. Historical Community Methods, Stock `.cpb` / QFIL Firmware, and Unbrick Safety Net

### 3.1 How the `1505-A02` Community Historically Installed TWRP & Custom ROMs

Primary sources ([`360rom/doc/srcmd/twrp.md`](https://github.com/360rom/doc/blob/main/srcmd/twrp.md), [`360rom/doc/pic/n4s骁龙版-twrp文件.png`](https://github.com/360rom/doc/blob/main/pic/n4s%E9%AA%81%E9%BE%99%E7%89%88-twrp%E6%96%87%E4%BB%B6.png), [`n4s骁龙版-twrp.png`](https://github.com/360rom/doc/blob/main/pic/n4s%E9%AA%81%E9%BE%99%E7%89%88-twrp.png), [`lichongjia/GitHubActions_AutoBuild_recovery`](https://github.com/lichongjia/GitHubActions_AutoBuild_recovery/blob/main/config.json), [`gbdb123/android_device_360_QK1505`](https://github.com/gbdb123/android_device_360_QK1505/blob/cm-14.1/BoardConfig.mk)) establish the exact historical workflow:

1. **No official 360 bootloader unlock tool ever existed for `1505-A02`.** Generic web articles recommending `fastboot oem unlock` are boilerplate and factually false for `1505-A02` (confirmed both by our physical device and by `qiku_wraps.c` binary analysis).
2. **No patched `emmc_appsboot.mbn` was used.** The historical QFIL TWRP package for `360 N4S 骁龙版` (TWRP 3.1.1-0 by `时代的导航者`) contained **only** `prog_emmc_firehose_8953_ddr.mbn`, `partition.xml`, `rawprogram0.xml`, `patch0.xml`, and `recovery.img` (34,440 KB) — **no modified `aboot`**.
3. **Exact historical workflow (`360rom/doc`):**
   - Downgrade stock 360OS via local OTA zip to `<= V2.0.042` (restoring `adb reboot edl` and avoiding later-build restrictions).
   - Enable USB Debugging + OEM Unlock in Developer Options, run `adb reboot edl` to enter `05c6:9008`.
   - Flash `recovery.img` via **QFIL** (`Flat Build`, `prog_emmc_firehose_8953_ddr.mbn` + `rawprogram0.xml`).
   - Disconnect USB and immediately hold `Power + Vol Up + Vol Down` (releasing Power at the 360 logo) to boot TWRP before 360OS could overwrite `/recovery`.
   - From TWRP, flash Magisk or community ROMs (`Liberations` CM-13.0, `gbdb123` CM-14.1, MIUI Patchrom).
4. Notice that neither `Liberations/android_device_360_QK1505` (`mkbootimg.mk`) nor `gbdb123/android_device_360_QK1505` (`BoardConfig.mk`) included AVB1 signing — which aligns with either (a) older `<= V2.0.042` LK being permissive/non-enforcing on unsigned images, or (b) images being manually signed post-build on newer builds (as `lk2nd` `SIGN_BOOTIMG=1` explicitly requires on locked `1505-A02`).

### 3.2 Stock Firmware Availability (`.cpb` / QFIL) & Unpacking Tools

Although Qihoo 360's official servers (`bbs.360.cn`, `roms.360.cn`, QGDP auth backend) are shut down, **complete stock firmware archives for `1505-A02` (`QK1505`) survive in community repositories**:

- **[`360rom/360rom.github.io` — `360os/360n4s/360n4s.html`](https://github.com/360rom/360rom.github.io/blob/main/360os/360n4s/360n4s.html)** catalogs **13 official 360 N4S Snapdragon (`QK1505-A02`) releases** from `V2.0.050` through `V3.0.020`, including the **exact build currently on our physical device**:
  - **`V3.0.020` (2018-08-17, `6.0.020.P0.180810.QK1505`):**
    - Line-flash package (`线刷包`, 1.49 GB): MD5 `7B4CCA9E8018C16E6EC37CEC59D2B58A`
    - OTA/Card-flash package (`卡刷包`, 1.62 GB): MD5 `A579B57622881F8CD49437D5BD89999B`
  - **Historical builds cataloged:** `V3.0.018`, `V3.0.013`, `V3.0.009`, `V2.0.073`, `V2.0.070`, `V2.0.066`, `V2.0.065`, `V2.0.062`, `V2.0.061`, `V2.0.055`, `V2.0.051`, `V2.0.050` (with verified MD5 hashes for both line-flash and OTA zips).
  - **Archive mirror linked on page:** Xunlei cloud collection (`pan.xunlei.com/s/VORRS6Nv19u6ucrc0_OVvx8DA1?pwd=m8ef`), alongside secondary Chinese repair mirrors (`66rom.com`, `94shuaji.com`, `donghairom.com`) and 4PDA `360 N4S` threads.
- **Unpacking `.cpb` archives:**
  - Verified from [`siaaattt/360_qk1607_3.0-039-cpb-`](https://github.com/siaaattt/360_qk1607_3.0-039-cpb-), an unpacked 360 `.cpb` is a **complete QFIL/Firehose raw flash package** containing `prog_emmc_firehose_*.mbn`, `rawprogram0.xml`, `patch0.xml`, `gpt_main0.bin`, `gpt_backup0.bin`, `emmc_appsboot.mbn`, `sbl1.mbn`, `tz.mbn`, `rpm.mbn`, `keymaster.mbn`, `boot.img`, `recovery.img`, `system.img`, `PhoneInfo.yl`, `nv.tar.mbn`, `param.bin`, and `sec.dat`.
  - **Open-source C unpackers:**
    - [`scue/unpackcpb`](https://github.com/scue/unpackcpb) — parses early pre-2014 Coolpad CPB headers only (unmaintained; README warns format changed after Coolpad 9070).
    - [`ColdWindScholar/cpbtool`](https://github.com/ColdWindScholar/cpbtool) — handles **CPB v1.7 (`CP\x01\x07`)**, including the XOR offset/size de-obfuscation (`ImageHeaderCorrectPosSize`) and CRC16 validation.
  - **Universal fallback:** Loading any `.cpb` in Windows **YGDP / QGDP** automatically unpacks all raw QFIL files into its `DownFiles` working directory (no phone connection required).

### 3.3 Unbrick Safety Net & Mandatory Backup Protocol

Because `1505-A02` has a locked bootloader, defunct OEM servers, and documented 360-series NV/IMEI corruption risks ([`360rom/doc/srcmd/b.md`](https://github.com/360rom/doc/blob/main/srcmd/b.md), `PhoneInfo.yl` mapping `nv.tar.mbn -> fsg` and `dummy.bin -> modemst1/modemst2`), **no partition write should occur until a complete EDL read-back backup is captured**:

1. **First EDL action (read-only):** Dump GPT + critical partitions via `edl`:
   - `gpt_main0` / `gpt_backup0`, `aboot` + `abootbak`, `sbl1`, `tz`, `rpm`, `boot`, `recovery`, `modemst1`, `modemst2`, `fsg`, `persist`, `params`, `misc`, `keystore`, `devinfo`.
2. **Never flash `aboot`/`sbl1`/`tz`/`rpm` from mismatched models or unsigned builds** — `secure:yes` PBL/SBL will immediately hard-brick into `9008` (or `900E`), and corrupting `modemst1`/`modemst2`/`fsg` permanently loses IMEI/baseband unless backed up.
3. **Unbrick guarantee:** Once EDL `9008` entry + a working Firehose loader + a verified local EDL backup of stock `boot`/`recovery`/`system`/`aboot` (and/or a downloaded `V3.0.020` `.cpb`) are in hand, **any bad `boot`/`recovery`/`system` flash is 100% recoverable** by writing back the dumped images over EDL `9008`.

---

## 4. Implications, Risk Assessment & Recommended Path (Inputs to #6 and #8)

### 4.1 Go / No-Go Gate & Recommended HITL Verification Task

**Recommendation: Add a short, non-destructive HITL verification ticket before locking final ROM/kernel choices in #6 and #8.**

Before building any ROM or committing to a 3.18 vs. 4.9 kernel port, execute a **read-only + reversible hardware validation gate** on the physical `1505-A02`:

1. **Test non-invasive EDL `9008` entry on `V3.0.020`:**
   - Try `Power off + Vol Down + USB`.
   - If not `05c6:9008`, dial `*20121220#` -> enable USB `9001` Test Mode -> test `qc_diag.py download` (`DIAG_DLOAD_F = 0x3a`).
   - If neither works, decide between a $3 EDL deep-flash cable (`D+`/`GND` switch), motherboard test points, or downloading an early `< V042` OTA zip for downgrade.
2. **Read-only Sahara probe (`edl printgpt --debugmode`):**
   - Capture the exact fused `HWID` (`MSM_ID`, `OEM_ID`, `MODEL_ID`) and `PK_HASH`.
   - Test whether a `bkerler/Loaders/qualcomm/factory/msm8953/` loader authenticates; if rejected, download the `V3.0.020` `.cpb` (MD5 `7B4CCA9E8018C16E6EC37CEC59D2B58A`) and unpack its 360-signed `prog_emmc_firehose_8953_ddr.mbn`.
3. **Full EDL read-back backup** of `aboot`, `boot`, `recovery`, `modemst1`, `modemst2`, `fsg`, `persist`, `params`, and GPT.
4. **Verify `V3.0.020` AVB1 YELLOW boot (safe, reversible):**
   - Inspect dumped `aboot` strings/behavior and flash a `SIGN_BOOTIMG=1` `lk2nd-msm8953` image to `boot` (`edl w boot lk2nd.img`) — immediately reversible by flashing back the dumped stock `boot.img`.
   - Confirm `lk2nd` boots and exposes unlocked standard Fastboot (`fastboot devices`, `fastboot oem log`, `fastboot oem dtb`).

### 4.2 Impact on Downstream Tickets (#6 and #8)

- **For [#6 — Build vs. Reuse & Target LineageOS Version](https://github.com/williamchenghu/android_device_360_QK1505/issues/6):**
  - **Not a dead end (Conditional GO):** The locked bootloader is **not** a permanent blocker once EDL `9008` + Firehose + `SIGN_BOOTIMG=1` (AVB1 YELLOW) are validated on-device.
  - Because `lk2nd` provides `fastboot boot` (RAM boot) and `ramoops` crash logs over USB, iterative bring-up of **either** LineageOS 15.1 (fast MVP) **or** a Linux 4.9 LineageOS 21/22.2 port becomes vastly faster and safer than re-flashing via EDL on every test build.
- **For [#8 — Kernel, Vendor Blobs, and Partition Strategy](https://github.com/williamchenghu/android_device_360_QK1505/issues/8):**
  - **Mandatory build-system integration:** `mkbootimg.mk` / `BoardConfig.mk` must integrate **AVB 1.0 signing** (`bootsignature.py` or AOSP `boot_signer` with `-t /boot` for `boot.img` and `-t /recovery` for `recovery.img`, plus `SEANDROIDENFORCE`), so production LineageOS/TWRP images boot directly on stock locked LK without depending on `lk2nd` surviving OTA writes to offset `0` of `/boot`.
  - **Partition budget with `lk2nd`:** During `lk2nd`-assisted development, the usable `boot` partition size shrinks by `512 KiB` (`64 MiB -> 63.5 MiB`, still ~4x larger than typical MSM8953 Android boot images).
  - **Dumped stock `boot.img` bonus:** The EDL read-back backup of stock `V3.0.020` `boot.img` also yields the exact August 2018 stock kernel, DTB (`qcom,mdss_dsi_ft8716_1080p_video` + peripheral nodes), ramdisk, and `avb1` signature structure for Ticket #8.
