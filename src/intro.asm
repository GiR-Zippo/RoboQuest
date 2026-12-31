; ============================================================================
; Intro-Bild laden, Raum 1 vorladen und auf Taste (Entprellung) warten
; ============================================================================
SCR_FCB:        DB 34,"INTROIMGBIN",34,",S",0
MUSIC           EQU  9360H                      ; frei, sobald der Raum ins Banking kopiert ist
MUS_FCB:        DB  34,"INTROMUSBIN",34,0
SND_MUS         EQU %00000001                   ; Music On flag

INTRO:
        XOR  A                  ; A = 0
        LD   (CAM),A            ; Kamera-/Scroll-Offset auf 0 zurücksetzen
        LD   HL,SCR_FCB         ; Zeiger auf Beschreibung/FCB von BILD.SCR setzen
        CALL LOADFILE           ; Blendet ROM ein, aktiviert IRQ, ruft 70C5H, sperrt IRQ
        CALL VSYNC              ; Auf Vertikal-Austastlücke (VSync) warten (flimmerfrei)
        CALL SETCAM             ; GDC/Kamera-Ansicht auf (CAM) anwenden -> Intro sichtbar
        ; Preload Raum1
        LD   A,1                ; Raumnummer 1 wählen
        LD   (ROOMNR),A         ; Aktuellen Raum-Merker auf 1 setzen
        CALL LOADROOMFILE       ; RAUM1.BIN nach 9000H laden (nutzt intern LOADFILE)
        CALL COPYROOM           ; Copy Room to Bank 1

        LD   a,(SNDFLG)         ; Musik spielen?
        AND  SND_MUS
        JR   Z,INTRO1           ; Nein? Dann nicht

        LD   HL,MUS_FCB
        CALL LOADFILE
        LD   HL,MUSIC
        CALL PT3.START

INTRO1:
        CALL VSYNC
        CALL PT3.TICK
        LD   HL,KEYS+6          ; Zeiger auf den gewünschten Tasten-Eintrag in KEYS
        CALL KEY                ; Tastenstatus abfragen (Z/NZ je nach Routine)
        JR   NZ,INTRO1          ; Solange Taste gedrückt ist: warten (erst loslassen)
INTRO2:
        CALL VSYNC
        CALL PT3.TICK
        LD   HL,KEYS+6          ; Gleichen Tasten-Eintrag erneut prüfen
        CALL KEY                ; Aktuellen Tastenstatus lesen
        JR   Z,INTRO2           ; Solange Taste nicht gedrückt ist: warten (dann drücken)
        JP   PT3.STOP
        RET                     ; Intro beenden und zum Aufrufer zurückkehren

