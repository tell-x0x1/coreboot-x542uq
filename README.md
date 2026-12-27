# coreboot-x542uq

coreboot with EDK2 payload ported to ASUS VivoBook 15 X542UQ (Kaby Lake-U, ITE IT8995 EC, 8 MiB flash), as a collection of patches on a pinned upstream.

Not upstream.

- GPIO settings taken from vendor BIOS 311.
- EC addresses from EC firmware F0KL2301.X542UQ.005.
- No Boot Guard on the tested unit: the booted image has the stock descriptor and ME.

## Status

Debian 13 successfully boots from disk. No problems detected.

| | |
|---|---|
| Works | screen, keyboard, touchpad, USB, Wi-Fi, webcam, battery, lid, fan, suspend (S3) |
| Left out | sound, GeForce (not powered) |
| Not tested | HDMI, Ethernet, anything not listed |

## Patches

| Patch | Content |
|---|---|
| `01-board` | Memory, GPIOs, panel and HDMI (libgfxinit), USB, SATA, PCIe, touchpad, S3, flash layout with the EC area |
| `02-ec-setup` | Fan lock-out fix, boot-complete and sleep notices to the EC, EC events as ACPI queries |
| `03-ec-acpi` | Battery, AC adapter, lid, Fn keys |
| `04-setup-menu-webcam` | Webcam switch in the setup menu |
| `05-power-button-smi-off` | Workaround: power-button SMI is not armed. Changes `soc/intel/skylake/pmc.c` |

## Flash layout

| Offset | Size | Region | Content |
|---|---|---|---|
| `0x000000` | 4 KiB | `SI_DESC` | Descriptor, from the stock dump, unchanged |
| `0x001000` | 2044 KiB | `SI_ME` | ME, from the stock dump |
| `0x200000` | 128 KiB | `EC` | EC firmware, from the stock dump |
| `0x220000` | 64 KiB | `RW_MRC_CACHE` | Memory training data |
| `0x230000` | 512 KiB | `SMMSTORE` | UEFI variables |
| `0x2f0000` | 512 B | `FMAP` | |
| `0x300000` | 5 MiB | `COREBOOT` | CBFS |

The vendor keeps the EC firmware in the first 128 KiB of the BIOS region. The build stops if `ec.bin` is missing.

## Files from the stock firmware

Not in this repository. All four go into one folder.

From a full dump (`stock.bin`, 8 MiB) of the flash chip with the vendor firmware:

    ifdtool -x stock.bin        # flashregion_0_flashdescriptor.bin, flashregion_2_intel_me.bin
    dd if=stock.bin of=ec.bin bs=64K skip=32 count=2

From Linux running on the vendor firmware (the number can be 1 instead of 0):

    sudo cat /sys/kernel/debug/dri/0/i915_vbt > data.vbt

Alternatively, `data.vbt` should be extractable from bios dump with UEFITool.

## Build

    ./build.sh BLOBS [WORK]

`build.sh` fetches coreboot at the commit in `pins`, applies the patches, checks that the tree is the pinned commit plus these patches, and builds with `defconfig`. The EDK2 payload (MrChromebox) is pinned in `defconfig`. Result: `WORK/coreboot/build/coreboot.rom`, 8 MiB.

It needs coreboot's cross compiler with Ada (`make crossgcc-i386` in the tree, with GNAT installed on the host).

## Flash

Use a Pi Pico running pico-serprog and a clip on the flash chip, with AC and battery disconnected.

    P=serprog:dev=/dev/ttyACM0:115200

Before the first write, read the vendor firmware twice and keep it:

    flashrom -p $P -r stock.bin
    flashrom -p $P -r stock2.bin
    cmp stock.bin stock2.bin

First write, whole chip:

    flashrom -p $P -w coreboot.rom

On a machine that already runs this layout, write only the `COREBOOT` region, so the firmware settings stay:

    flashrom -p $P --fmap-file coreboot.rom -i COREBOOT -w coreboot.rom

If flashrom lists several matching chips, add `-c NAME` with the name printed on the chip.
