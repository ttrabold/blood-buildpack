# shellcheck shell=bash
# Dependencies this buildpack installs. Change a version and its checksum together.

DEFAULT_BLOOD_VERSION=0.0.26

# Checksums for Blood releases that this buildpack pins, one "version sha256" per line. Any other
# version is checked against the SHA256SUMS.txt that Blood publishes next to the archive.
BLOOD_SHA256S='
0.0.26 48d8559540831112ae35d5699db990eec5176566eee8e3ac29505fd34e62c1e6
'

BLOOD_RELEASES=https://github.com/anomalyco/blood/releases/download

# Blood needs Clang 16 or newer to compile and link. The Cloud Foundry stacks have GCC but no Clang.
# This is LLVM's own build for Ubuntu 22.04 (cflinuxfs4), which also runs on 24.04 (cflinuxfs5).
CLANG_VERSION=17.0.6
CLANG_URL=https://github.com/llvm/llvm-project/releases/download/llvmorg-17.0.6/clang+llvm-17.0.6-x86_64-linux-gnu-ubuntu-22.04.tar.xz
CLANG_SHA256=884ee67d647d77e58740c1e645649e29ae9e8a6fe87c1376be0f3a30f3cc9ab3
