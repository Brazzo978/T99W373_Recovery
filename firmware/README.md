
# T99W373 (Snapdragon X62) Restore & Update Guide

## ⚠️ PREAMBOLO FONDAMENTALE: EDL & TESTPOINT
Se il modulo è in **Hard Brick** e viene utilizzato il **Bootpoint** (cortocircuito a 1.8V) per forzare la modalità **9008 (EDL)**, il dispositivo si riavvierà automaticamente dopo circa **20 secondi**.

Per stabilizzare la connessione ed evitare il riavvio forzato, è necessario rendere la modalità EDL "permanente" rendendo il boot incompleto. Appena il modulo viene riconosciuto dal PC, lanciare immediatamente:

```bash
edl e boot --loader prog_firehose_lite.elf
edl e recovery --loader prog_firehose_lite.elf
```
Cancellando queste partizioni, il modulo non troverà più un kernel valido da avviare e rimarrà stabilmente in modalità **9008**, permettendoti di eseguire il restore senza limiti di tempo. Se si ha un loop ogni 20s, eseguire più volte il comando `edl qfil`

---

## 🛠 Metodi di Flash

### 1. Update Mode (Modulo funzionante)
Se il modulo è già operativo, usa il metodo basato sui file XML ufficiali.

**Comando:**
```bash
edl qfil rawprogram_nand_p4K_b256K.xml patch_p4K_b256K.xml . --loader prog_firehose_lite.elf
```
* **Nota:** Se dopo questo comando il modulo rimane bloccato in EDL, procedi con il **Full Restore**.

---

### 2. Full Restore Mode (Deep Recovery)
Se qualcos'altro nella tabella delle partizioni è corrotto, usa lo script `flash_all.sh`.
Lo script esegue cinque fasi critiche:
1.  **Full NAND erase** dei settori `0-131072`.
2.  **Scrittura fisica** dei pilastri (`sbl.bin` e `mibib.bin`) tramite settori fisici (`ws`).
3.  **Scrittura logica** di identità e dati device, saltando sempre `efs2`.
4.  **Scrittura firmware** di primary e backup slot.
5.  **Scrittura delle immagini grandi** (`boot`, `modem`, `recovery`, `recoveryfs`, `system`) e `foxusr` se viene fornito un backup.

Esempio automatico con il VID/PID Foxconn visto sui T99W373:
```bash
FOXUSR_BIN=/path/to/foxusr.bin ./flash_all.sh --yes
```

Lo script rileva automaticamente questi ID EDL:
* `05c6:9008` Qualcomm HS-USB QDLoader 9008
* `05c6:900e` Qualcomm emergency/crashdump
* `105b:e0f5` Foxconn QUSB_BULK T99W373

Per forzare o aggiungere altri ID:
```bash
./flash_all.sh --id 105b:e0f5 --yes
EXTRA_EDL_IDS="1234:5678 1111:2222" ./flash_all.sh --yes
```

**Importante su `foxusr`:**
Il file `foxusr.bin` non è incluso nella repo. Se vuoi ripopolare anche `foxusr` dopo un full erase, passa il backup con `FOXUSR_BIN=/percorso/foxusr.bin`; se il file non esiste, lo script lascia `foxusr` vuota.

Per pulire solo `foxusr` manualmente:
```bash
edl e foxusr --loader prog_firehose_lite.elf
```

---

## 📂 Struttura dei File (SDX62 Specific)

| File | Origine | Nota |
| :--- | :--- | :--- |
| `sbl.bin` | **Dump ADB** | Dump fisico del settore 0 (XBL). |
| `mibib.bin` | **Dump ADB** | Dump fisico del settore 640 (Mappa Partizioni). |
| `manudata.bin` | **Dump ADB** | Backup pulito di dati modem/IMEI. |
| `*.mbn / *.elf` | **Official** | Firmware aggiornato. |
| `sysfs.ubi` | **Official** | Immagine di sistema (flashare come `system`). |

---

## ⚠️ Note Tecniche Critiche

* **MIBIB mismatch:** Non usare il file `partition_complete_...mbn` (16KB) con il comando `edl ws`. Serve il dump fisico `mibib.bin` (2.5MB).
* **EDL senza part table:** Se `mibib` e' assente/corrotta, alcune versioni di `bkerler/edl` escono durante `get_gpt()` prima dei comandi `ws/es/w`. In quel caso patchare `firehose.py` per fare `return None, None` invece di `sys.exit(0)` quando non trova la partition table NAND.
* **EFS2 Safety:** `efs2` non viene riscritta dallo script. Le letture fatte dal loader possono produrre dump corrotti con `0xEE` negli spazi vuoti invece di `0xFF`; riscriverli puo' rompere il modem. Usare `manudata.bin` pulita per il restore dei dati necessari.
* **MIBIB metadata:** Lo script esegue di default un pass finale `edl qfil` per riallineare metadati/CRC MIBIB. Per saltarlo usare `RUN_QFIL=0` oppure `--no-qfil`.
* **Sequenza di Ripristino Finale:** 
    1.  Eseguire `flash_all.sh --yes` per cancellare e ripopolare la NAND.
    2.  Eseguire `edl reset` quando si e' pronti al boot.

---
*Documento tecnico per procedure di de-brick su piattaforme Qualcomm SDX62.*

Scritto da @1alessandro1, 2026-04-21
