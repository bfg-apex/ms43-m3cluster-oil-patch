; =============================================================================
; MS43X002 Patch: Oil Temperature Display on KVA Needle (CAN 0x545 Bytes 1-2)
; =============================================================================
; Target ECU / MCU : Siemens MS43, Infineon C167CR (16-bit LE, no FPU)
; Firmware Base    : MS43X002 (43X002.DAT, 512 KB full flash; 64 KB cal block)
; Reference Binary : MS43X002 512 KB full binary
; Compatibility    : MS43X002 native CAN 0x545 hooks:
;                    - Byte 0 (0x55830 -> 0x4B476) untouched
;                    - Byte 3 (0x55924 -> 0x4B4B8) untouched
;                    - Byte 4 (0x55936..0x55949, native oil temp) untouched
;
; =============================================================================
; Memory Map & DPP Context (Active at Hook Site 0x558AC / CPU 0x0D58AC)
; =============================================================================
;   Flash-to-CPU code mapping : CPU_addr = 0x080000 + file_offset
;   DPP0 = 0x001C -> logical 0x0000..0x3FFF = Cal Block 1 (file 0x70000..0x73FFF)
;   DPP1 = 0x003B -> logical 0x4000..0x7FFF = CPU 0x0EC000..0x0EFFFF
;   DPP2 = 0x0010 -> logical 0x8000..0x9FFF = Ext RAM 0x040000..0x041FFF (zeroed at boot)
;   DPP3 = 0x0003 -> logical 0xC000..0xFFFF = XRAM / CAN / IRAM / SFR
;
; Patch Placement (Relocated from MS430069 to avoid MS43X002 custom regions):
;   Hook site      : file 0x558AC..0x558AF (CPU 0x0D58AC), 4 bytes
;   Code cave      : file 0x4F000..0x4F09D (CPU 0x0CF000), 158 bytes (0x9E)
;                    Inside 18,260-byte 0xFF cave 0x4B8AC..0x4FFFF
;                    (0x3FCBA..0x3FDFD is used by MS43X002 custom code)
;   Calibration    : file 0x72F00..0x72F05 (DPP0 0x2F00..0x2F05), 6 bytes
;                    Inside 7,340-byte 0xFF cave 0x71350..0x72FFB
;                    (0x7131A..0x7134F is used by MS43X002; cal_mon_cks_1 is at 0x72FFC)
;     0x72F00 (DPP0:0x2F00) : c_kva_oeltemp_en  (uint8_t,  default 0x01)
;     0x72F01 (DPP0:0x2F01) : c_kva_toil_min    (uint8_t,  default 0x7B = 123 = 49.92 degC)
;     0x72F02 (DPP0:0x2F02) : c_kva_toil_max    (uint8_t,  default 0xF9 = 249 = 150.22 degC)
;     0x72F03 (DPP0:0x2F03) : padding           (uint8_t,  0x00 - even-aligns c_kva_scale)
;     0x72F04 (DPP0:0x2F04) : c_kva_scale       (uint16_t, default 0x241F = 9247 LE)
;   RAM Accumulator: DPP2 0x9F00..0x9F03, 4 bytes (word-aligned, zeroed at boot)
;                    Inside 282-byte unused gap 0x9EC6..0x9FDF (zero ROM/XDF refs)
;                    (0x8482..0x8487 is used by MS43X002 custom variables)
;     0x9F00 (DPP2:0x1F00) : ram_kva_acc_lo     (uint16_t, sub-LSB fractional remainder)
;     0x9F02 (DPP2:0x1F02) : ram_kva_acc_hi     (uint16_t, integer CAN 0x545 KVA counter)
;
; Verified MS43X002 Symbols:
;   T_oil_raw      : [0x842F] (DPP2:0x042F, uint8_t)
;                    T_degC = (203 / 255) * raw - 48.0 = 0.79607843 * raw - 48.0
;                    50 degC -> 123 (0x7B), 100 degC -> 186 (0xBA), 150 degC -> 249 (0xF9)
;   vs_fil         : [0xE376] (DPP3:0x2376, uint16_t LE)
;                    v_kmh  = raw / 128.0 = 0.0078125 * raw (0..511.99 km/h)
;                    Updated in both hardwired VSS and CAN ABS modes; 128x finer than [0x847F]
;   Stock KVA cnt  : [0x870A] (DPP2:0x070A, uint16_t LE, 1.0 uL/count)
;   CAN 0x545 B1-2 : [0xEFC8] (DPP3:0x2FC8, Msg Obj 12, Byte 1 LSB / Byte 2 MSB)
;
; =============================================================================
; Fixed-Point Mathematical Model (Exact 48-bit Product >> 12, Zero Overflow)
; =============================================================================
;   Desired counter rate (1 uL/count, 100 Hz / 10 ms period):
;     delta_C_per_tick = (L_per_100km * v_kmh) / 36.0
;
;   Patch 32-bit fixed-point accumulator increment (1/65536 count per LSB):
;     temp32 = t_delta * vs_fil                         (0 .. 255 * 65535)
;            = (H << 16) + L                            (H: 0..254, L: 0..65535)
;     inc32  = (temp32 * c_kva_scale) >> 12
;            = ((H * c_kva_scale) << 4) + ((L * c_kva_scale) >> 12)
;
;   Maximum possible inc32 at t_delta=255, vs_fil=65535, c_kva_scale=65535:
;     0x0FEFE020 (267,378,720) < 2^28  ->  CANNOT overflow 32 bits.
;
;   Default c_kva_scale (so 100 degC, t_delta = 186 - 123 = 63, pins 10.00 L/100km):
;     c_kva_scale = round((65536 * 10 * 4096) / (128 * 36 * 63)) = 9247 (0x241F)
;
;   Register & Stack Preservation:
;     R4..R9 are saved on user stack (R0), MDC/MDH/MDL on system stack (SP).
;     (R5 = 0 is live after hook return at 0x558B8: ADDC [0x8702], R5.)
;     No other GPRs or DPP registers are modified.
;     Stack usage: 12 bytes user stack (R0), 6 bytes system stack (SP).
; =============================================================================

