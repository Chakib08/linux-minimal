# linux-minimal

## Overview

This repository builds a minimalist Linux distribution from scratch, without Yocto/OE, Buildroot, or any other meta-build system. It uses a custom script to fetch, build, and package the Linux kernel and BusyBox into a bootable image.

## How It Works

### Architecture & Components

A minimal Linux system consists of:

1. **Bootloader (Syslinux)** - Loads the kernel from the FAT image
2. **Kernel (Linux)** - The core OS, compiled with minimal config (defconfig)
3. **Initramfs (CPIO archive)** - In-memory filesystem containing BusyBox and init script
4. **BusyBox** - Provides essential Unix utilities in a single statically-linked binary
5. **Init Script** - PID 1 process that mounts /proc, /sys, /dev and provides a shell

### Boot Pipeline

```
┌─────────────────────────────────────────────────────────────┐
│                    QEMU/Real Hardware                       │
└─────────────────────────────────────────────────────────────┘
                              ↓
                    ┌─────────────────┐
                    │    Bootloader   │ (Syslinux in FAT image)
                    │  (boot.img)     │
                    └────────┬────────┘
                             ↓
                    ┌─────────────────┐
                    │  Linux Kernel   │ (bzImage)
                    │  (defconfig)    │
                    └────────┬────────┘
                             ↓
         ┌───────────────────────────────────────┐
         │         Init Process (PID 1)           │
         │    (from initramfs /init script)       │
         └───────────┬───────────────────────────┘
                     ↓
    ┌────────────────────────────────────────┐
    │     Mount Filesystems                   │
    │  - /proc (process info)                 │
    │  - /sys (kernel interfaces)             │
    │  - /dev (device nodes)                  │
    └────────┬───────────────────────────────┘
             ↓
    ┌────────────────────────────────────────┐
    │  Launch Interactive Shell               │
    │  (BusyBox /bin/sh from initramfs)       │
    └────────────────────────────────────────┘
```

### Build Components

- **Linux Kernel**: Full-featured kernel with minimal configuration (defconfig for x86)
- **BusyBox**: Statically compiled with CONFIG_STATIC=y (no external dependencies)
- **Initramfs**: CPIO archive containing BusyBox binaries, init script, and essential mount points
- **Syslinux Bootloader**: FAT-compatible bootloader installed on boot.img
- **Boot Image**: 64MB FAT-formatted image containing kernel, initramfs, and bootloader config

### Why Minimal?

- No package manager (apt, yum, etc.)
- No extra userspace utilities beyond BusyBox
- No init system (systemd, openrc, etc.) - just a simple shell-based init
- No glibc - BusyBox is statically linked
- No kernel modules - everything compiled in
- ~50MB total image size

## Prerequisites

- A machine that can run Docker
- `qemu-system-x86_64` (for emulation)
- (Optional) `mtools` for CI-friendly FAT image creation

## Quick Start

### 1. Launch the Build Environment (Docker)

```sh
docker run -dit \
  --privileged \
  --name linux-minimal \
  --mount type=bind,source=/home/linuxdev/linux-poc/linux-minimal,target=/workspace \
  mohamedlaminek/ubuntu-for-linux-minimal:22.04 \
  tail -f /dev/null
```

### 2. Build the Minimal Linux System

In the container:

```sh
cd /workspace/
bash scripts/build.sh
```

### 3. Install QEMU (if not already installed)

```sh
sudo apt update && sudo apt install qemu-system-x86
```

## Booting with QEMU

After building, you can boot your minimal Linux system in two ways:

### **A. Direct Kernel + Initramfs Boot**

This is the simplest and fastest way to test your build:

```sh
qemu-system-x86_64 \
  -m 512M \
  -kernel bootable/bzImage \
  -initrd bootable/init.cpio \
  -append "console=ttyS0 init=/init" \
  -nographic
```

- `-kernel`: Path to the built kernel
- `-initrd`: Path to the generated initramfs
- `-append`: Kernel command line (matches syslinux.cfg)
- `-nographic`: Use serial console in your terminal

### **B. Boot from FAT Image with Syslinux**

This method tests the full bootloader (Syslinux) experience:

```sh
qemu-system-x86_64 \
  -m 512M \
  -drive format=raw,file=bootable/boot.img \
  -boot c \
  -serial stdio \
  -nographic
```

- `boot.img` contains `bzImage`, `init.cpio`, and `syslinux.cfg` in its root
- Syslinux is installed on the image by the build script
- You should see the Syslinux prompt; press Enter to boot

## Notes

- The default serial console is `ttyS0` for easy QEMU access
- The initramfs provides a minimal shell and attempts to power off/reboot cleanly
- You can further customize the build and init script as needed

---

For troubleshooting or further customization, see the comments in `scripts/build.sh`.