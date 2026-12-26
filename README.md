# MS43 KVA Needle Oil Temperature Patch

TunerPro patches for **Siemens MS43 (`MS430069` & `MS43X002` / `43X002.DAT`, 512 KB full binaries)** that repurpose the **econometer (`KVA`) needle** on a non-M BMW E46 Bosch cluster (`KMB_E46.C08`) to show **engine oil temperature (`50°C–150°C`)** with an M3 dial face overlay (`0–20 L/100km` → `50–150°C`).

- Works alongside **M3 warm-up LEDs** and leaves CAN `0x545` Byte 0 (MIL/EML/Cruise), Byte 3 (LEDs), and Byte 4 (oil temp) untouched.
- Uses **speed-compensated math** so the needle holds steady regardless of vehicle speed.
- Includes a toggle (`c_kva_oeltemp_en`) to revert to the stock fuel consumption needle anytime.

## Files
| Firmware | TunerPro Patch (`.xdf`) | Assembly Source (`.asm`) |
| :--- | :--- | :--- |
| **`MS430069`** (stock) | [MS430069_KVA_OilTemp_Patch.xdf](patches/MS430069/MS430069_KVA_OilTemp_Patch.xdf) | [MS430069_KVA_OilTemp_Patch.asm](patches/MS430069/MS430069_KVA_OilTemp_Patch.asm) |
| **`MS43X002`** (`43X002.DAT`) | [MS43X002_KVA_OilTemp_Patch.xdf](patches/MS43X002/MS43X002_KVA_OilTemp_Patch.xdf) | [MS43X002_KVA_OilTemp_Patch.asm](patches/MS43X002/MS43X002_KVA_OilTemp_Patch.asm) |

For memory maps, compatibility details, and fine-tuning tips, see [docs/PATCH_DOCUMENTATION.md](docs/PATCH_DOCUMENTATION.md).

## Quick Start (TunerPro)
1. Open your **512 KB full binary** in TunerPro and load the matching `.xdf` above.
2. Apply **`[PATCH] KVA Needle Oil Temperature Display (...)`**.
3. Optionally adjust the calibration constants below (defaults work for `50–150°C` when cluster BC Test 20 = `1000`).
4. **Recalculate checksums before flashing** using MS4X Flasher or the TunerPro MS43 checksum plugin (Program `0x10000..0x6FFFF` and Cal Block 1 `0x70000..0x73FFF`).

## Calibration Parameters
| Parameter | Default | Purpose |
| :--- | :--- | :--- |
| `c_kva_oeltemp_en` | `1` | `0` = stock fuel counter, `1` = oil temp mode |
| `c_kva_toil_min` | `49.9 °C` (raw `123`) | Oil temp at bottom of gauge (`0 L/100km`) |
| `c_kva_toil_max` | `150.2 °C` (raw `249`) | Oil temp at top of gauge (`20 L/100km`) |
| `c_kva_scale` | `9247` (`0x241F`) | Needle gain — raise to read higher, lower to read lower |

> **Low-speed note:** Below ~3–5 km/h, the non-M E46 Bosch cluster forces the KVA needle to `0` internally to prevent division by zero. The needle reads oil temperature whenever the vehicle is moving.

## Disclaimer
Always back up your original ECU binary before flashing. Use at your own risk. This project is not affiliated with BMW AG or Siemens/Continental.

## License
[MIT](LICENSE) — Copyright (c) 2026 bfg-apex.
