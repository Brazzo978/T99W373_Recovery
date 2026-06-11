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
Lo script esegue tre fasi critiche:
1.  **Erase manuale** dei settori di boot.
2.  **Scrittura fisica** dei pilastri (`sbl.bin` e `mibib.bin`) tramite settori fisici (`ws`).
3.  **Scrittura logica** delle restanti partizioni tramite label (`w`).

**Importante su `foxusr`:**
Se decidi di **NON** eseguire l'erase totale della NAND (0-131072) all'avvio dello script, cancella manualmente la partizione `foxusr` (immagine UBI) per evitare conflitti:
```bash
edl e foxusr --loader prog_firehose_lite.elf
```

---

## 📂 Struttura dei File (SDX62 Specific)

| File | Origine | Nota |
| :--- | :--- | :--- |
| `sbl.bin` | **Dump ADB** | Dump fisico del settore 0 (XBL). |
| `mibib.bin` | **Dump ADB** | Dump fisico del settore 640 (Mappa Partizioni). |
| `manudata.bin` | **Dump ADB** | IMEI e calibrazioni (VITALI). |
| `*.mbn / *.elf` | **Official** | Firmware aggiornato. |
| `sysfs.ubi` | **Official** | Immagine di sistema (flashare come `system`). |

---

## ⚠️ Note Tecniche Critiche

* **MIBIB mismatch:** Non usare il file `partition_complete_...mbn` (16KB) con il comando `edl ws`. Serve il dump fisico `mibib.bin` (2.5MB).
* **Partition table mancante:** Se `edl` esce dopo `Couldn't find partition table`, applica il workaround firehose documentato in [Recovering a T99W373 with a missing MIBIB partition table](docs/no-partition-table-recovery.md).
* **EFS2 Safety:** Il Full NAND Erase rimuove l'IMEI. Procedi solo se hai il backup di `manudata.bin`.
* **Sequenza di Ripristino Finale:** 
    1.  Eseguire `flash_all.sh` per ricostruire la struttura.
    2.  Eseguire `edl qfil` con i file XML per allineare i metadati e le patch.
    3.  Eseguire `edl reset`.

---
*Documento tecnico per procedure di de-brick su piattaforme Qualcomm SDX62.*

Scritto da @1alessandro1, 2026-04-21