; Equates
SYM_TOIL_RAW        EQU 0x842F      ; uint8_t  oil temp (0.79607843*raw - 48 C)
SYM_VS_FIL          EQU 0xE376      ; uint16_t filtered vehicle speed (raw/128 km/h)
SYM_CAN545_KVA      EQU 0xEFC8      ; uint16_t CAN 0x545 Bytes 1-2 (LE rolling counter)

CAL_KVA_EN          EQU 0x2F00      ; DPP0 -> file 0x72F00 (uint8_t)
CAL_KVA_TOIL_MIN    EQU 0x2F01      ; DPP0 -> file 0x72F01 (uint8_t)
CAL_KVA_TOIL_MAX    EQU 0x2F02      ; DPP0 -> file 0x72F02 (uint8_t)
CAL_KVA_SCALE       EQU 0x2F04      ; DPP0 -> file 0x72F04 (uint16_t LE, even-aligned)

RAM_KVA_ACC_LO      EQU 0x9F00      ; DPP2 -> fractional 16-bit accumulator
RAM_KVA_ACC_HI      EQU 0x9F02      ; DPP2 -> integer 16-bit KVA counter output

; =============================================================================
; 1. Hook Replacement at file 0x558AC (CPU 0x0D58AC)
; =============================================================================
; Stock instructions around hook:
;   0x558A8: F2 F4 0A 87    MOV   R4, [0x870A]      ; load stock KVA counter
;   0x558AC: F6 F4 C8 EF    MOV   [0xEFC8], R4      ; <-- REPLACED (4 bytes)
;   0x558B0: F2 F4 7A E3    MOV   R4, [0xE37A]      ; <-- return target (RETS)
;
; Patched:
;   0x558AC: DA 0C 00 F0    CALLS 0x0C, 0xF000      ; call kva_oiltemp_hook (CPU 0x0CF000)

