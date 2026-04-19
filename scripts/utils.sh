#!/bin/bash

export SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LINUX_SRC="$REPO_ROOT/linux"
export BUSYBOX_SRC="$REPO_ROOT/busybox"
export BOOTABLE_DIR="$REPO_ROOT/bootable"
export INITRAMFS="$BOOTABLE_DIR/initramfs"

# Logger functions
log_info() {
	echo -e "\033[1;34m[INFO]\033[0m $*"
}

log_warn() {
	echo -e "\033[1;33m[WARN]\033[0m $*" >&2
}

log_error() {
	echo -e "\033[1;31m[ERROR]\033[0m $*" >&2
}