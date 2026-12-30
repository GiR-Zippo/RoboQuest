; ============================================================================
; Robotron A5105 - Tastaturmatrix-Abfrage
; ============================================================================

KEYS:   DEFB 2,40H, 3,02H, 5,10H, 6,02H    ; A, D, W, ESC

; ----------------------------------------------------------------------------
; KEY: Prüft eine Matrix-Taste anhand von (HL) = [Zeile, Bitmaske]
; In:    HL = Zeiger auf 2 Bytes (Zeile im unteren Nibble, Bitmaske)
; Out:   A verändert, BC verändert, HL zeigt hinter die 2 Bytes
;        Flags: NZ = gedrückt, Z = nicht gedrückt
; ----------------------------------------------------------------------------
KEY:
        LD      C,(HL)          ; Zeile
        INC     HL
        LD      B,(HL)          ; Bitmaske
        INC     HL
        IN      A,(KBD_ROW_PORT)
        AND     KBD_ROW_MASK
        OR      C
        OUT     (KBD_ROW_PORT),A
        IN      A,(KBD_COL_PORT)
        CPL
        AND     B               ; NZ = gedrückt
        RET