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

## Next Steps to Improve Minimal Linux Distro

### **Phase 1: Core Robustness** (Recommended First Priority)

#### 1. Kernel Optimization
Replace `defconfig` with a custom minimal kernel configuration to significantly reduce image size and boot time.

**Benefits:**
- Reduce kernel from ~50MB to 15-20MB
- Faster boot times
- Smaller attack surface
- Lower memory footprint

**Recommended approach:**
```bash
cd linux/
make tinyconfig                    # Start with minimal config
make menuconfig                    # Enable only essentials:
# Enable:
#   - x86_64 architecture support
#   - EXT4 filesystem support
#   - SERIAL_8250 (console support)
#   - Basic networking (TCP/IP, Ethernet)
# Disable:
#   - USB drivers
#   - Bluetooth
#   - GPU/Graphics drivers
#   - IPv6 (optional)
#   - Advanced networking protocols
```

**Implementation tip:** Create a `.config.minimal` file in the repo and use it in `build.sh`:
```bash
cp kernel/.config.minimal "$LINUX_SRC/.config"
```

---

#### 2. Init Script Improvements
Enhance the init script for better robustness and functionality.

**Improvements:**
- Add signal handlers (SIGTERM, SIGINT) for graceful shutdown
- Mount `/tmp` and `/var` as tmpfs for temporary files
- Set proper `PATH` environment variable
- Add basic system logging
- Handle mounting errors gracefully

**Example enhancements:**
```bash
#!/bin/sh
export PATH=/sbin:/bin:/usr/sbin:/usr/bin

# Signal handlers
trap 'reboot -f' SIGTERM
trap 'poweroff -f' SIGINT

# Mount essential filesystems
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev 2>/dev/null || true
mount -t tmpfs tmpfs /tmp
mount -t tmpfs tmpfs /var

echo "[init] System initialized successfully"
# ... launch shell
```

---

#### 3. Bootloader Enhancement (Optional)
Consider upgrading from Syslinux to GRUB2 for more features and flexibility:
- Better timeout and boot menu handling
- Support for more filesystem types
- Better error messages
- Easier kernel parameter customization

Or enhance Syslinux configuration with timeouts and better labels.

---

### **Phase 2: Features & Functionality** (Short-term)

#### 4. Networking Support
Enable TCP/IP networking for connectivity and remote management.

**What to add:**
- Kernel: `CONFIG_NETWORKING`, `CONFIG_INET`, `CONFIG_NET_CORE`
- BusyBox: `ip`, `ifconfig`, `ping`, `wget`, `telnet` applets
- Optional: DHCP client (`udhcpc` from BusyBox)

**Benefits:**
- Remote access and management
- Download files from network
- Essential for real deployments

---

#### 5. Persistent Storage Support
Modify boot image for permanent data storage:
- Partition 1: FAT boot partition (kernel + initramfs)
- Partition 2: EXT4 root partition (for user data and applications)

**Benefits:**
- User data persistence across reboots
- Ability to install packages post-boot
- Production-ready setup
- Separate boot and root filesystems

**Implementation:**
```bash
# Create a 200MB disk with:
# - 50MB FAT partition (boot)
# - 150MB EXT4 partition (root)
dd if=/dev/zero of=disk.img bs=1M count=200
parted disk.img mklabel msdos
parted disk.img mkpart primary fat32 1MiB 51MiB
parted disk.img mkpart primary ext4 51MiB 100%
```

---

#### 6. Package Manager (Optional but Powerful)
Add lightweight package management for post-boot software installation.

**Lightweight options:**
- **opkg** - Used by OpenWRT, small footprint (~500KB)
- **apk** - Alpine Linux package manager, very minimal (~5MB)

**Benefits:**
- Install tools without rebuilding image
- Easier updates and maintenance
- Ecosystem of pre-built packages

---

#### 7. SSH Server Support
Add secure remote access capability.

**Lightweight SSH options:**
- **Dropbear** - ~200KB, minimal dependencies
- **Busybox built-in sshd** - If configured

**Benefits:**
- Headless system management
- Remote scripting and automation
- Essential for IoT/embedded deployments

---

### **Phase 3: Production Ready** (Long-term)

#### 8. Secure Boot & Verification
- Sign kernel and initramfs with cryptographic keys
- Implement measured boot with TPM
- Verify rootfs integrity before mount

---

#### 9. Performance Optimization
- Profile actual boot times
- Use `dracut` for dynamic initramfs generation
- Implement boot caching and preloading
- Monitor memory usage and optimize

---

#### 10. Automated Testing & Validation
Add automated tests using QEMU:
- Boot time benchmarks
- Kernel panic recovery testing
- Network connectivity tests
- Stress testing under load

---

### **Quick Wins** (Implement These Now - 30 minutes)

1. **Create a Makefile**
```makefile
.PHONY: build boot clean

build:
	bash scripts/build.sh

boot-direct:
	qemu-system-x86_64 -m 512M -kernel bootable/bzImage \
	  -initrd bootable/init.cpio -append "console=ttyS0 init=/init" -nographic

boot-img:
	qemu-system-x86_64 -m 512M -drive format=raw,file=bootable/boot.img \
	  -boot c -serial stdio -nographic

clean:
	rm -rf bootable/linux bootable/busybox bootable/initramfs
	rm -f bootable/bzImage bootable/init.cpio bootable/boot.img
```

2. **Add `.gitignore` entries**
```
bootable/linux/
bootable/busybox/
bootable/initramfs/
bootable/mnt/
*.o
*.ko
```

3. **Clean up stale files**
```bash
rm -rf bootable/mnt/
```

4. **Add kernel config template**
Create `kernel/.config.minimal` in the repo for reproducible builds

---

### **Recommended Implementation Order**

1. ✅ Quick Wins (Makefile, .gitignore) - 15 min
2. ⭐ Kernel Optimization - 1-2 hours (biggest impact)
3. ⭐ Enhanced Init Script - 30 min
4. ⭐ Persistent Storage - 2-3 hours
5. Networking Support - 1 hour
6. SSH/Dropbear - 1-2 hours
7. Package Manager - 2-3 hours

---

## Notes

- The default serial console is `ttyS0` for easy QEMU access
- The initramfs provides a minimal shell and attempts to power off/reboot cleanly
- You can further customize the build and init script as needed
- All enhancements are optional; the current setup is fully functional as-is

---

For troubleshooting or further customization, see the comments in `scripts/build.sh`.