AYBAS   EQU 0A0H        ; weglassen, falls pt3.asm mit eingebunden ist

TON     EQU %00000001   ; BIC-AY: 1 = an
RAUSCH  EQU %00001000

SND_SFX EQU %00000010   ; SFX On flag

SFX_PTR: dw 0

SFX_PLAY:                       ; Startet einen SFX; HL = Zeiger auf Effektdaten
        LD      A,(SNDFLG)      ; Sound-Flags / Konfiguration laden
        AND     SND_SFX         ; Pruefen, ob SFX-Wiedergabe aktiv ist
        RET     Z               ; Deaktiviert -> sofort zurueck
        LD      (SFX_PTR),HL    ; Aktuellen Effektzeiger speichern
        RET

SFX_UPDATE:                     ; 1x pro Frame aufrufen; spielt naechsten Frame des SFX
        LD      A,(SNDFLG)      ; Lade SFX-Config / Sound-Flags
        AND     SND_SFX         ; SFX spielen erlaubt?
        RET     Z               ; Nein -> raus hier

        LD      HL,(SFX_PTR)    ; Aktuellen Zeiger auf Effektdaten holen
        LD      A,H             ; High-Byte pruefen
        OR      L               ; HL == 0000h? (Kein aktiver Effekt)
        RET     Z               ; Inaktiv -> nichts tun

        LD      A,(HL)          ; Byte 0: Lautstaerke (Kanal A, R8)
        INC     HL              ; Auf naechstes Datenbyte zeigen
        CP      0FFh            ; Endemarkierung (0FFh)?
        JR      Z,.STOP         ; Ende erreicht -> SFX stoppen

        LD      E,A             ; Wert fuer PSG-Register uebergeben
        LD      A,8             ; R8: Amplitude Kanal A
        CALL    PSG_WR          ; Lautstaerke schreiben

        LD      A,(HL)          ; Byte 1: Mixerbits (Tone/Noise Enable)
        INC     HL              ; Auf Periode low zeigen
        CALL    PSG_MIX         ; Mixer-Register R7 teilaktualisieren

        XOR     A               ; R0: Tonperiode Kanal A (Low-Byte)
        LD      E,(HL)          ; Low-Byte aus Effektstream lesen
        INC     HL              ; Auf Periode high zeigen
        CALL    PSG_WR          ; R0 schreiben

        LD      A,1             ; R1: Tonperiode Kanal A (High-Byte)
        LD      E,(HL)          ; High-Byte aus Effektstream lesen
        INC     HL              ; Auf naechsten Frame-Eintrag zeigen
        CALL    PSG_WR          ; R1 schreiben

        LD      (SFX_PTR),HL    ; Aktualisierten Zeiger fuer naechsten Frame sichern
        LD      A,6             ; R6: Rauschperiode (Noise Period)
        LD      E,16            ; Fester Wert (16) fuer Rauschen
        JR      PSG_WR          ; Schreiben und per RET aus PSG_WR zurueck

.STOP:  LD      HL,0            ; Zeiger loeschen (SFX als beendet markieren)
        LD      (SFX_PTR),HL
        LD      A,8             ; R8: Amplitude Kanal A
        LD      E,0             ; Lautstaerke auf 0 (stumm)
        CALL    PSG_WR
        XOR     A               ; A = 0; faellt in PSG_MIX (schaltet Tone/Noise-Bits aus)

PSG_MIX:                        ; A = Mixerbits; obere Portbits (I/O-Richtung) bleiben erhalten
        LD      C,A             ; Mixerbits in C sichern
        LD      A,7             ; R7: Mixer / Enable Register waehlen
        OUT     (AYBAS),A       ; Registeradresse an PSG senden
        IN      A,(AYBAS)       ; Aktuellen R7-Wert zuruecklesen (falls Hardware es unterstuetzt)
        AND     0C0h            ; Bit 6-7 (I/O-Port-Bits) beibehalten, Rest loeschen
        OR      C               ; Neue Mixerbits einblenden
        LD      E,A             ; Fertigen Wert nach E
        LD      A,7             ; Zielregister wieder R7

PSG_WR:                         ; Schreibt Wert E in PSG-Register A
        OUT     (AYBAS),A       ; Registerindex an PSG-Adressport ausgeben
        LD      A,E             ; Datenwert laden
        OUT     (AYBAS+1),A     ; Daten an PSG-Datenport ausgeben
        RET

; Lautstärke, Mixer, Periode low, high
sfx_coin:
        db 13,TON,112,0
        db 13,TON,112,0
        db 13,TON,112,0
        db 13,TON,84,0
        db 13,TON,84,0
        db 12,TON,84,0
        db 11,TON,84,0
        db 9,TON,84,0
        db 7,TON,84,0
        db 5,TON,84,0
        db 3,TON,84,0
        db 0FFh

sfx_jump:
        db 11,TON,low 400,high 400
        db 11,TON,low 350,high 350
        db 11,TON,low 300,high 300
        db 10,TON,low 260,high 260
        db 9,TON,220,0
        db 7,TON,190,0
        db 0FFh

sfx_stomp:
        db 14,RAUSCH,0,0
        db 12,RAUSCH,0,0
        db 9,RAUSCH,0,0
        db 5,RAUSCH,0,0
        db 0FFh

sfx_pipe:
        db 12,TON,150,0
        db 12,TON,200,0
        db 12,TON,low 260,high 260
        db 12,TON,low 330,high 330
        db 12,TON,150,0
        db 12,TON,200,0
        db 12,TON,low 260,high 260
        db 12,TON,low 330,high 330
        db 10,TON,low 420,high 420
        db 8,TON,low 520,high 520
        db 0FFh