; ----------------------------------------------------------------------------
; WAITFIFO: Wartet, bis der µPD7220-FIFO bereit ist
; In:    GDC_STATUS_PORT (Port), GDC_FIFO_EMPTY (Bitmaske)
; Out:   A = letzter Statuswert nach AND (verändert), Flags verändert
; ----------------------------------------------------------------------------
WAITFIFO:
        IN      A,(GDC_STATUS_PORT)
        AND     GDC_FIFO_EMPTY
        JR      Z,WAITFIFO
        RET

; ----------------------------------------------------------------------------
; CURS: Setzt Cursor-Position auf DE und Maske auf $FFFF
; In:    DE = VRAM-Adresse/Koordinate (E = Low, D = High),
;        GDC_CMD_PORT, GDC_STATUS_PORT, UPD7220_CURS, UPD7220_MASK
; Out:   A = $FF (verändert), Flags verändert (ruft WAITFIFO -> A/Flags betroffen)
; ----------------------------------------------------------------------------
CURS:
        CALL    WAITFIFO
        LD      A,UPD7220_CURS
        OUT     (GDC_CMD_PORT),A
        LD      A,E
        OUT     (GDC_STATUS_PORT),A
        LD      A,D
        OUT     (GDC_STATUS_PORT),A
        XOR     A
        OUT     (GDC_STATUS_PORT),A
        LD      A,UPD7220_MASK
        OUT     (GDC_CMD_PORT),A
        LD      A,$FF
        OUT     (GDC_STATUS_PORT),A
        OUT     (GDC_STATUS_PORT),A
        RET

