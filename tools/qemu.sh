#!/usr/bin/env bash
set -Eeuo pipefail

# Configuration
IMAGE="${1:-buildroot/output/images/sdcard.img}"
MOUNTPOINT="/mnt/rpi-qemu-boot"

LOOP=""
MOUNTED=0

cleanup() {
    if [[ "$MOUNTED" == "1" ]]; then
        sudo umount "$MOUNTPOINT" || true
    fi

    if [[ -n "$LOOP" ]]; then
        sudo losetup -d "$LOOP" || true
    fi
}

trap cleanup EXIT INT TERM

if [[ ! -f "$IMAGE" ]]; then
    echo "ERROR: Image not found: $IMAGE"
    exit 1
fi

IMAGE="$(realpath "$IMAGE")"

LOOP=$(sudo losetup --find --show --partscan "$IMAGE")

# Find partitions
BOOT_PART="${LOOP}p1"

if [[ ! -b "$BOOT_PART" ]]; then
    echo "ERROR: Boot partition not found: $BOOT_PART"
    exit 1
fi

sudo mkdir -p "$MOUNTPOINT"
sudo mount -o ro "$BOOT_PART" "$MOUNTPOINT"
MOUNTED=1

# Locate kernel
KERNEL="$MOUNTPOINT/Image"

if [[ -z "$KERNEL" ]]; then
    echo "ERROR: Could not find ARM64 kernel."
    exit 1
fi

# rootfs (loaded as initrd)
INITRD="$MOUNTPOINT/rootfs.cpio.gz"

if [[ ! -f "$INITRD" ]]; then
    echo "ERROR: rootfs.cpio.gz not found."
    exit 1
fi

# cmdline
CMDLINE_FILE="$MOUNTPOINT/cmdline.txt"

if [[ ! -f "$CMDLINE_FILE" ]]; then
    echo "ERROR: cmdline.txt not found."
    exit 1
fi

CMDLINE=$(tr '\n' ' ' < "$CMDLINE_FILE")

# QEMU-specific command-line adjustments
CMDLINE=$(echo "$CMDLINE" | sed \
    -e 's/console=tty1//g')

# Add early serial debugging
CMDLINE+=" earlycon=pl011,mmio32,0x09000000"
CMDLINE+=" loglevel=8 ignore_loglevel"

qemu-system-aarch64 \
    -machine virt \
    -cpu cortex-a72 \
    -m 2G \
    -smp 4 \
    -kernel "$KERNEL" \
    -initrd "$INITRD" \
    -append "$CMDLINE" \
    -display none \
    -serial stdio \
    -monitor none \
    -no-reboot

