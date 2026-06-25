#!/usr/bin/env bash
set -euo pipefail

# T99W373 SDX62 deep restore helper.
# It supports the Qualcomm default 9008 ID and Foxconn QUSB_BULK IDs.
# Add more IDs without editing the script:
#   EXTRA_EDL_IDS="1234:5678 1111:2222" ./flash_all.sh --yes

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

LOADER="${LOADER:-prog_firehose_lite.elf}"
MEMORY="${MEMORY:-NAND}"
SECTORSIZE="${SECTORSIZE:-4096}"
FULL_NAND_SECTORS="${FULL_NAND_SECTORS:-131072}"
FOXUSR_BIN="${FOXUSR_BIN:-foxusr.bin}"
RUN_QFIL="${RUN_QFIL:-1}"
AUTO_YES=0
FORCED_USB_ID="${EDL_USB_ID:-}"

KNOWN_EDL_IDS=(
  "05c6:9008:Qualcomm HS-USB QDLoader 9008"
  "05c6:900e:Qualcomm emergency download/crashdump"
  "105b:e0f5:Foxconn QUSB_BULK T99W373"
)

usage() {
  cat <<'EOF'
Usage: ./flash_all.sh [--yes] [--id VID:PID] [--no-qfil]

Environment:
  EDL_USB_ID=105b:e0f5        Force a USB VID:PID.
  EXTRA_EDL_IDS="1234:5678"   Add more known EDL IDs to autodetection.
  FOXUSR_BIN=/path/foxusr.bin Optional foxusr image. If missing, foxusr is left erased.
  RUN_QFIL=0                  Skip final XML/QFIL pass.
  LOADER=prog_firehose_lite.elf
  MEMORY=NAND
  SECTORSIZE=4096
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes)
      AUTO_YES=1
      ;;
    --id)
      FORCED_USB_ID="${2:-}"
      shift
      ;;
    --id=*)
      FORCED_USB_ID="${1#*=}"
      ;;
    --no-qfil)
      RUN_QFIL=0
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

require_file() {
  local file="$1"
  if [[ ! -f "$file" ]]; then
    echo "Missing required file: $file" >&2
    exit 1
  fi
}

