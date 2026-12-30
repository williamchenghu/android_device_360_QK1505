# QK1505 Build-to-Flash — End-to-End Guide

One home for the full chain: empty machine → synced tree → kernel expansion → recovery build → artifact pull → AVB 1.0 signing → flashing → smoke test. It links out instead of duplicating: kernel mechanics live in the [kernel repo README](https://github.com/williamchenghu/android_kernel_360_QK1505/blob/lineage-21.0/README.md), provenance pins in its [PROVENANCE.md](https://github.com/williamchenghu/android_kernel_360_QK1505/blob/lineage-21.0/PROVENANCE.md), signing options in `scripts/sign-avb1.sh --help`.

## Who does what, where

| Host | Role | Commands used |
| --- | --- | --- |
| **[MBP] `lineage-build`** (OrbStack amd64 VM, Ubuntu Jammy, `~/android/lineage`) | Full LineageOS build | `repo sync`, `bootstrap.sh`, `lunch`, `m` |
| **[Omarchy]** (Linux laptop, USB to the phone) | Sign, flash, device smoke tests | `scp`/`rsync` pull, `sign-avb1.sh`, `fastboot` |

Never run `fastboot`/`adb` from the Mac — the phone is cabled to Omarchy.

## Phase A — One-time host setup (skip if `~/android/lineage` already synced)

```bash
# lineage-build VM: install repo tool once
mkdir -p ~/bin && curl https://storage.googleapis.com/git-repo-downloads/repo > ~/bin/repo && chmod +x ~/bin/repo
# (the lineage-build VM already has it at /usr/local/bin/repo)
mkdir -p ~/android/lineage && cd ~/android/lineage
git config --global user.name  williamchenghu          # VM is project-only: personal identity
git config --global user.email williamcheng.hu@gmail.com
~/bin/repo init -u https://github.com/LineageOS/android.git -b lineage-21.0 --git-depth=1
mkdir -p .repo/local_manifests   # then copy device/360/QK1505/local_manifests/qk1505.xml here
~/bin/repo sync -c -j8
```

`qk1505.xml` pins all three repos (device, kernel, vendor) to `lineage-21.0`.

## Phase B — Every build (the whole loop is 3 commands)

```bash
# 1. Expand the kernel patch-stack → full tree (idempotent, re-run after every repo sync)
cd ~/android/lineage && source build/envsetup.sh
device/360/QK1505/scripts/bootstrap.sh

# 2. Pick the target
lunch lineage_QK1505-ap2a-userdebug

# 3. Build
m -j8 recoveryimage        # recovery only; drop the arg and use m -j8 for the full OTA set
```

**VM host constraint**: `lineage-build` is an amd64 guest under **Rosetta** on an ARM64 kernel, and Rosetta silently ignores `mmap(MAP_32BIT)` (a probe map lands at `0x7ffff091000`). ART enforces its required sub-4 GiB heap for `dex2oat` (32-bit compressed refs) through that flag, so `dex2oatd64` aborts deterministically with `ObjPtr::Encode` DCHECK `ref <= 0xFFFFFFFFU` ([#23](https://github.com/williamchenghu/android_device_360_QK1505/issues/23)). Build with `WITH_DEXPREOPT=false` — the environment wins over `board_config.mk`'s `WITH_DEXPREOPT ?= true`; ART's on-device `odrefresh` compiles the boot classpath on first boot instead (slower first boot, no correctness impact). **Never** use `USE_DEX2OAT_DEBUG=false`: release `dex2oat` would silently emit corrupt artifacts rather than aborting.

**Checkpoints** (each one is a hard gate):

1. `bootstrap.sh` ends with `done: QK1505 kernel tree ready (tree 50ba6f109d3039e5a4fa831c3b1df3394c5b949b)` — the post-cull pin. If it names any other sha, stop; the patches or baseline moved.
2. Build exits 0 (`echo $?`).
3. Image sanity: `out/target/product/QK1505/recovery.img` exists, and the kernel `out/.../obj/KERNEL_OBJ/arch/arm64/boot/Image.gz-dtb` is present (appended DTB, not a separate QCDT table).

Kernel internals — baseline fetch, bundle fallback if zeelog/mido ever vanishes, patch list, all tree pins: see the kernel [README + PROVENANCE](https://github.com/williamchenghu/android_kernel_360_QK1505/blob/lineage-21.0/README.md).

## Phase C — Pull the artifact to Omarchy

```bash
# on Omarchy (pull from the VM; port 2222 per repo topology docs)
mkdir -p ~/qk1505-builds
rsync -avP -e "ssh -p 2222" chenghu@<vm-ip>:/home/chenghu/android/lineage/out/target/product/QK1505/recovery.img ~/qk1505-builds/recovery.img
```

## Phase D — Sign (AVB 1.0, stock locked aboot requires it)

The stock V3.0.020 `aboot` rejects any image whose header has `dt_size != 0` and requires a DER `BootSignature` (AOSP test keypair, no NULL AlgorithmIdentifier). Never flash an unsigned `/recovery` image.

**Where the keypair comes from:** the public AOSP `verity` test keypair (`verity.pk8` + `verity.x509.pem`, cert sha256 `8ad127abae8285b582ea36745f220ab8fe397ffb3b068df19ca22d122c7b3b86` — `sign-avb1.sh` warns if the cert sha differs from this pin). It is **not** in the LineageOS 21 tree (modern AOSP dropped AVB 1.0 keys). It ships in the lk2nd build tree used during Phase 0 ([#10](https://github.com/williamchenghu/android_device_360_QK1505/issues/10)): clone `lk2nd` at tag 23.1 and copy `certs/verity.*` into `~/qk1505-builds/certs/` once per host.

```bash
cd ~/gitlocal/android_device_360_QK1505    # Omarchy clone of the device repo

# 0. self-test the signer once per host
./scripts/sign-avb1.sh --self-test

# 1. sign
./scripts/sign-avb1.sh -t /recovery -k ~/qk1505-builds/certs/verity.pk8 \
  -c ~/qk1505-builds/certs/verity.x509.pem \
  ~/qk1505-builds/recovery.img ~/qk1505-builds/recovery-signed.img

# 2. verify before it goes anywhere near the phone
./scripts/sign-avb1.sh --verify -t /recovery -c ~/qk1505-builds/certs/verity.x509.pem \
  ~/qk1505-builds/recovery-signed.img
```

## Phase E — Flash (hardware, Omarchy only)

Hard safety locks (violating any of these can brick the device — details in the top-level README):

1. `lk2nd 23.1` stays at `/boot` offset `0..512 KiB`; `boot.img` must stay **< 63.5 MiB**, flashed only via `fastboot flash boot`.
2. Touchscreen lock: `FTS_AUTO_UPGRADE_EN 0` / `FTS_GESTURE_EN 0` (enforced in the kernel patches; `apply.sh` tree pin guarantees them).
3. `dt_size=0` on every boot/recovery image (guaranteed by build + asserted by `sign-avb1.sh`).
4. No GPT repartitioning; `/vendor` folds into `/system/vendor`.

```bash
# phone in lk2nd fastboot: force power off (hold Power ~10 s) → hold Vol-Down while pressing Power.
# (Vol-Up + Power is the Lineage Recovery combo; it never reaches lk2nd.)
fastboot devices                                    # must list the device before anything else
fastboot flash recovery ~/qk1505-builds/recovery-signed.img
fastboot reboot
```

Optional pre-flash sanity (no permanent write):

```bash
fastboot boot ~/qk1505-builds/recovery-signed.img   # ephemeral boot; boots the new recovery once
```

## Phase F — Smoke test

1. Boots to LineageOS Recovery UI.
2. Recovery log: `adb shell cat /tmp/recovery.log` — no panel/touch/charging errors.
3. Apply an OTA-style zip from sideload as the acceptance action.

## Troubleshooting quick hits

| Symptom | First check |
| --- | --- |
| `bootstrap.sh: … apply.sh not found` | `repo sync` ran without `local_manifests/qk1505.xml` in place |
| apply stops at tree-pin mismatch | baseline or patch drift; see kernel PROVENANCE, do not force |
| `m` fails early in kernel build | re-run `bootstrap.sh` (a `repo sync` reset the kernel to patch-stack form) |
| `dex2oatd64` aborts with `ObjPtr::Encode` DCHECK (`ref <= 0xFFFFFFFFU`) | `WITH_DEXPREOPT=false` not set — see the Phase B VM host constraint |
| aboot refuses recovery (`dt_size` / signature) | re-run Phase D verify; never flash the unsigned image |
