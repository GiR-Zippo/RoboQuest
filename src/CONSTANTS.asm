; ============================================================================
; Robotron A5105 - GDC / VSYNC
; ============================================================================
GDC_STATUS_PORT EQU     $98             ; Status-Port des Grafik-Controllers
GDC_CMD_PORT    EQU     $99             ; Kommando-Port

GDC_FIFO_EMPTY  EQU     $04             ; Bit 2: FIFO bereit
GDC_VSYNC_MASK  EQU     $20             ; Bit 5: VSYNC / Retrace-Status

UPD7220_CURS    EQU     $49             ; Cursor Position
UPD7220_MASK    EQU     $4A             ; Write Mask

UPD7220_WDAT    EQU     20H             ; Write Data !!!!!!!!!!!!!!!!!!!!!!!!!!!

VRAM_BASE_HI    EQU     $40             ; Basisadresse $4000 (High-Byte)
VRAM_LINE_BYTES EQU     80              ; Bytes pro Zeile

PPI_Port_A      EQU     0A8H            ; Bankswitch

; ============================================================================
; Robotron A5105 - Tastatur
; ============================================================================
KBD_ROW_PORT    EQU     $AA             ; Port C (PPI): Matrix-Zeile wählen
KBD_COL_PORT    EQU     $A9             ; Port B (PPI): Spalten / Tasten lesen
KBD_ROW_MASK    EQU     $F0             ; Oberes Nibble beibehalten