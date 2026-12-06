#!/usr/bin/env bash
#
# Host AVB 1.0 BootSignature signing & verification utility for 360 N4S (QK1505)
#
# Stock V3.0.020 locked aboot requires:
#   1. Android boot image header with dt_size == 0 (appended DTB in Image.gz-dtb;
#      never a separate QCDT table).
#   2. DER-encoded AVB 1.0 BootSignature appended after the page-aligned image,
#      signed with the public AOSP test keypair (verity.pk8 + verity.x509.pem,
#      cert SHA-256 = 8ad127abae8285b582ea36745f220ab8fe397ffb3b068df19ca22d122c7b3b86)
#      using sha256WithRSAEncryption AlgorithmIdentifier WITHOUT a NULL parameter.
#
# Usage:
#   scripts/sign-avb1.sh [-t /recovery] [-k verity.pk8] [-c verity.x509.pem] <input.img> <output-signed.img>
#   scripts/sign-avb1.sh --verify [-t /recovery] [-c verity.x509.pem] <signed.img>
#   scripts/sign-avb1.sh --self-test
#
set -euo pipefail

EXPECTED_AOSP_CERT_SHA256="8ad127abae8285b582ea36745f220ab8fe397ffb3b068df19ca22d122c7b3b86"
TARGET="/recovery"
KEY_PATH=""
CERT_PATH=""
MODE="sign"

usage() {
    cat <<EOF
Usage:
  $0 [-t TARGET] [-k KEY.pk8] [-c CERT.x509.pem] <input.img> <output-signed.img>
  $0 --verify [-t TARGET] [-c CERT.x509.pem] <signed.img>
  $0 --self-test

Options:
  -t, --target TARGET    AVB 1.0 authenticatedAttributes target (default: /recovery)
  -k, --key PATH         PKCS#8 private key (verity.pk8)
  -c, --cert PATH        X.509 PEM certificate (verity.x509.pem)
      --verify           Verify an already-signed image without rewriting it
      --self-test        Generate a synthetic dt_size=0 image + ephemeral RSA-2048 key,
                         sign it, verify dt_size=0 and cryptographic signature, and clean up
  -h, --help             Show this help
EOF
}

ARGS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -t|--target) TARGET="$2"; shift 2 ;;
        -k|--key) KEY_PATH="$2"; shift 2 ;;
        -c|--cert) CERT_PATH="$2"; shift 2 ;;
        --verify) MODE="verify"; shift ;;
        --self-test) MODE="selftest"; shift ;;
        -h|--help) usage; exit 0 ;;
        *) ARGS+=("$1"); shift ;;
    esac
done

discover_keys() {
    local search_dirs=(
        "${QK1505_AVB1_CERTS:-}"
        "${HOME}/qk1505-builds/certs"
        "${HOME}/lk2nd/certs"
        "$(pwd)/certs"
    )
    for d in "${search_dirs[@]}"; do
        [[ -z "$d" ]] && continue
        if [[ -z "$KEY_PATH" && -f "$d/verity.pk8" ]]; then
            KEY_PATH="$d/verity.pk8"
        fi
        if [[ -z "$CERT_PATH" && -f "$d/verity.x509.pem" ]]; then
            CERT_PATH="$d/verity.x509.pem"
        fi
    done
}