select_usb_id() {
  local selected=""
  local entries=("${KNOWN_EDL_IDS[@]}")

  if [[ -n "${EXTRA_EDL_IDS:-}" ]]; then
    local extra
    for extra in ${EXTRA_EDL_IDS//,/ }; do
      [[ -n "$extra" ]] && entries+=("$extra:extra EDL ID")
    done
  fi

  if [[ -n "$FORCED_USB_ID" ]]; then
    selected="$FORCED_USB_ID"
  else
    if ! command -v lsusb >/dev/null 2>&1; then
      echo "lsusb not found; set EDL_USB_ID=VID:PID or use --id VID:PID." >&2
      exit 1
    fi

    local usb_list
    usb_list="$(lsusb || true)"
    local entry vid pid id
    for entry in "${entries[@]}"; do
      IFS=':' read -r vid pid _ <<<"$entry"
      id="$vid:$pid"
      if grep -qi "ID $id" <<<"$usb_list"; then
        selected="$id"
        break
      fi
    done
  fi

  if [[ ! "$selected" =~ ^[[:xdigit:]]{4}:[[:xdigit:]]{4}$ ]]; then
    echo "Invalid or missing EDL USB ID: ${selected:-none}" >&2
    echo "Known IDs:" >&2
    printf '  %s\n' "${entries[@]}" >&2
    exit 1
  fi

  EDL_VID="${selected%:*}"
  EDL_PID="${selected#*:}"
}

edl_cmd() {
  edl "$@" --loader "$LOADER" --memory "$MEMORY" --sectorsize="$SECTORSIZE" --vid "$EDL_VID" --pid "$EDL_PID"
}

edl_qfil() {
  edl qfil rawprogram_nand_p4K_b256K.xml patch_p4K_b256K.xml . --loader "$LOADER" --memory "$MEMORY" --vid "$EDL_VID" --pid "$EDL_PID"
}

write_part() {
  local label="$1"
  local file="$2"
  require_file "$file"
  echo "  -> $label <= $file"
  edl_cmd w "$label" "$file"
}

write_part_if_present() {
  local label="$1"
  local file="$2"
  if [[ -f "$file" ]]; then
    echo "  -> $label <= $file"
    edl_cmd w "$label" "$file"
  else
    echo "  -> $label skipped; optional file not found: $file"
  fi
}

cat <<EOF
-------------------------------------------------------
      ADVANCED RESTORE: T99W373 (SDX62)
-------------------------------------------------------
Loader:      $LOADER
Memory:      $MEMORY
Sector size: $SECTORSIZE
EOF

select_usb_id
echo "USB EDL ID:  $EDL_VID:$EDL_PID"
echo "foxusr:      $FOXUSR_BIN"
echo "Final QFIL:  $RUN_QFIL"

for file in \
  "$LOADER" sbl.bin mibib.bin manudata.bin foxdata.bin devinfo.bin sec.bin \
  ddr.bin misc.bin usb_qti.bin vendor.bin scrub.bin loader_sti.bin tz.mbn \
  devcfg.mbn aop.mbn hyp.mbn abl.elf uefi.elf xbl_config.elf \
  xbl_ramdump.elf multi_image.mbn multi_image_qti.mbn ipa_fws.elf \
  boot.img NON-HLOS.ubi recovery.img recoveryfs.ubi sysfs.ubi
do
  require_file "$file"
done

if [[ "$AUTO_YES" -ne 1 ]]; then
  read -r -p "Perform FULL NAND ERASE (sectors 0-${FULL_NAND_SECTORS}) and rewrite the modem? [y/N]: " choice
  if [[ "$choice" != "y" && "$choice" != "Y" ]]; then
    echo "Aborted."
    exit 1
  fi
fi

echo
echo "[1/5] Full NAND erase"
edl_cmd es 0 "$FULL_NAND_SECTORS"

echo
echo "[2/5] Bootstrap raw sectors"
edl_cmd ws 0 sbl.bin
edl_cmd ws 640 mibib.bin
sleep 2

echo
echo "[3/5] Identity and device data"
echo "  -> efs2 intentionally skipped"
write_part manudata manudata.bin
write_part foxdata foxdata.bin
write_part devinfo devinfo.bin
write_part sec sec.bin
write_part ddr ddr.bin
write_part misc misc.bin
write_part usb_qti usb_qti.bin
write_part vendor vendor.bin
write_part scrub scrub.bin
write_part loader_sti loader_sti.bin

echo
echo "[4/5] Firmware, primary and backup slots"
write_part tz tz.mbn
write_part tzbak tz.mbn
write_part tz_devcfg devcfg.mbn
write_part tz_devcfgbak devcfg.mbn
write_part aop aop.mbn
write_part aopbak aop.mbn
write_part qhee hyp.mbn
write_part qheebak hyp.mbn
write_part abl abl.elf
write_part ablbak abl.elf
write_part uefi uefi.elf
write_part uefibak uefi.elf
write_part xbl_config xbl_config.elf
write_part xbl_configbak xbl_config.elf
write_part xbl_ramdump xbl_ramdump.elf
write_part xbl_ramdumpbak xbl_ramdump.elf
write_part multi_image multi_image.mbn
write_part multi_imagebak multi_image.mbn
write_part multi_image_qti multi_image_qti.mbn
write_part ipa_fw ipa_fws.elf

echo
echo "[5/5] Large UBI/images"
write_part boot boot.img
write_part modem NON-HLOS.ubi
write_part recovery recovery.img
write_part recoveryfs recoveryfs.ubi
write_part system sysfs.ubi
write_part_if_present foxusr "$FOXUSR_BIN"

if [[ "$RUN_QFIL" == "1" ]]; then
  echo
  echo "[extra] Final QFIL XML pass for MIBIB metadata/CRC alignment"
  edl_qfil
fi

echo
echo "-------------------------------------------------------"
echo "            RESTORE COMPLETED"
echo "Run this when ready to boot:"
echo "  edl reset --loader $LOADER --vid $EDL_VID --pid $EDL_PID"
echo "-------------------------------------------------------"
