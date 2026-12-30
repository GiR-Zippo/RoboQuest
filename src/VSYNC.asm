; ============================================================================
; VSYNC: Wartet auf eine VSYNC-Flanke mit Timeout (erhält HL, DE, IX, IY)
; Out:   A verändert, BC = Restzähler (0 bei Timeout), Flags verändert
; ============================================================================

VSYNC_TIMEOUT   EQU     2000            ; Timeout-Zähler (dezimal) gegen Hänger

VSYNC:
        LD      BC,VSYNC_TIMEOUT
.wait_clear:
        IN      A,(GDC_STATUS_PORT)
        AND     GDC_VSYNC_MASK
        JR      Z,.wait_set
        DEC     BC
        LD      A,B
        OR      C
        JR      NZ,.wait_clear

.wait_set:
        LD      BC,VSYNC_TIMEOUT
.wait_active:
        IN      A,(GDC_STATUS_PORT)
        AND     GDC_VSYNC_MASK
        RET     NZ
        DEC     BC
        LD      A,B
        OR      C
        JR      NZ,.wait_active
        RET
