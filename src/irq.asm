CTCKAN  EQU 2                   ; Annahme: CTC-Kanal 2 ist frei
CTCPORT EQU 080H+CTCKAN         ; I/O-Port des CTC-Kanals (082H)
VEKTOR  EQU 0FD40H+2*CTCKAN     ; Adresse des Interrupt-Vektors in der Tabelle (0FD44H)

SND_MUS EQU %00000001           ; Music On flag
SND_SFX EQU %00000010           ; SFX On flag

        MODULE IRQ
ON:
        DI                      ; Interrupts sperren waehrend der Umstellung
        LD   HL,(VEKTOR)        ; Alten Interrupt-Vektor sichern
        LD   (OLDVEK),HL
        LD   HL,ISR             ; Neue Service-Routine eintragen
        LD   (VEKTOR),HL
        LD   A,040H             ; Interrupt-Vektorbasis (Low-Byte) setzen
        OUT  (080H),A           ; An CTC-Kanal 0 schreiben (Basis fuer alle 4 Kanaele)
        LD   A,0A7H             ; Steuerwort: Int an, Timer-Modus, Prescaler /256, Zeitkonstante folgt, Reset, Control
        OUT  (CTCPORT),A        ; An CTC-Kanal 2 senden
        LD   A,146              ; Zeitkonstante (ergibt bei passendem Takt ca. 100 Hz)
        OUT  (CTCPORT),A        ; Timer starten
        EI                      ; Interrupts wieder freigeben
        RET

OFF:
        DI                      ; Interrupts sperren
        LD   A,03H              ; Kanal stoppen (Software-Reset, Int aus)
        OUT  (CTCPORT),A
        LD   HL,(OLDVEK)        ; Alten Interrupt-Vektor wiederherstellen
        LD   (VEKTOR),HL
        EI                      ; Interrupts wieder freigeben
        RET

OLDVEK: DW 0                    ; Speicher fuer den urspruenglichen Interrupt-Vektor
TEILER: DB 0                    ; Software-Teiler (halbiert 100 Hz auf 50 Hz)

ISR:    PUSH AF                 ; Kompletter Kontext-Save: Hauptregistersatz
        PUSH BC
        PUSH DE
        PUSH HL
        PUSH IX                 ; Indexregister sichern
        PUSH IY
        EXX                     ; Auf Schattenregistersatz umschalten
        PUSH BC
        PUSH DE
        PUSH HL
        EXX
        EX   AF,AF'             ; Schatten-AF sichern
        PUSH AF
        EX   AF,AF'

        LD   HL,TEILER          ; 100 Hz -> 50 Hz halbieren
        LD   A,(HL)
        XOR  1                  ; Bit 0 toggeln (0 -> 1 -> 0)
        LD   (HL),A
        JR   Z,.ENDE            ; Nur bei jedem zweiten Interrupt (50 Hz) Sound updaten

        LD   A,(SNDFLG)         ; Sound-Flags laden
        RRA                     ; Bit 0 (Musik an/aus) ins Carry-Flag schieben
        CALL C,PT3.TICK         ; Wenn Bit 0 == 1: PT3-Musik einen Tick weiterspielen

        LD   A,(SNDFLG)         ; Lade SFX-Config / Sound-Flags
        AND  SND_SFX            ; SFX spielen erlaubt?
        CALL NZ,SFX_UPDATE      ; Soundeffekte aktualisieren (nach der Musik, damit SFX Vorrang haben!)

.ENDE:  EX   AF,AF'             ; Kompletter Kontext-Restore (exakt umgekehrte Reihenfolge)
        POP  AF
        EX   AF,AF'
        EXX
        POP  HL
        POP  DE
        POP  BC
        EXX
        POP  IY
        POP  IX
        POP  HL
        POP  DE
        POP  BC
        POP  AF
        EI                      ; Interrupts wieder freigeben
        RETI                    ; Return from Interrupt (signalisiert dem CTC/Peripherie das Ende)

        ENDMODULE