; =============================================================================
; 2. Patch Routine at file 0x4F000 (CPU 0x0CF000), Total Size = 0x9E (158 bytes)
; =============================================================================
kva_oiltemp_hook:
; --- Fast enable check (preserves R4 and avoids touching MDH/MDL when disabled) ---
    0x4F000: 88 50          MOV   [-R0], R5         ; save R5 on user stack
    0x4F002: F3 FA 00 2F    MOVB  RL5, [CAL_KVA_EN] ; load c_kva_oeltemp_en; sets Z flag
    0x4F006: 3D 04          JMPR  cc_NZ, enabled    ; if != 0, execute oil temp mode (+4 words)
    0x4F008: 98 50          MOV   R5, [R0+]         ; restore R5
    0x4F00A: F6 F4 C8 EF    MOV   [SYM_CAN545_KVA], R4 ; stock fuel counter write (R4 = [0x870A])
    0x4F00E: DB 00          RETS                    ; return to 0x558B0

enabled:
; --- Save remaining modified GPRs (R0 stack) and MAC regs (SP stack) ---
    0x4F010: 88 40          MOV   [-R0], R4         ; save R4
    0x4F012: 88 60          MOV   [-R0], R6         ; save R6
    0x4F014: 88 70          MOV   [-R0], R7         ; save R7
    0x4F016: 88 80          MOV   [-R0], R8         ; save R8
    0x4F018: 88 90          MOV   [-R0], R9         ; save R9
    0x4F01A: C6 87 00 00    SCXT  MDC, #0x0000      ; push MDC (0xFF0E), clear MDC
    0x4F01E: EC 06          PUSH  MDH               ; push MDH (0xFE0C)
    0x4F020: EC 07          PUSH  MDL               ; push MDL (0xFE0E)

; --- 1. Load oil temperature and clamp to [c_kva_toil_min, c_kva_toil_max] ---
; Clamp max first, then min: guarantees t_delta = 0 even if c_kva_toil_max < c_kva_toil_min.
    0x4F022: C2 F4 2F 84    MOVBZ R4, [SYM_TOIL_RAW]     ; R4 = T_oil_raw (0..255)
    0x4F026: C2 F5 01 2F    MOVBZ R5, [CAL_KVA_TOIL_MIN] ; R5 = c_kva_toil_min (0..255)
    0x4F02A: C2 F6 02 2F    MOVBZ R6, [CAL_KVA_TOIL_MAX] ; R6 = c_kva_toil_max (0..255)
    0x4F02E: 40 46          CMP   R4, R6                 ; compare T_oil_raw vs max
    0x4F030: FD 01          JMPR  cc_ULE, chk_min        ; if T_oil_raw <= max, skip (+1 word)
    0x4F032: F0 46          MOV   R4, R6                 ; clamp to max
chk_min:
    0x4F034: 40 45          CMP   R4, R5                 ; compare t vs min
    0x4F036: 9D 01          JMPR  cc_UGE, calc_delta     ; if t >= min, skip (+1 word)
    0x4F038: F0 45          MOV   R4, R5                 ; clamp to min
calc_delta:
    0x4F03A: 20 45          SUB   R4, R5                 ; R4 = t_delta (0..255)

; --- 2. temp32 = t_delta * vs_fil = (R6 << 16) + R7 ---
    0x4F03C: F2 F5 76 E3    MOV   R5, [SYM_VS_FIL]       ; R5 = vs_fil (uint16_t, 1/128 km/h)
    0x4F040: 1B 45          MULU  R4, R5                 ; MDH:MDL = t_delta * vs_fil
    0x4F042: F2 F6 0C FE    MOV   R6, MDH                ; R6 = H (0..254)
    0x4F046: F2 F7 0E FE    MOV   R7, MDL                ; R7 = L (0..65535)

