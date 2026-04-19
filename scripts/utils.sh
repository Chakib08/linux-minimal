#!/bin/bash

export SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export LINUX_SRC="$SCRIPT_DIR/linux"
export BUSYBOX_SRC="$SCRIPT_DIR/busybox"
export BOOTABLE_DIR="$SCRIPT_DIR/boot"
export INITRAMFS="$OUTPUT_DIR/initramfs"