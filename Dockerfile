FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# Use root for package installation
USER root

# Update system
RUN apt-get update && apt-get -y upgrade

RUN apt-get install -y \
    bzip2 \
    file \
    git \
    nano \
    vim \
    make \
    gcc \
    libncurses-dev \
    flex \
    bison \
    bc \
    cpio \
    libelf-dev \
    libssl-dev \
    syslinux \
    dosfstools \
    mtools \
    curl \
    wget \
    autoconf \
    automake \
    pkg-config \
    && rm -rf /var/lib/apt/lists/*