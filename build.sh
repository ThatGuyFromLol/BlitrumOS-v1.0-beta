#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# BLITRUM OS - UEFI ONLY BUILD SYSTEM
# =============================================================================
#
# Architecture : x86-64
# Boot         : UEFI
#
# Output:
#   build/EFI/BOOT/BOOTX64.EFI
#   build/Blitrum/kernel.bin
#
# Kernel load address:
#   0x00100000
#
# IMPORTANT:
#
#   Kernel .bss MUST be physically present in kernel.bin.
#
#   The UEFI loader allocates memory according to kernel.bin size.
#   Therefore the raw kernel image must include the complete zero-filled
#   .bss region.
#
# Legacy BIOS boot is NOT built.
#
# =============================================================================

ROOT="$(cd "$(dirname "$0")" && pwd)"

BUILD="$ROOT/build"
OBJ="$BUILD/obj"

EFI_DIR="$BUILD/EFI/BOOT"
BLITRUM_DIR="$BUILD/Blitrum"

KERNEL_ELF="$BUILD/kernel.elf"
KERNEL_BIN="$BLITRUM_DIR/kernel.bin"
BOOT_EFI="$EFI_DIR/BOOTX64.EFI"

NASM="${NASM:-nasm}"
LD="${LD:-ld.lld}"
OBJCOPY="${OBJCOPY:-llvm-objcopy}"
LLD_LINK="${LLD_LINK:-lld-link}"
PYTHON3="${PYTHON3:-python3}"

# =============================================================================
# DIRECTORIES
# =============================================================================

rm -rf "$OBJ"

mkdir -p "$OBJ"
mkdir -p "$EFI_DIR"
mkdir -p "$BLITRUM_DIR"

# =============================================================================
# TOOLCHAIN CHECK
# =============================================================================

command -v "$NASM" >/dev/null 2>&1 || {
    echo "ERROR: NASM not found: $NASM"
    exit 1
}

command -v "$LD" >/dev/null 2>&1 || {
    echo "ERROR: linker not found: $LD"
    exit 1
}

command -v "$OBJCOPY" >/dev/null 2>&1 || {
    echo "ERROR: objcopy not found: $OBJCOPY"
    exit 1
}

command -v "$LLD_LINK" >/dev/null 2>&1 || {
    echo "ERROR: lld-link not found: $LLD_LINK"
    exit 1
}

command -v "$PYTHON3" >/dev/null 2>&1 || {
    echo "ERROR: Python 3 not found: $PYTHON3"
    exit 1
}

echo
echo "============================================================"
echo " BLITRUM OS - UEFI ONLY BUILD"
echo "============================================================"
echo

# =============================================================================
# HELPERS
# =============================================================================

compile_elf64()
{
    local SRC="$1"
    local OUT="$2"

    echo "[NASM ELF64] $SRC"

    "$NASM" \
        -f elf64 \
        "$ROOT/$SRC" \
        -o "$OUT"
}

compile_efi()
{
    local SRC="$1"
    local OUT="$2"

    echo "[NASM WIN64] $SRC"

    "$NASM" \
        -f win64 \
        "$ROOT/$SRC" \
        -o "$OUT"
}

# =============================================================================
# 1. UEFI BOOTLOADER
# =============================================================================

echo
echo "[1/4] Building UEFI bootloader..."
echo

compile_efi \
    "Bootloders/uefi_boot.asm" \
    "$OBJ/uefi_boot.o"

"$LLD_LINK" \
    /subsystem:efi_application \
    /entry:_start \
    /machine:x64 \
    /nodefaultlib \
    /out:"$BOOT_EFI" \
    "$OBJ/uefi_boot.o"

if [ ! -f "$BOOT_EFI" ]; then
    echo "ERROR: BOOTX64.EFI was not created."
    exit 1
fi

echo "[OK] $BOOT_EFI"

# =============================================================================
# 2. KERNEL OBJECTS
# =============================================================================

echo
echo "[2/4] Building kernel objects..."
echo

# -----------------------------------------------------------------------------
# CORE
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/gdt.asm" \
    "$OBJ/gdt.o"

compile_elf64 \
    "Tools/idt.asm" \
    "$OBJ/idt.o"

# -----------------------------------------------------------------------------
# SERIAL / TIMER
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/serial.asm" \
    "$OBJ/serial.o"

compile_elf64 \
    "Tools/pit_timer.asm" \
    "$OBJ/pit_timer.o"

# -----------------------------------------------------------------------------
# MEMORY
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/ppm.asm" \
    "$OBJ/ppm.o"

# -----------------------------------------------------------------------------
# ACPI / APIC
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/acpi.asm" \
    "$OBJ/acpi.o"

