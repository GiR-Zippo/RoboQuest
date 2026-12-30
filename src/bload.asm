; ============================================================================
; Raumdaten laden (RAUMn.BIN -> 9000H) und generischer ROM-Lader-Wrapper
; ============================================================================
LOADROOMFILE:
        LD   A,(ROOMNR)         ; Aktuelle Raumnummer (0..9) aus RAM laden
        ADD  A,'0'              ; In ASCII-Ziffer ('0'..'9', 30H..39H) wandeln
        LD   (ROOMCH),A         ; Ziffer in den Dateinamen/FCB (z. B. RAUMn.BIN) patchen
        LD   HL,ROOM_FCB        ; Zeiger auf Beschreibung/FCB der Raumdatei setzen
        JP   LOADFILE           ; Tail-Call: in LOADFILE springen, Rücksprung geht an Aufrufer von LOADRM

LOADFILE:                       ; HL = BASIC-Text/FCB "NAME    EXT"[,S]
        CALL BANKROM            ; ROM-Slot (OLDSLOT) einblenden, damit 70C5H erreichbar ist
        EI                      ; Interrupts für Disk-/Systemroutine freigeben
        CALL 70C5H              ; BASIC-ROM-Laderoutine ausführen (BLOAD)
        DI                      ; Interrupts wieder sperren; Achtung: kein BANKRAM vor Rücksprung!
        CALL BANKRAM            ; Bank 1
        RET

ROOM_FCB: DB 34,"RAUM"
ROOMCH:   DB "1   BIN",34,0
ROOMNR:   DB 1
SPSAVE:   DW 0