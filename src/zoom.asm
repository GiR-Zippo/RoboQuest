; ----------------------------------------------------------------------------
; SET_ZOOM: Setzt µPD7220/U82720 Display- und GCHR-Zoom (Befehl 46H)
; In:    A = Zoom-Faktor (0..15 -> 1x..16x)
; Out:   A, F verändert (HL/BC ggf. in GDC_WAIT sichern, falls benötigt)
; ----------------------------------------------------------------------------
SET_ZOOM:
        AND  0FH                ; Auf 0..15 begrenzen
        RLCA
        RLCA
        RLCA
        RLCA                    ; Ins obere Nibble (Display-Zoom); GCHR = 0
        LD   C,A                ; Parameterbyte sichern

        CALL WAITFIFO           ; Warten, bis FIFO Platz hat (Bit 1 = FULL, je nach Board)
        LD   A,46H              ; ZOOM-Kommando
        OUT  (GDC_CMD_PORT),A

        CALL WAITFIFO
        LD   A,C                ; Zoom-Parameter senden
        OUT  (GDC_STATUS_PORT),A
        RET

; ----------------------------------------------------------------------------
; ZOOM_INTRO: Startet vergrößert (z. B. 4x) und zoomt auf 1x (0) herunter
; ZOOM_OUT:   Zoomt von 1x (0) auf einen Endwert (z. B. 4x) hoch
; Nutzt SET_ZOOM (Befehl 46H) und VSYNC für gleichmäßiges Tempo
; ----------------------------------------------------------------------------
ZOOM_STEP_DELAY EQU 6           ; VSYNC-Ticks pro Zoom-Stufe

ZOOM_INTRO:
        LD   A,3                ; Start-Stufe (z. B. 3 -> 4x Display-Zoom, je nach Chip-Mapping)
        CALL SET_ZOOM
ZI_LOOP:
        LD   B,ZOOM_STEP_DELAY
        CALL VSYNC
        DEC  A
        CP   0FFH               ; Unter 0 gelaufen?
        RET  Z
        PUSH AF
        CALL SET_ZOOM
        POP  AF
        JR   ZI_LOOP

ZOOM_OUT:
        LD   A,0                ; Start bei 1x (0)
        LD   C,4                ; Ziel-Stufe (z. B. 4)
ZO_LOOP:
        CALL SET_ZOOM
        LD   B,ZOOM_STEP_DELAY
        CALL VSYNC
        INC  A
        CP   C
        JR   C,ZO_LOOP
        CALL SET_ZOOM           ; Zielwert final setzen
        RET
    