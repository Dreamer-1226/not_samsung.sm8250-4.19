#!/bin/bash

SECONDS=0

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

KERNEL_DIR="$(pwd)"
DEVICE="$1"

TC_DIR="$KERNEL_DIR/tc/cpullvm-23.1.0"
OUT_DIR="$KERNEL_DIR/out/$DEVICE"

BOOT_DIR="$OUT_DIR/arch/arm64/boot"
AK3_DIR="$KERNEL_DIR/AnyKernel3"

ZIPNAME="FusionX-$DEVICE-$(date '+%Y%m%d-%H%M').zip"

# ===== Defconfigs =====

DEFCONFIG="vendor/kona-perf_defconfig \
vendor/samsung/kona-sec-common.config \
vendor/samsung/${DEVICE}.config \
vendor/not/ksu.config \
vendor/not/localversion.config \
vendor/not/droidspace.config \
vendor/not/sdclang.config"

# ===== Toolchain =====

export PATH="$TC_DIR/bin:$PATH"

if ! [ -d "$TC_DIR" ]; then
    echo -e "${RED}cpullvm-23.1.0 toolchain not found!${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Toolchain:${NC}"
clang --version | head -1

# ===== Submodules =====

git submodule update --init --recursive

# ===== MAKE ARGS =====

MAKE_ARGS=(
    -j"$(nproc --all)"
    HOSTCC=/usr/bin/gcc
    HOSTCXX=/usr/bin/g++
    O="$OUT_DIR"
    ARCH=arm64
    CC=clang
    LD=ld.lld
    LD_COMPAT=ld.lld
    AS=llvm-as
    AR=llvm-ar
    NM=llvm-nm
    OBJCOPY=llvm-objcopy
    OBJDUMP=llvm-objdump
    STRIP=llvm-strip
    CROSS_COMPILE=aarch64-linux-gnu-
    CROSS_COMPILE_ARM32=arm-linux-gnueabi-
    LLVM=1
    LLVM_IAS=1
    KCFLAGS="-Wno-pointer-sign \
             -Wno-unused-function \
             -Wno-unused-variable \
             -Wno-pointer-to-enum-cast \
             -Wno-int-conversion"
)

# ===== Clean =====

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

# ===== Generate Config =====

echo -e "\n${YELLOW}Generating kernel config...${NC}\n"

make "${MAKE_ARGS[@]}" $DEFCONFIG
make "${MAKE_ARGS[@]}" olddefconfig

# ===== Disable LTO / PGO =====

echo -e "\n${BLUE}Disabling LTO/ThinLTO/PGO...${NC}\n"

CONFIG_FILE="$OUT_DIR/.config"

sed -i '/CONFIG_LTO_CLANG/d' "$CONFIG_FILE"
sed -i '/CONFIG_THINLTO/d' "$CONFIG_FILE"
sed -i '/CONFIG_PGO_CLANG/d' "$CONFIG_FILE"
sed -i '/CONFIG_PGOUSE_CLANG/d' "$CONFIG_FILE"

cat >> "$CONFIG_FILE" << EOF
# CONFIG_LTO_CLANG is not set
# CONFIG_THINLTO is not set
# CONFIG_PGO_CLANG is not set
# CONFIG_PGOUSE_CLANG is not set
EOF

make "${MAKE_ARGS[@]}" olddefconfig

if grep -Eq '^CONFIG_(LTO|LTO_CLANG|THINLTO|PGO_CLANG|PGOUSE_CLANG)=y' "$CONFIG_FILE"; then
    echo -e "${RED}LTO/PGO configuration is still enabled:${NC}"
    grep -E '^CONFIG_(LTO|LTO_CLANG|THINLTO|PGO_CLANG|PGOUSE_CLANG)=y' "$CONFIG_FILE"
    exit 1
fi

echo -e "${GREEN}✓ LTO Disabled${NC}"

# ===== Verify =====

grep -E "LTO_CLANG|THINLTO|PGO" "$CONFIG_FILE"

# ===== Build =====

echo -e "\n${YELLOW}Starting kernel compilation...${NC}\n"

make "${MAKE_ARGS[@]}" Image
make "${MAKE_ARGS[@]}" dtbo.img

# ===== Verify Image =====

if ! [ -f "$BOOT_DIR/Image" ]; then
    echo -e "\n${RED}Build failed!${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Kernel Image built${NC}"

# ===== Generate DTB =====

echo -e "\n${BLUE}Generating DTB...${NC}"

DTB_FILES=$(find "$OUT_DIR/arch/arm64/boot/dts" -name "*.dtb" | sort)

if [ -n "$DTB_FILES" ]; then
    cat $DTB_FILES > "$BOOT_DIR/dtb"
    echo -e "${GREEN}✓ DTB generated${NC}"
else
    echo -e "${RED}No DTB files found!${NC}"
    exit 1
fi

# ===== Verify DTBO =====

if [ -f "$BOOT_DIR/dtbo.img" ]; then
    echo -e "${GREEN}✓ dtbo.img found${NC}"
else
    echo -e "${YELLOW}dtbo.img missing${NC}"
fi

# ===== Package =====

if ! [ -d "$AK3_DIR" ]; then
    echo -e "${RED}AnyKernel3 not found!${NC}"
    exit 1
fi

echo -e "\n${BLUE}Creating AnyKernel3 zip...${NC}"

cd "$AK3_DIR" || exit 1

rm -f Image dtb dtbo.img

cp "$BOOT_DIR/Image" Image
cp "$BOOT_DIR/dtb" dtb

[ -f "$BOOT_DIR/dtbo.img" ] && cp "$BOOT_DIR/dtbo.img" dtbo.img

sed -i "s/^device\.name1=.*/device.name1=$DEVICE/" anykernel.sh

zip -r9 "$KERNEL_DIR/$ZIPNAME" . \
    -x '.git/*' \
    -x 'README.md' \
    -x '*placeholder'

cd "$KERNEL_DIR"

echo
echo -e "${GREEN}Build completed!${NC}"
echo -e "${GREEN}Time: $((SECONDS / 60))m $((SECONDS % 60))s${NC}"
echo -e "${GREEN}Output: $ZIPNAME${NC}"
