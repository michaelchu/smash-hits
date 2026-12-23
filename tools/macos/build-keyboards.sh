#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
clang -fobjc-arc -Wall -O2 -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 \
    tools/macos/keyboards.m -framework AppKit -framework IOKit -o "${1:-build/SmashKeyboards}"
