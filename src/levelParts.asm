        MODULE LEVELPARTS
; --- Level aus mehreren 64er-Teilen ---
PARTBUF EQU  0A000H             ; partN.bin, max. 5 Teile
PSIZE   EQU  1632               ; 864 (MAP, Gegner, Roehren) + 768 (Untergrund)

LOADPARTS:                      ; nach LEVEL.LOAD / COPYBANK
        XOR  A
        LD   (PART),A
        LD   A,(LEVEL.ROOMNR)
        ADD  A,'0'
        LD   (PARTCH),A
        LD   HL,PART_FCB
        CALL LOADFILE
        XOR  A
        JP   LOADPART 

PARTADR:                        ; A = Teil -> HL
        LD   HL,PARTBUF
        LD   DE,PSIZE
        OR   A
        RET  Z
.l:     ADD  HL,DE
        DEC  A
        JR   NZ,.l
        RET

SAVEPART:                       ; Muenzen und Gegner behalten
        LD   A,(PART)
        CALL PARTADR
        EX   DE,HL
        LD   HL,MAP
        LD   BC,864
        LDIR
        LD   HL,UMAP
        LD   BC,768
        LDIR
        RET

LOADPART:                       ; A = Teil
        LD   (PART),A
        CALL PARTADR
        LD   DE,MAP
        LD   BC,864
        LDIR
        LD   DE,UMAP
        LD   BC,768
        LDIR
        RET

COUNTALL:                       ; -> E = Muenzen aller Teile
        LD   E,0
        LD   A,(FLAGS+31)
.l:     DEC  A
        PUSH AF
        PUSH DE
        CALL PARTADR
        POP  DE
        CALL COUNTCOINS
        LD   BC,96              ; Gegner + Roehren ueberspringen
        ADD  HL,BC
        CALL COUNTCOINS
        POP  AF
        OR   A
        JR   NZ,.l
        RET

EDGE:                           ; Rand erreicht -> Nachbarteil
        LD   A,(LEVEL)
        OR   A
        RET  NZ                 ; nur oben
        LD   A,(DX)
        CP   1
        JR   Z,.right
        CP   0FFH
        RET  NZ
        LD   A,(POSX)
        OR   A
        RET  NZ
        LD   A,(PART)
        OR   A
        RET  Z
        DEC  A
        LD   C,251              ; neues POSX
        JR   .go
.right: LD   A,(POSX)
        CP   252
        RET  C
        LD   A,(FLAGS+31)
        LD   B,A
        LD   A,(PART)
        INC  A
        CP   B
        RET  NC
        LD   C,1
.go:    POP  HL                 ; nicht zum Aufrufer zurueck
        PUSH AF
        LD   A,C
        LD   (POSX),A
        LD   (OLDX),A
        LD   A,(POSY)
        LD   (OLDY),A
        CALL SAVEPART
        POP  AF
        CALL LOADPART
        LD   A,(POSX)
        CP   128
        LD   A,0
        JR   C,.cam
        LD   A,CAMMAX
.cam:   LD   (CAM),A
        CALL GDC.WAITVSYNC
        CALL SETCAM
        LD   A,(CAM)
        LD   B,80
.draw:  PUSH AF
        PUSH BC
        CALL DRAWCOL
        POP  BC
        POP  AF
        INC  A
        DJNZ .draw
        CALL PLAYER
        JP   LOOP

; ---------------------------------------------------------------------------
; COUNTCOINS - Muenzen in der Map zaehlen
; ---------------------------------------------------------------------------
; Zweck:    Durchsucht 768 Map-Tiles (32x24) ab HL und zaehlt alle Felder,
;           die dem Wert COIN entsprechen.
; Eingang:  HL = Startadresse der MAP im RAM
;           E  = Startwert des Zaehlers (muss vorher auf 0 gesetzt sein!)
; Ausgang:  E  = Anzahl der gefundenen Muenzen (max. 255)
; Aendert:  A, BC, E, HL, Flags
; ---------------------------------------------------------------------------
COUNTCOINS:
        LD   BC,768             ; 768 Map-Tiles durchsuchen (32x24 o. ä.)
LR3:    LD   A,(HL)             ; Aktuellen Tile-Code aus der Map laden
        CP   COIN               ; Münze?
        JR   NZ,LR4             ; Nein -> weiter
        INC  E                  ; Münzzähler in E erhöhen (Achtung: E vorher auf 0 setzen)
LR4:    INC  HL                 ; Nächstes Map-Feld
        DEC  BC                 ; Restzähler dekrementieren
        LD   A,B                ; Prüfen, ob BC == 0
        OR   C
        JR   NZ,LR3             ; Noch nicht fertig -> weiter
        RET

PART:     DB 0
PART_FCB: DB 34,"PART"
PARTCH:   DB "1   BIN",34,0

        ENDMODULE