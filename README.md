# linux-minimal

# Prerequireties
* Machine that can run docker
* qemu-system-x86_64

## Description

The purpose of this repository is to build a minimalist linux distro from scratch without using the Yocto/OE build system, Buildroot or any other specific build system.

## Getting started
1. Retrei


docker run -dit \
  --privileged \
  --name linux-minimal \
  --mount type=bind,source=/home/linuxdev/linux-poc/linux-minimal,target=/workspace \
  mohamedlaminek/ubuntu-for-linux-minimal:22.04 \
  tail -f /dev/null

On the container:
cd /workspace/


sudo apt install qemu-system-x86