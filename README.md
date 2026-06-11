# T99W373 (Snapdragon X62) Restore & Update Guide
[🇮🇹 Leggi questa guida in Italiano (README-it.md)](README-it.md)

**Requirement**: follow this guide to install [edlclient](https://github.com/1alessandro1/EDL_installation_wiki)

## ⚠️ FUNDAMENTAL PREAMBLE: EDL & TESTPOINT

If the module is in **Hard Brick** and the **Bootpoint** (short circuit to 1.8V) is used to force **9008 (EDL)** mode, the device will automatically restart after about **20 seconds**.

To stabilize the connection and avoid the forced restart, it is necessary to make the EDL mode "permanent" by making the boot incomplete. As soon as the module is recognized by the PC, immediately launch:

```bash
edl e boot --loader prog_firehose_lite.elf
edl e recovery --loader prog_firehose_lite.elf

```

By erasing these partitions, the module will no longer find a valid kernel to boot and will remain stably in **9008** mode, allowing you to perform the restore without time limits. If you experience a loop every 20s, execute the `edl qfil` command multiple times.

---

## 🛠 Flash Methods

### 1. Update Mode (Working module)

If the module is already operational, use the method based on official XML files.

**Command:**

```bash
edl qfil rawprogram_nand_p4K_b256K.xml patch_p4K_b256K.xml . --loader prog_firehose_lite.elf

```

* **Note:** If the module remains stuck in EDL after this command, proceed with the **Full Restore**.

---

### 2. Full Restore Mode (Deep Recovery)

If something else in the partition table is corrupted, use the `flash_all.sh` script.
The script executes three critical phases:

1. **Manual erase** of the boot sectors.
2. **Physical writing** of the pillars (`sbl.bin` and `mibib.bin`) via physical sectors (`ws`).
3. **Logical writing** of the remaining partitions via label (`w`).

**Important on `foxusr`:**
If you decide **NOT** to perform the total erase of the NAND (0-131072) at the start of the script, manually erase the `foxusr` partition (UBI image) to avoid conflicts:

```bash
edl e foxusr --loader prog_firehose_lite.elf

```

---

## 📂 File Structure (SDX62 Specific)

| File | Origin | Note |
| --- | --- | --- |
| `sbl.bin` | **ADB Dump** | Physical dump of sector 0 (XBL). |
| `mibib.bin` | **ADB Dump** | Physical dump of sector 640 (Partition Map). |
| `manudata.bin` | **ADB Dump** | IMEI and calibrations (VITAL). |
| `*.mbn / *.elf` | **Official** | Updated firmware. |
| `sysfs.ubi` | **Official** | System image (flash as `system`). |

---

## ⚠️ Critical Technical Notes

* **MIBIB mismatch:** Do not use the `partition_complete_...mbn` file (16KB) with the `edl ws` command. The physical dump `mibib.bin` (2.5MB) is required.
* **Missing partition table:** If `edl` exits after `Couldn't find partition table`, apply the local firehose workaround documented in [Recovering a T99W373 with a missing MIBIB partition table](docs/no-partition-table-recovery.md).
* **EFS2 Safety:** The Full NAND Erase removes the IMEI. Proceed only if you have a backup of `manudata.bin`.
* **Final Restore Sequence:**
1. Execute `flash_all.sh` to rebuild the structure.
2. Execute `edl qfil` with the XML files to align metadata and patches.
3. Execute `edl reset`.



---

*Technical document for de-brick procedures on Qualcomm SDX62 platforms.*

Written by @1alessandro1, 2026-04-21
