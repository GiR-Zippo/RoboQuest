LOADFILE:                       ; HL = BASIC-Text/FCB "NAME    EXT"[,S]
        CALL BANKROM            ; ROM-Slot (OLDSLOT) einblenden, damit 70C5H erreichbar ist
        EI                      ; Interrupts für Disk-/Systemroutine freigeben
        CALL 70C5H              ; BASIC-ROM-Laderoutine ausführen (BLOAD)
        DI                      ; Interrupts wieder sperren; Achtung: kein BANKRAM vor Rücksprung!
        CALL BANKRAM            ; Bank 1
        RET
