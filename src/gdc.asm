; ============================================================================
; GDC Routinen
; ============================================================================

        MODULE GDC

VSYNC_TIMEOUT   EQU     2000            ; Timeout-Zähler (dezimal) gegen Hänger

; ----------------------------------------------------------------------------
; FIGS: Setzt Figure-Parameter (2, 0, 0) am µPD7220 (VECTW / Figurenkommando).
; In:    GDC_CMD_PORT (Befehlsport), GDC_STATUS_PORT (Parameter-/Datenport)
; Out:   GDC-Figurenparameter (DC=2, D=0, D2=0) programmiert; A verändert
; ----------------------------------------------------------------------------
FIGS:   LD   A,4CH              ; GDC-Kommando: FIGD / VECTW (Figurenparameter setzen)
        OUT  (GDC_CMD_PORT),A
        LD   A,2                ; Parameter 1: Länge/Schrittweite (2)
        OUT  (GDC_STATUS_PORT),A
        XOR  A                  ; Parameter 2: 0
        OUT  (GDC_STATUS_PORT),A
        OUT  (GDC_STATUS_PORT),A ; Parameter 3: 0
        RET

; ----------------------------------------------------------------------------
; ADR: Berechnet VRAM-Adresse DE = (VRAM_BASE_HI << 8) + L * 80 + A.
; In:    L = Zeile (Y), A = Spalten-Offset (X), VRAM_BASE_HI (z. B. 40H)
; Out:   DE = berechnete VRAM-Adresse; AF, HL verändert
; ----------------------------------------------------------------------------
ADR:
        LD      H,0                 ; HL = L (Zeile)
        ADD     HL,HL               ; HL = L * 2
        ADD     HL,HL               ; HL = L * 4
        ADD     HL,HL               ; HL = L * 8
        ADD     HL,HL               ; HL = L * 16
        LD      D,H                 ; DE = L * 16 sichern
        LD      E,L
        ADD     HL,HL               ; HL = L * 32
        ADD     HL,HL               ; HL = L * 64
        ADD     HL,DE               ; HL = L * 80 (64 + 16)
        LD      E,A                 ; E = Spalten-Offset (A)
        LD      D,VRAM_BASE_HI      ; D = High-Byte der VRAM-Basisadresse
        ADD     HL,DE               ; HL = (VRAM_BASE_HI << 8) + L * 80 + A
        EX      DE,HL               ; Ergebnis nach DE liefern
        RET
    
; ----------------------------------------------------------------------------
; PUT: Kopiert 16 Zeilen (je 8 Bytes von HL) nach VRAM DE (Schritt +80).
; In:    HL = Quellzeiger (Sprite-/Kacheldaten, min. 128 Bytes),
;        DE = Ziel-VRAM-Adresse (wird zeilenweise um +80 erhöht),
;        CURS, FIGS, WAITFIFO, GDC_CMD_PORT (Kommando), 98H (GDC-Datenport)
; Out:   DE = DE + 16*80, HL = HL + 128, GDC-VRAM beschrieben;
;        AF, BC verändert (CURS/FIGS/WAITFIFO-Seiteneffekte je nach Implementierung)
; ----------------------------------------------------------------------------
PUT:    CALL CURS               ; Cursor-Adresse setzen (inkl. Bit-/Planes-Maske)
        CALL FIGS               ; Zeiger/Parameter für Tile-Grafik (HL) vorbereiten
        LD   BC,8098H           ; B = 128 (Zeilen/Bytes-Rest), C = 98H (GDC-Datenport)
.row:   CALL WAITFIFO           ; Auf leere µPD7220-FIFO warten (12 Bytes passen sicher)
        LD   A,UPD7220_CURS     ; µPD7220-Kommando: Cursor-Position setzen (CSRW)
        OUT  (GDC_CMD_PORT),A   ; Kommando an GDC senden
        OUT  (C),E              ; Cursor-Adresse Low-Byte ausgeben
        OUT  (C),D              ; Cursor-Adresse High-Byte ausgeben (Maske bleibt aktiv)
        LD   A,20H              ; µPD7220-Kommando: WDATA (Wort-/Byte-Schreiben in VRAM)
        OUT  (GDC_CMD_PORT),A   ; Schreibkommando an GDC senden
        DUP  8                  ; Assembler-Wiederholung: 8 Bytes pro Zeile schreiben
        OUTI                    ; (HL) -> Port (C), HL++, B--
        EDUP                    ; Ende DUP-Block
        LD   A,E                ; 16-Bit-Addresse DE um 80 (50H) auf nächste Zeile erhöhen
        ADD  A,80               ; E + 80 (Carry bei Überlauf)
        LD   E,A                ; Neues Low-Byte speichern
        ADC  A,D                ; A = E_neu + D + Carry
        SUB  E                  ; A = D + Carry (weil E_neu abgezogen wird)
        LD   D,A                ; Neues High-Byte speichern
        LD   A,B                ; Restzähler B prüfen
        OR   A                  ; Z = 1, wenn alle 128 Bytes übertragen sind
        JP   NZ,.row            ; Nächste Zeile/Block schreiben
        RET                     ; Fertig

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

WAITVSYNC:
        LD      BC,VSYNC_TIMEOUT
.wait_v_clear:
        IN      A,(GDC_STATUS_PORT)
        AND     GDC_VSYNC_MASK
        JR      Z,.wait_v_set
        DEC     BC
        LD      A,B
        OR      C
        JR      NZ,.wait_v_clear

.wait_v_set:
        LD      BC,VSYNC_TIMEOUT
.wait_v_active:
        IN      A,(GDC_STATUS_PORT)
        AND     GDC_VSYNC_MASK
        RET     NZ
        DEC     BC
        LD      A,B
        OR      C
        JR      NZ,.wait_v_active
        RET

        ENDMODULE