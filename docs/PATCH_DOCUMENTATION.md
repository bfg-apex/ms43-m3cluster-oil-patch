# Patch Reference (`MS430069` & `MS43X002`)

Short reference for tuning, compatibility, and memory placement. For full C167 instruction details, see the `.asm` source files in [`patches/`](../patches/).

## 1. How It Works
Every `10 ms`, the MS43 sends `CAN 0x545` Bytes 1–2 (`KVA`), a rolling fuel counter that the cluster divides by vehicle speed to position the econometer needle. When enabled, this patch replaces that write with a counter whose rate is proportional to `(oil temperature - min) × vehicle speed`, so the needle tracks oil temperature steadily at any driving speed. A 32-bit accumulator keeps fractional remainders for smooth low-speed movement without overflow.

## 2. Memory Map & Compatibility
`MS43X002` uses regions touched by the `MS430069` patch, so each firmware has its own dedicated placement:

| Region | `MS430069` | `MS43X002` (`43X002.DAT`) | Size |
| :--- | :--- | :--- | :--- |
| **Hook (`CAN 0x545` B1–2)** | `0x558AC` (`CALLS 0x0B, 0xFE00`) | `0x558AC` (`CALLS 0x0C, 0xF000`) | 4 B |
| **Patch Code** | `0x3FE00..0x3FE9D` | `0x4F000..0x4F09D` | 158 B |
| **Calibration Block** | `0x71400..0x71405` | `0x72F00..0x72F05` | 6 B |
| **RAM Accumulator** | `0x8488..0x848B` | `0x9F00..0x9F03` | 4 B |

- **Left untouched on both builds:** Byte 0 (MIL/EML/Cruise), Byte 3 (M3 warm-up LEDs), and Byte 4 (native oil temperature).
- **`MS430069`:** Zero collisions with `MS4X Community Patchlist v2.9.1` (including *M Cluster LED Support* and *MIL Knock Indicator*).
- **`MS43X002`:** Zero collisions with all `MS43X002` custom code, calibration parameters, and RAM.

## 3. Calibration & Tuning
| Parameter | `MS430069` | `MS43X002` | Type | Default |
| :--- | :--- | :--- | :--- | :--- |
| `c_kva_oeltemp_en` | `0x71400` | `0x72F00` | `uint8_t` | `1` |
| `c_kva_toil_min` | `0x71401` | `0x72F01` | `uint8_t` | `123` (`49.9 °C`) |
| `c_kva_toil_max` | `0x71402` | `0x72F02` | `uint8_t` | `249` (`150.2 °C`) |
| *(alignment pad)* | `0x71403` | `0x72F03` | `uint8_t` | `0x00` (do not change) |
| `c_kva_scale` | `0x71404` | `0x72F04` | `uint16_t` LE | `9247` (`0x241F`) |

- **Disable oil temp mode:** Set `c_kva_oeltemp_en` to `0` to restore the stock fuel consumption needle without unpatching.
- **Adjust temperature span:** Edit `c_kva_toil_min` (needle at `0 L/100km`) and `c_kva_toil_max` (needle at `20 L/100km`).
- **Adjust for BC Test 20 ≠ 1000:**
  `new_scale = round(9247 × 1000 / Test20)`
- **Fine-tune needle reading at `100°C`:**
  `new_scale = round(old_scale × target_L100 / displayed_L100)`

*(On the default M3 dial overlay, `100°C` corresponds to `10.00 L/100km`.)*

## 4. Flashing & Known Limitations
- **Checksums required:** After patching or editing calibration values, recalculate both:
  - **Program checksum:** `0x10000..0x6FFFF`
  - **Calibration Block 1 checksum:** `0x70000..0x73FFF`
- **Low-speed cutoff:** Below ~3–5 km/h, the non-M E46 Bosch cluster firmware forces the KVA needle to `0` to avoid division by zero. This patch does not spoof vehicle speed.
- **Binary requirement:** Use **512 KB full binaries only** matching the exact software version (`MS430069` or `MS43X002`).