compile_elf64 \
    "Tools/lapic.asm" \
    "$OBJ/lapic.o"

compile_elf64 \
    "Tools/ioapic.asm" \
    "$OBJ/ioapic.o"

# -----------------------------------------------------------------------------
# PCI / STORAGE
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/pci_dyski.asm" \
    "$OBJ/pci_dyski.o"

compile_elf64 \
    "Tools/ahci.asm" \
    "$OBJ/ahci.o"

compile_elf64 \
    "Tools/tgfs_vfs.asm" \
    "$OBJ/tgfs_vfs.o"

# -----------------------------------------------------------------------------
# USB / HID
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/usb_controller.asm" \
    "$OBJ/usb_controller.o"

compile_elf64 \
    "Tools/usb_interrupts.asm" \
    "$OBJ/usb_interrupts.o"

compile_elf64 \
    "Tools/xhci.asm" \
    "$OBJ/xhci.o"

compile_elf64 \
    "Tools/hid_parser.asm" \
    "$OBJ/hid_parser.o"

# -----------------------------------------------------------------------------
# SCHEDULER / MULTICORE
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/custom_sceduler.asm" \
    "$OBJ/custom_sceduler.o"

compile_elf64 \
    "Tools/multicore_legacy.asm" \
    "$OBJ/multicore_legacy.o"

# -----------------------------------------------------------------------------
# GUI / VIDEO
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/gui_hdr.asm" \
    "$OBJ/gui_hdr.o"

compile_elf64 \
    "Tools/gui_men.asm" \
    "$OBJ/gui_men.o"

compile_elf64 \
    "Tools/video_gop.asm" \
    "$OBJ/video_gop.o"

compile_elf64 \
    "Tools/simd_argb-64.asm" \
    "$OBJ/simd_argb-64.o"

# -----------------------------------------------------------------------------
# AUDIO
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/audio_hca.asm" \
    "$OBJ/audio_hca.o"

compile_elf64 \
    "Tools/audio_ac97.asm" \
    "$OBJ/audio_ac97.o"

# -----------------------------------------------------------------------------
# SHELL / BSOD
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/shell.asm" \
    "$OBJ/shell.o"

compile_elf64 \
    "Tools/desktop.asm" \
    "$OBJ/desktop.o"

compile_elf64 \
    "Tools/bosd.asm" \
    "$OBJ/bosd.o"

# -----------------------------------------------------------------------------
# AHS-TUS / SECURITY / UPDATE
# -----------------------------------------------------------------------------

compile_elf64 \
    "Tools/ahs-tus.asm" \
    "$OBJ/ahs-tus.o"

compile_elf64 \
    "Tools/malicious_check.asm" \
    "$OBJ/malicious_check.o"

compile_elf64 \
    "Tools/update_loader.asm" \
    "$OBJ/update_loader.o"

# -----------------------------------------------------------------------------
# MAIN KERNEL
# -----------------------------------------------------------------------------

compile_elf64 \
    "Kernel/Kernel.asm" \
    "$OBJ/kernel.o"

echo
echo "[OK] All kernel objects built."

# =============================================================================
# 3. LINK KERNEL
# =============================================================================

echo
echo "[3/4] Linking kernel..."
echo

"$LD" \
    -m elf_x86_64 \
    -T "$ROOT/linker.ld" \
    -nostdlib \
    -static \
    -o "$KERNEL_ELF" \
    "$OBJ/kernel.o" \
    "$OBJ/gdt.o" \
    "$OBJ/idt.o" \
    "$OBJ/serial.o" \
    "$OBJ/pit_timer.o" \
    "$OBJ/ppm.o" \
    "$OBJ/acpi.o" \
    "$OBJ/lapic.o" \
    "$OBJ/ioapic.o" \
    "$OBJ/pci_dyski.o" \
    "$OBJ/ahci.o" \
    "$OBJ/tgfs_vfs.o" \
    "$OBJ/usb_controller.o" \
    "$OBJ/usb_interrupts.o" \
    "$OBJ/xhci.o" \
    "$OBJ/hid_parser.o" \
    "$OBJ/custom_sceduler.o" \
    "$OBJ/multicore_legacy.o" \
    "$OBJ/gui_hdr.o" \
    "$OBJ/gui_men.o" \
    "$OBJ/video_gop.o" \
    "$OBJ/simd_argb-64.o" \
    "$OBJ/audio_hca.o" \
    "$OBJ/audio_ac97.o" \
    "$OBJ/shell.o" \
    "$OBJ/desktop.o" \
    "$OBJ/bosd.o" \
    "$OBJ/ahs-tus.o" \
    "$OBJ/malicious_check.o" \
    "$OBJ/update_loader.o"

if [ ! -f "$KERNEL_ELF" ]; then
    echo "ERROR: kernel.elf was not created."
    exit 1
