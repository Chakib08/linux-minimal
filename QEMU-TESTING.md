# QEMU Testing Guide

## Quick Start

### 1. Build the minimal Linux distro
```bash
bash scripts/build.sh
```

### 2. Start QEMU
```bash
# Method 1: Direct Kernel Boot (Recommended - Fastest)
qemu-system-x86_64 \
  -kernel boot/bzImage \
  -initrd boot/init.cpio \
  -append "console=ttyS0 root=/dev/ram0 rw" \
  -m 512 \
  -smp 2 \
  -nographic \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-net-pci,netdev=net0

# Or use the helper script
bash scripts/run-qemu.sh
```

### 3. Test SSH (in another terminal)
```bash
# Wait for system to boot (~10-15 seconds), then:
bash scripts/test-ssh.sh

# Or manually:
ssh -o StrictHostKeyChecking=no -p 2222 root@127.0.0.1
```

## QEMU Parameters Explained

| Parameter | Purpose |
|-----------|---------|
| `-kernel` | Path to compiled Linux kernel |
| `-initrd` | Path to initramfs (contains BusyBox + init) |
| `-append` | Kernel command-line arguments |
| `-m 512` | RAM size (512 MB) |
| `-smp 2` | Number of CPU cores |
| `-nographic` | Disable GUI, use serial console |
| `-netdev user,id=net0` | User-mode networking (NAT) |
| `hostfwd=tcp:127.0.0.1:2222-:22` | Port forwarding: localhost:2222 → guest:22 |
| `-device virtio-net-pci,netdev=net0` | Virtual network adapter |

## What to Expect

### Boot Output
```
[INFO] Starting QEMU with minimal Linux distro...
[INFO] Boot image: /path/to/boot.img
[INFO] Kernel: /path/to/bzImage
...
```

### System Boot (inside QEMU)
```
Linux version 6.x.x (root@...) ...
...
[INIT] Mounting filesystems...
[INIT] Configuring network...
[INIT] Starting Dropbear SSH server on port 22...
[INIT] System ready - entering shell
```

### SSH Connection
```bash
$ ssh -p 2222 root@127.0.0.1
root@minimal:~# uname -a
Linux minimal 6.x.x #1 SMP ... x86_64 GNU/Linux

root@minimal:~# ifconfig
eth0: flags=UP,BROADCAST,RUNNING ...

root@minimal:~# ps aux
PID   USER     COMMAND
  1   root     /bin/sh /init
  XX  root     /usr/sbin/dropbear -R -F -P 22
  XX  root     -sh
```

## Methods to Boot

### Method 1: Direct Kernel Boot (⭐ Recommended)
Loads kernel and initramfs separately - **Fastest**, best for development/testing.

```bash
qemu-system-x86_64 \
  -kernel boot/bzImage \
  -initrd boot/initramfs.cpio.gz \
  -append "console=ttyS0 root=/dev/ram0 rw" \
  -m 512 -smp 2 -nographic \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-net-pci,netdev=net0
```

### Method 2: FAT Boot Image
Uses Syslinux bootloader with FAT-formatted disk image - More realistic, mimics physical hardware boot.

```bash
qemu-system-x86_64 \
  -drive file=boot/boot.img,format=raw,if=ide \
  -m 512 -smp 2 -nographic \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-net-pci,netdev=net0
```

## Keyboard Shortcuts in QEMU

| Shortcut | Action |
|----------|--------|
| `Ctrl+A X` | Exit QEMU |
| `Ctrl+A C` | Switch to QEMU monitor |
| `Ctrl+D` | EOF (exit shell) |

## Stopping the System

### Method 1: Graceful Shutdown (inside SSH)
```bash
ssh -p 2222 root@127.0.0.1
root@minimal:~# poweroff
```

### Method 2: Interrupt (inside QEMU console)
```
Ctrl+A X
```

### Method 3: Kill QEMU Process
```bash
killall qemu-system-x86_64
```

## Networking

The system uses **User-Mode Networking** (NAT):
- Guest can reach host via `10.0.2.2`
- Guest can reach external networks if host has internet
- Host can reach guest via forwarded ports (e.g., 2222 for SSH)

### Inside the system:
```bash
root@minimal:~# ping 8.8.8.8        # External DNS
root@minimal:~# wget http://example.com  # Download files
root@minimal:~# ifconfig eth0       # Check network status
```

## Troubleshooting

### SSH connection refused
**Problem**: `Connection refused: 127.0.0.1:2222`  
**Solution**: System hasn't finished booting yet, wait 10-15 seconds and try again

### QEMU won't start
**Problem**: `Could not find bzImage`  
**Solution**: Run `bash scripts/build.sh` first to generate the kernel and initramfs

### Slow performance
**Problem**: QEMU running slowly  
**Solution**: Add `-enable-kvm` flag if KVM is available on host:
```bash
qemu-system-x86_64 ... -enable-kvm ...
```

### Network not working in guest
**Problem**: `ifconfig` shows no IP  
**Solution**: DHCP client should run automatically, check with:
```bash
root@minimal:~# ps aux | grep udhcpc
root@minimal:~# ip addr show
```

## Performance Tips

1. **Enable KVM** (if available):
   ```bash
   qemu-system-x86_64 ... -enable-kvm -cpu host ...
   ```

2. **Increase CPU cores**:
   ```bash
   -smp 4    # 4 cores instead of 2
   ```

3. **Increase RAM**:
   ```bash
   -m 1024   # 1GB instead of 512MB
   ```

## Testing Different Scenarios

### Test network throughput
```bash
# Inside QEMU, download a large file
root@minimal:~# wget http://speedtest.example.com/largefile
```

### Test SSH file transfer
```bash
# From host, copy file to guest
scp -P 2222 localfile.txt root@127.0.0.1:/tmp/

# From host, copy file from guest
scp -P 2222 root@127.0.0.1:/etc/passwd ./guest-passwd.txt
```

### Test persistent operations
```bash
# Write to tmpfs (lost on reboot)
root@minimal:~# echo "test" > /tmp/testfile

# Create symlinks
root@minimal:~# ln -s /etc/passwd /tmp/link
```

## Next Steps

1. Verify SSH is working with `bash scripts/test-ssh.sh`
2. Test file transfer with `scp -P 2222 root@127.0.0.1:/etc/hostname ./`
3. Explore BusyBox utilities: `root@minimal:~# help` (shows all available commands)
4. Monitor system: `root@minimal:~# top` or `ps aux`
