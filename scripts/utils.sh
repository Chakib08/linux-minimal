#!/bin/bash

export SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LINUX_SRC="$REPO_ROOT/linux"
export BUSYBOX_SRC="$REPO_ROOT/busybox"
export BOOTABLE_DIR="$REPO_ROOT/boot"
export INITRAMFS="$BOOTABLE_DIR/initramfs"