fi

echo "[OK] Kernel linked:"
echo "     $KERNEL_ELF"

# =============================================================================
# 4. ELF -> RAW BINARY
# =============================================================================
#
# CRITICAL:
#
# The linker creates .bss as SHT_NOBITS.
#
# A normal:
#
#   llvm-objcopy -O binary kernel.elf kernel.bin
#
# can omit the physical .bss contents.
#
# The kernel however contains important runtime structures in .bss:
#
#   - xHCI DCBAA
#   - xHCI command ring
#   - xHCI event ring
#   - ERST
#   - other kernel state
#
# Therefore convert .bss into an allocated/loadable/contents section
# before producing the raw binary.
#
# The resulting bytes are zero-filled and become part of kernel.bin.
#
# This means:
#
#   kernel_size
#       |
#       +--> includes .text
#       +--> includes .rodata
#       +--> includes .data
#       +--> includes .bss
#
# UEFI therefore allocates enough physical pages for the COMPLETE kernel.
#
# =============================================================================

echo
echo "[4/4] Creating raw kernel.bin..."
echo

"$OBJCOPY" \
    --set-section-flags .bss=alloc,load,contents \
    -O binary \
    "$KERNEL_ELF" \
    "$KERNEL_BIN"

if [ ! -f "$KERNEL_BIN" ]; then
    echo "ERROR: kernel.bin was not created."
    exit 1
fi

KERNEL_SIZE=$(stat -c%s "$KERNEL_BIN" 2>/dev/null || wc -c < "$KERNEL_BIN")

if [ "$KERNEL_SIZE" -eq 0 ]; then
    echo "ERROR: kernel.bin is empty."
    exit 1
fi

echo "[OK] $KERNEL_BIN"
echo "     Size: $KERNEL_SIZE bytes"

# =============================================================================
# TGFS DESKTOP TEST DISK
# =============================================================================

echo
echo "Creating TGFS desktop test files..."
echo

SAMPLE_DIR="$BUILD/Samples"
TEST_DISK="$BLITRUM_DIR/test-data.img"

mkdir -p "$SAMPLE_DIR"

"$PYTHON3" "$ROOT/Tools/create_sample_media.py" "$SAMPLE_DIR"
"$PYTHON3" "$ROOT/Tools/tgfs_writer.py" create "$TEST_DISK" 16
"$PYTHON3" "$ROOT/Tools/tgfs_writer.py" add "$TEST_DISK" "$SAMPLE_DIR/README.TXT" 1 64
"$PYTHON3" "$ROOT/Tools/tgfs_writer.py" add "$TEST_DISK" "$SAMPLE_DIR/NOTES.TXT" 2 64
"$PYTHON3" "$ROOT/Tools/tgfs_writer.py" add "$TEST_DISK" "$SAMPLE_DIR/COLOR.BMP" 3 8
"$PYTHON3" "$ROOT/Tools/tgfs_writer.py" add "$TEST_DISK" "$SAMPLE_DIR/TONE440.WAV" 4 16
"$PYTHON3" "$ROOT/Tools/tgfs_writer.py" add "$TEST_DISK" "$SAMPLE_DIR/TONE880.WAV" 5 16
"$PYTHON3" "$ROOT/Tools/tgfs_writer.py" add "$TEST_DISK" "$SAMPLE_DIR/DEMO.BMV" 6 32

# =============================================================================
# FINAL VALIDATION
# =============================================================================

echo
echo "============================================================"
echo " BLITRUM OS BUILD COMPLETE"
echo "============================================================"
echo
echo "Bootloader:"
echo "  EFI/BOOT/BOOTX64.EFI"
echo
echo "Kernel:"
echo "  Blitrum/kernel.bin"
echo
echo "TGFS desktop test disk:"
echo "  Blitrum/test-data.img"
echo
echo "Kernel load address:"
echo "  0x00100000"
echo
echo "Kernel image:"
echo "  .text   = INCLUDED"
echo "  .rodata = INCLUDED"
echo "  .data   = INCLUDED"
echo "  .bss    = INCLUDED + ZERO FILLED"
echo
echo "Memory architecture:"
echo "  PMM     = EFI memory map"
echo "  Kernel  = fully allocated image"
echo "  .bss    = physically present in kernel.bin"
echo
echo "Interrupt architecture:"
echo "  ACPI   : ENABLED"
echo "  LAPIC  : PRIMARY"
echo "  IOAPIC : DEVICE IRQ ROUTING"
echo "  PIC    : LEGACY ONLY"
echo "  PIT    : FALLBACK ONLY"
echo
echo "Scheduler timer:"
echo "  LAPIC Timer"
echo "  Default target: 500 us"
echo
echo "============================================================"