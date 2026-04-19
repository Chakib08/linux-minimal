# Get linux kernel src code
git clone --depth 1 https://github.com/torvalds/linux.git
# Compile linux kernel
make defconfig # make menuconfig for interactive menu
make -j$(nproc)
# Create boot dir and copy bzImage
mkdir -p boot
cp arch/x86/boot/bzImage boot/

git clone --depth 1 https://git.busybox.net/busybox
make defconfig # make menuconfig for interactive menu
sed -i 's/# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config
make -j$(nproc)

cd boot
mkdir -p initramfs
cd busybox
make CONFIG_PREFIX=../boot/initramfs install

cd boot/initramfs/
touch init
echo '#!/bin/sh' >> init
echo "/bin/sh" >> init
rm -rf linuxrc;
chmod +x init
find . | cpio -o -H newc > ../init.cpio

cd boot
dd if=/dev/zero of=boot bs=1M count=50
mkfs -t fat boot
syslinux boot
mkdir mount-dir
mount boot mount-dir
cp bzImage init.cpio mount-dir
umount mount-dir