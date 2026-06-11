# Recovering a T99W373 with a missing MIBIB partition table

This note covers a hard-brick case where the T99W373 is still visible as
Qualcomm 9008/EDL, but the NAND partition table inside `mibib` has been wiped or
physically damaged.

In this state, normal `edl` commands such as `ws`, `es`, `e`, and `qfil` can
silently stop before doing useful work, because recent `bkerler/edl` versions try
to read the NAND partition table before every write/erase operation.

## Symptom

The module is detected in EDL, the firehose loader starts, but commands abort
after a partition-table scan:

```text
Nand storage detected.
Scanning for partition table ...
Couldn't find partition table, but command "rs" might still work !
```

On affected `edl` builds, this path exits with status `0`, so the command can
look successful even though nothing was written.

## Why this happens

`firehose.py:get_gpt()` scans NAND for the MIBIB partition table magic. On a
device with an erased table, the scan fails. Some `edl` versions then call
`sys.exit(0)` from inside `get_gpt()`.

That is fatal for recovery because `getlunsize()` calls `get_gpt()` before write
and erase operations. Raw sector writes do not need a partition table, but the
pre-flight scan prevents them from running.

## Required local edl patch

Patch `edlclient/Library/firehose.py` so a failed NAND partition-table scan
returns cleanly instead of exiting the process.

```diff
diff --git a/edlclient/Library/firehose.py b/edlclient/Library/firehose.py
--- a/edlclient/Library/firehose.py
+++ b/edlclient/Library/firehose.py
@@
             else:
                 self.error("Couldn't find partition table, but command \"rs\" might still work !")
-                sys.exit(0)
+                return None, None
             return None, None
```

After this change, raw sector operations such as `ws` and `es` can still run
even when no usable partition table is present.

## Restoring the minimum partition table

Use the firehose loader and raw sector writes. These commands assume they are run
from the `firmware/` directory.

```bash
edl ws 640 mibib.bin --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
edl ws 0 sbl.bin --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
```

Sector `640` is the start of `mibib` on this layout. Once `mibib.bin` is written
back, `edl printgpt` should show the NAND partition table again:

```bash
edl printgpt --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
```

At that point the normal restore path can be used again.

## Full clean rewrite after the table is back

If the device was stuck in a reboot loop, it can help to erase `boot` and
`recovery` first so the device remains in EDL long enough to finish the write:

```bash
edl e boot --loader prog_firehose_lite.elf
edl e recovery --loader prog_firehose_lite.elf
```

After `mibib` is restored and `printgpt` works, rewrite the firmware with QFIL or
with explicit per-partition erase/write commands.

Example QFIL pass:

```bash
edl qfil rawprogram_nand_p4K_b256K.xml patch_p4K_b256K.xml . --loader prog_firehose_lite.elf --memory=NAND
```

If large UBI partitions had stale contents, erase them first and then write the
full images:

```bash
edl es 16512 27456 --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
edl ws 16512 NON-HLOS.ubi --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096

edl es 44800 2944 --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
edl ws 44800 recovery.img --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096

edl es 84864 12288 --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
edl ws 84864 recoveryfs.ubi --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096

edl es 98432 32640 --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
edl ws 98432 sysfs.ubi --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096

edl ws 13312 boot.img --loader prog_firehose_lite.elf --memory=NAND --sectorsize=4096
```

## Important note about efs2 and manudata

Do not blindly write an `efs2.bin` pulled through this loader.

In the recovered case, loader-read `efs2` dumps contained `0xEE` in erased/gap
areas where a clean NAND image expects `0xFF`. Rewriting that dump back to `efs2`
can make the modem fail again because the image is not a faithful writable
backup.

For this recovery package, treat `manudata.bin` as the safe identity/calibration
carrier. It contains the usable backup data needed for recovery, while the
loader-pulled `efs2.bin` should not be restored unless it has been independently
validated and normalized.

Recommended rule:

- write `manudata.bin` from the known-good backup/package;
- do not write loader-pulled `efs2.bin` if it contains `0xEE` holes;
- preserve or rebuild `efs2` from a verified source only.

## Confirmed recovery result

This procedure was used to recover a T99W373 that was reboot-looping in EDL
because the MIBIB partition table had been physically wiped. After patching
`edl`, raw-writing `mibib.bin` to sector `640`, restoring the firmware, and
writing clean `manudata.bin`, the module booted again.