; --- 3. P_hi_shifted = (H * c_kva_scale) << 4 -> R6:R5 ---
    0x4F04A: F2 F8 04 2F    MOV   R8, [CAL_KVA_SCALE]    ; R8 = c_kva_scale (uint16_t LE)
    0x4F04E: 1B 68          MULU  R6, R8                 ; MDH:MDL = H * c_kva_scale (<= 0x00FDFF02)
    0x4F050: F2 F6 0C FE    MOV   R6, MDH                ; R6 = P_hi_hi (0..253)
    0x4F054: F2 F5 0E FE    MOV   R5, MDL                ; R5 = P_hi_lo
    0x4F058: 5C 46          SHL   R6, #4                 ; R6 = P_hi_hi << 4
    0x4F05A: F0 95          MOV   R9, R5                 ; R9 = P_hi_lo
    0x4F05C: 7C C9          SHR   R9, #12                ; R9 = P_hi_lo >> 12
    0x4F05E: 70 69          OR    R6, R9                 ; R6 = (P_hi >> 16) << 4 | (P_hi_lo >> 12)
    0x4F060: 5C 45          SHL   R5, #4                 ; R5 = P_hi_lo << 4

; --- 4. P_lo_shifted = (L * c_kva_scale) >> 12 -> R8:R7 ---
    0x4F062: 1B 78          MULU  R7, R8                 ; MDH:MDL = L * c_kva_scale
    0x4F064: F2 F8 0C FE    MOV   R8, MDH                ; R8 = P_lo_hi
    0x4F068: F2 F7 0E FE    MOV   R7, MDL                ; R7 = P_lo_lo
    0x4F06C: 7C C7          SHR   R7, #12                ; R7 = P_lo_lo >> 12
    0x4F06E: F0 98          MOV   R9, R8                 ; R9 = P_lo_hi
    0x4F070: 5C 49          SHL   R9, #4                 ; R9 = P_lo_hi << 4
    0x4F072: 70 79          OR    R7, R9                 ; R7 = (P_lo_hi << 4) | (P_lo_lo >> 12)
    0x4F074: 7C C8          SHR   R8, #12                ; R8 = P_lo_hi >> 12

; --- 5. inc32 = P_hi_shifted + P_lo_shifted; accumulate into 32-bit RAM ---
    0x4F076: 00 57          ADD   R5, R7                 ; inc32_lo
    0x4F078: 10 68          ADDC  R6, R8                 ; inc32_hi
    0x4F07A: 04 F5 00 9F    ADD   [RAM_KVA_ACC_LO], R5   ; ram_kva_acc_lo += inc32_lo
    0x4F07E: 14 F6 02 9F    ADDC  [RAM_KVA_ACC_HI], R6   ; ram_kva_acc_hi += inc32_hi + C

; --- 6. Output upper 16 bits (little-endian) to CAN 0x545 Bytes 1-2 ---
    0x4F082: F2 F4 02 9F    MOV   R4, [RAM_KVA_ACC_HI]   ; R4 = integer rolling KVA counter
    0x4F086: F6 F4 C8 EF    MOV   [SYM_CAN545_KVA], R4   ; Byte 1 = LSB, Byte 2 = MSB

; --- 7. Restore MAC regs, GPRs, and return to 0x558B0 ---
    0x4F08A: FC 07          POP   MDL                    ; restore MDL
    0x4F08C: FC 06          POP   MDH                    ; restore MDH
    0x4F08E: FC 87          POP   MDC                    ; restore MDC
    0x4F090: 98 90          MOV   R9, [R0+]              ; restore R9
    0x4F092: 98 80          MOV   R8, [R0+]              ; restore R8
    0x4F094: 98 70          MOV   R7, [R0+]              ; restore R7
    0x4F096: 98 60          MOV   R6, [R0+]              ; restore R6
    0x4F098: 98 40          MOV   R4, [R0+]              ; restore R4
    0x4F09A: 98 50          MOV   R5, [R0+]              ; restore R5
    0x4F09C: DB 00          RETS                         ; return to 0x558B0
; End address: 0x4F09E (size = 0x9E = 158 bytes)

; =============================================================================
; 3. Default Calibration Block at file 0x72F00 (DPP0 0x2F00), 6 bytes
; =============================================================================
;   0x72F00: 01       c_kva_oeltemp_en  = 1 (enabled)
;   0x72F01: 7B       c_kva_toil_min    = 123 (49.92 degC)
;   0x72F02: F9       c_kva_toil_max    = 249 (150.22 degC)
;   0x72F03: 00       padding (even word alignment for c_kva_scale)
;   0x72F04: 1F 24    c_kva_scale       = 9247 (0x241F, little-endian)