run_python_signer() {
    python3 - "$@" <<'PY'
import hashlib
import math
import os
import struct
import subprocess
import sys
import tempfile

EXPECTED_AOSP_SHA256 = "8ad127abae8285b582ea36745f220ab8fe397ffb3b068df19ca22d122c7b3b86"


def der_len(n: int) -> bytes:
    if n < 0x80:
        return bytes([n])
    b = n.to_bytes((n.bit_length() + 7) // 8, "big")
    return bytes([0x80 | len(b)]) + b


def der_tlv(tag: int, val: bytes) -> bytes:
    return bytes([tag]) + der_len(len(val)) + val


def der_int(n: int) -> bytes:
    if n == 0:
        b = b"\x00"
    else:
        b = n.to_bytes((n.bit_length() + 7) // 8, "big")
        if b[0] & 0x80:
            b = b"\x00" + b
    return der_tlv(0x02, b)


def der_seq(*items: bytes) -> bytes:
    return der_tlv(0x30, b"".join(items))


def der_printable_str(s: str) -> bytes:
    return der_tlv(0x13, s.encode("ascii"))


def der_octet_str(b: bytes) -> bytes:
    return der_tlv(0x04, b)


def der_oid_sha256_rsa_no_null() -> bytes:
    # 1.2.840.113549.1.1.11 (sha256WithRSAEncryption), intentionally NO NULL param
    oid = bytes([0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0B])
    return der_seq(oid)


def parse_der_tlv(buf: bytes, off: int):
    tag = buf[off]
    off += 1
    first = buf[off]
    off += 1
    if first < 0x80:
        length = first
    else:
        nbytes = first & 0x7F
        length = int.from_bytes(buf[off : off + nbytes], "big")
        off += nbytes
    val = buf[off : off + length]
    return tag, val, off + length


def parse_boot_header(data: bytes):
    if len(data) < 64 or data[:8] != b"ANDROID!":
        raise SystemExit("ERROR: Input is not an ANDROID! boot/recovery image")
    kernel_size, _, ramdisk_size, _, second_size, _, _, page_size, dt_size = struct.unpack(
        "<9I", data[8:44]
    )
    if page_size == 0 or (page_size & (page_size - 1)) != 0:
        raise SystemExit(f"ERROR: Invalid page_size={page_size}")
    if dt_size != 0:
        raise SystemExit(
            f"ERROR: dt_size={dt_size} != 0! Stock QK1505 V3.0.020 aboot rejects non-zero dt_size."
        )
    pages = (
        1
        + math.ceil(kernel_size / page_size)
        + math.ceil(ramdisk_size / page_size)
        + math.ceil(second_size / page_size)
    )
    raw_len = pages * page_size
    if len(data) < raw_len:
        raise SystemExit(f"ERROR: Image truncated ({len(data)} < expected raw_len {raw_len})")
    return raw_len, page_size, kernel_size, ramdisk_size, second_size, dt_size


def pem_to_der_cert(cert_path: str) -> bytes:
    return subprocess.check_output(["openssl", "x509", "-in", cert_path, "-outform", "DER"])


def sign_image(in_path: str, out_path: str, target: str, key_path: str, cert_path: str, allow_custom_cert: bool = False):
    data = open(in_path, "rb").read()
    raw_len, page_size, ksz, rsz, ssz, dtsz = parse_boot_header(data)
    raw = data[:raw_len]

    cert_der = pem_to_der_cert(cert_path)
    cert_sha256 = hashlib.sha256(cert_der).hexdigest()
    if not allow_custom_cert and cert_sha256 != EXPECTED_AOSP_SHA256:
        print(
            f"WARNING: Certificate SHA-256 ({cert_sha256}) differs from stock QK1505 AOSP verity cert ({EXPECTED_AOSP_SHA256})",
            file=sys.stderr,
        )

    auth_attrs = der_seq(der_printable_str(target), der_int(raw_len))
    alg_id = der_oid_sha256_rsa_no_null()

    with tempfile.TemporaryDirectory() as td:
        payload_path = os.path.join(td, "payload.bin")
        sig_path = os.path.join(td, "sig.bin")
        open(payload_path, "wb").write(raw + auth_attrs)
        # Support both DER PKCS#8 (.pk8) and PEM private keys
        key_bytes = open(key_path, "rb").read()
        key_args = ["-sign", key_path]
        if not key_bytes.lstrip().startswith(b"-----BEGIN"):
            pem_key = os.path.join(td, "key.pem")
            subprocess.check_call(
                ["openssl", "pkcs8", "-inform", "DER", "-nocrypt", "-in", key_path, "-out", pem_key]
            )
            key_args = ["-sign", pem_key]
        subprocess.check_call(["openssl", "dgst", "-sha256", *key_args, "-out", sig_path, payload_path])
        sig = open(sig_path, "rb").read()

    boot_sig = der_seq(der_int(1), cert_der, alg_id, auth_attrs, der_octet_str(sig))
    open(out_path, "wb").write(raw + boot_sig)
    print(
        f"SIGNED: {out_path} (raw={raw_len} B, sig={len(boot_sig)} B, dt_size={dtsz}, target={target}, cert_sha256={cert_sha256[:16]}...)"
    )
    verify_image(out_path, target, cert_path)


def verify_image(signed_path: str, expected_target: str, cert_path: str = ""):
    data = open(signed_path, "rb").read()
    raw_len, _, _, _, _, dtsz = parse_boot_header(data)
    raw = data[:raw_len]
    sig_blob = data[raw_len:]
    if not sig_blob:
        raise SystemExit("ERROR: No AVB 1.0 BootSignature found after raw image")

    tag, outer, end = parse_der_tlv(sig_blob, 0)
    if tag != 0x30:
        raise SystemExit(f"ERROR: Expected BootSignature SEQUENCE (0x30), got 0x{tag:02x}")

    off = 0
    t_ver, v_ver, off = parse_der_tlv(outer, off)
    if t_ver != 0x02 or int.from_bytes(v_ver, "big") != 1:
        raise SystemExit("ERROR: Unsupported BootSignature formatVersion")

    cert_start = off
    t_cert, _, off = parse_der_tlv(outer, off)
    if t_cert != 0x30:
        raise SystemExit("ERROR: Invalid certificate DER in BootSignature")
    cert_der = outer[cert_start:off]

    alg_start = off
    t_alg, v_alg, off = parse_der_tlv(outer, off)
    if t_alg != 0x30 or outer[alg_start:off] != der_oid_sha256_rsa_no_null():
        raise SystemExit("ERROR: AlgorithmIdentifier mismatch (must be sha256WithRSAEncryption without NULL)")

    attr_start = off
    t_attr, v_attr, off = parse_der_tlv(outer, off)
    auth_attrs_der = outer[attr_start:off]
    _, v_tgt, aoff = parse_der_tlv(v_attr, 0)
    _, v_len, _ = parse_der_tlv(v_attr, aoff)
    target = v_tgt.decode("ascii")
    signed_len = int.from_bytes(v_len, "big")
    if target != expected_target:
        raise SystemExit(f"ERROR: Target mismatch (got {target!r}, expected {expected_target!r})")
    if signed_len != raw_len:
        raise SystemExit(f"ERROR: Length mismatch (signed {signed_len} != raw {raw_len})")

    t_sig, sig_bytes, off = parse_der_tlv(outer, off)
    if t_sig != 0x04:
        raise SystemExit("ERROR: Signature is not OCTET STRING")

    with tempfile.TemporaryDirectory() as td:
        pub_path = os.path.join(td, "pub.pem")
        cert_der_path = os.path.join(td, "cert.der")
        payload_path = os.path.join(td, "payload.bin")
        sig_path = os.path.join(td, "sig.bin")
        open(cert_der_path, "wb").write(cert_der)
        subprocess.check_call(
            ["openssl", "x509", "-inform", "DER", "-in", cert_der_path, "-pubkey", "-noout"],
            stdout=open(pub_path, "wb"),
        )
        open(payload_path, "wb").write(raw + auth_attrs_der)
        open(sig_path, "wb").write(sig_bytes)
        subprocess.check_call(["openssl", "dgst", "-sha256", "-verify", pub_path, "-signature", sig_path, payload_path])

    if cert_path:
        expected_der = pem_to_der_cert(cert_path)
        if cert_der != expected_der:
            raise SystemExit("ERROR: Embedded certificate does not match provided --cert")

    print(
        f"VERIFIED OK: {signed_path} (dt_size={dtsz}, target={target}, raw_len={raw_len}, sig_len={end}, cert_sha256={hashlib.sha256(cert_der).hexdigest()[:16]}...)"
    )


mode = sys.argv[1]
if mode == "sign":
    sign_image(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6], allow_custom_cert=(sys.argv[7] == "1"))
elif mode == "verify":
    verify_image(sys.argv[2], sys.argv[3], sys.argv[4])
PY
}

if [[ "$MODE" == "selftest" ]]; then
    TMPDIR="$(mktemp -d)"
    trap 'rm -rf "$TMPDIR"' EXIT
    # Generate ephemeral RSA-2048 key + cert (matching AOSP PKCS#8 DER + X.509 PEM formats)
    openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "$TMPDIR/test.key.pem" -out "$TMPDIR/test.x509.pem" \
        -days 1 -subj "/CN=QK1505-AVB1-SelfTest" 2>/dev/null
    openssl pkcs8 -topk8 -inform PEM -outform DER -nocrypt \
        -in "$TMPDIR/test.key.pem" -out "$TMPDIR/test.pk8"
    # Build minimal synthetic dt_size=0 Android boot/recovery image (2048B page, 4096B kernel, 2048B ramdisk)
    python3 - "$TMPDIR/test-recovery.img" <<'PY'
import struct, sys
page_size = 2048
k = b"\x1f\x8b\x08\x00" + b"\x00" * 4092
r = b"\x1f\x8b\x08\x00" + b"\x00" * 2044
hdr = b"ANDROID!" + struct.pack("<9I", len(k), 0x80008000, len(r), 0x81000000, 0, 0x80f00000, 0x80000100, page_size, 0)
hdr = hdr.ljust(page_size, b"\x00")
open(sys.argv[1], "wb").write(hdr + k + r)
PY
    run_python_signer sign "$TMPDIR/test-recovery.img" "$TMPDIR/test-recovery-signed.img" "$TARGET" "$TMPDIR/test.pk8" "$TMPDIR/test.x509.pem" 1
    echo "SELF-TEST PASSED"
    exit 0
fi

discover_keys

if [[ "$MODE" == "verify" ]]; then
    if [[ ${#ARGS[@]} -ne 1 ]]; then
        usage; exit 1
    fi
    run_python_signer verify "${ARGS[0]}" "$TARGET" "${CERT_PATH:-}"
    exit 0
fi

if [[ ${#ARGS[@]} -ne 2 ]]; then
    usage; exit 1
fi

if [[ -z "$KEY_PATH" || ! -f "$KEY_PATH" || -z "$CERT_PATH" || ! -f "$CERT_PATH" ]]; then
    cat >&2 <<EOF
ERROR: Could not locate verity.pk8 and verity.x509.pem.
Pass -k <verity.pk8> -c <verity.x509.pem>, or place the public AOSP test keypair in
~/qk1505-builds/certs/ (or set QK1505_AVB1_CERTS).
Expected stock QK1505 AOSP verity.x509.pem DER SHA-256:
  $EXPECTED_AOSP_CERT_SHA256
EOF
    exit 1
fi

run_python_signer sign "${ARGS[0]}" "${ARGS[1]}" "$TARGET" "$KEY_PATH" "$CERT_PATH" 0
