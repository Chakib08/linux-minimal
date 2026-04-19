#!/bin/bash

# QEMU Runner Script for Minimal Linux
# Tests the built bootable image

set -e

# Source utilities
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/utils.sh"

# Check if boot image exists
if [ ! -f "$BOOTABLE_DIR/boot.img" ]; then
    log_error "Boot image not found at $BOOTABLE_DIR/boot.img"
    log_error "Run 'bash scripts/build.sh' first to create the boot image"
    exit 1
fi

log_info "Starting QEMU with minimal Linux distro..."
log_info ""
log_info "Boot image: $BOOTABLE_DIR/boot.img"
log_info "Kernel: $BOOTABLE_DIR/bzImage"
log_info ""
log_info "QEMU Configuration:"
log_info "  - Architecture: x86_64"
log_info "  - CPU: 2 cores"
log_info "  - RAM: 512 MB"
log_info "  - Network: User mode (NAT)"
log_info "  - SSH: Port 2222 -> guest:22"
log_info ""

# Method 1: Direct kernel boot (fastest, recommended for testing)
log_info "Method 1: Direct Kernel Boot"
log_info "================================"
log_info ""
log_info "Run this command:"
echo ""
echo "qemu-system-x86_64 \\"
echo "  -kernel $BOOTABLE_DIR/bzImage \\"
echo "  -initrd $BOOTABLE_DIR/init.cpio \\"
echo "  -append 'console=ttyS0 root=/dev/ram0 rw' \\"
echo "  -m 512 \\"
echo "  -smp 2 \\"
echo "  -nographic \\"
echo "  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \\"
echo "  -device virtio-net-pci,netdev=net0"
echo ""

read -p "Press Enter to start QEMU with Method 1... " -t 5 || true

qemu-system-x86_64 \
  -kernel "$BOOTABLE_DIR/bzImage" \
  -initrd "$BOOTABLE_DIR/init.cpio" \
  -append "console=ttyS0 root=/dev/ram0 rw" \
  -m 512 \
  -smp 2 \
  -nographic \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-net-pci,netdev=net0

log_info "QEMU exited"
