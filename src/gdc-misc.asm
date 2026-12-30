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
PUT:    LD   B,16               ; 16 Zeilen (4x16 Worte) ausgeben
.row_loop:
        PUSH BC                 ; Äußeren Zeilenzähler sichern
        CALL CURS               ; GDC-Cursor auf aktuelle Zieladresse (DE) setzen
        CALL FIGS               ; Figuren-/Zeilenparameter an GDC senden
        CALL WAITFIFO           ; Auf freien GDC-FIFO warten
        LD   A,20H              ; GDC-Kommando: WDATA (Daten schreiben)
        OUT  (GDC_CMD_PORT),A
        LD   BC,0898H           ; B = 8 Bytes pro Zeile, C = 98H (GDC-Datenport)
        OTIR                    ; 8 Bytes aus (HL) an Port 98H senden; HL += 8, B = 0
        EX   DE,HL              ; Zieladresse DE nach HL holen
        LD   BC,80              ; Zeilenabstand im VRAM (+80 Bytes)
        ADD  HL,BC              ; Nächste VRAM-Zeile berechnen
        EX   DE,HL              ; Aktualisierte Zieladresse zurück nach DE
        POP  BC                 ; Zeilenzähler wiederherstellen
        DJNZ .row_loop          ; Nächste Zeile, bis B == 0
        RET

