#!/bin/bash

# --- CONFIGURATION ---
LOADER="prog_firehose_lite.elf"

echo "-------------------------------------------------------"
echo "      ADVANCED RESTORE: T99W373 (SDX62)"
echo "-------------------------------------------------------"

# --- FULL NAND ERASE PROMPT ---
echo -n "Do you want to perform a FULL NAND ERASE (Sectors 0-131072)? [y/N]: "
read choice

if [[ "$choice" == "y" || "$choice" == "Y" ]]; then
    echo "!!! WARNING: Performing Full NAND Erase... !!!"
    edl es 0 131072 --loader $LOADER
    echo "Full Erase completed."
else
    echo "Skipping Full Erase. Performing surgical cleanup of boot headers."
fi

# --- PHASE 1: BOOTSTRAP (PHYSICAL SECTORS) ---
echo -e "\n[1/3] Surgical Erase & Writing SBL/MIBIB..."
edl es 0 640 --loader $LOADER
edl es 640 640 --loader $LOADER

edl ws 0 sbl.bin --loader $LOADER
edl ws 640 mibib.bin --loader $LOADER

echo "Base structure restored. Syncing..."
sleep 2

# --- PHASE 2: UNIQUE CALIBRATION DATA (NO EFS2) ---
echo -e "\n[2/3] Writing Manudata & Identity..."
# efs2 is intentionally skipped. Manudata will handle the restore.
edl w manudata     manudata.bin     --loader $LOADER
edl w foxdata      foxdata.bin      --loader $LOADER
edl w devinfo      devinfo.bin      --loader $LOADER
edl w sec          sec.bin          --loader $LOADER
edl w ddr          ddr.bin          --loader $LOADER
edl w misc         misc.bin         --loader $LOADER
edl w usb_qti      usb_qti.bin      --loader $LOADER
edl w vendor       vendor.bin       --loader $LOADER
edl w scrub        scrub.bin        --loader $LOADER
edl w loader_sti   loader_sti.bin   --loader $LOADER

# --- PHASE 3: FIRMWARE ---
echo -e "\n[3/3] Writing Official Firmware..."
edl w tz           tz.mbn           --loader $LOADER
edl w tz_devcfg    devcfg.mbn       --loader $LOADER
edl w aop          aop.mbn          --loader $LOADER
edl w qhee         hyp.mbn          --loader $LOADER
edl w abl          abl.elf          --loader $LOADER
edl w uefi         uefi.elf         --loader $LOADER
edl w xbl_config   xbl_config.elf   --loader $LOADER
edl w xbl_ramdump  xbl_ramdump.elf  --loader $LOADER
edl w multi_image  multi_image.mbn  --loader $LOADER
edl w multi_image_qti multi_image_qti.mbn --loader $LOADER
edl w ipa_fw       ipa_fws.elf      --loader $LOADER

# Cleanup foxusr if no full erase was done
if [[ "$choice" != "y" && "$choice" != "Y" ]]; then
    echo "Cleaning foxusr partition..."
    edl e foxusr --loader $LOADER
fi

echo "-------------------------------------------------------"
echo "            OPERATIONS COMPLETED"
echo "    PLEASE RUN QFIL XML UPDATE AFTER THIS SCRIPT"
echo "-------------------------------------------------------"
