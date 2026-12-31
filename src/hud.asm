; ----------------------------------------------------------------------------
; HUD: Formatiert (NCOIN) als zweistellige Ziffernanzeige (Zehner + Einer)
;      im oberen HUD-Bereich (4000H+68 und 4000H+72) und löscht HUDF.
; In:    (NCOIN), TGFX, PUT, TILES
; Out:   (HUDF)=0, GDC-VRAM an 4000H+68 / +72 beschrieben; AF, BC, DE, HL verändert
; ----------------------------------------------------------------------------
HUD:    XOR  A
        LD   (HUDF),A           ; Pending-HUD-Update-Flag zurücksetzen
        LD   A,(NCOIN)          ; Verbleibende Münzen laden
        LD   B,DIG0-1           ; Basis-Tile-Offset für Zehnerziffer (3 + Zehner)
HU1:    INC  B                  ; Zehner-Tile-ID erhöhen
        SUB  10                 ; Zehner abziehen
        JR   NC,HU1             ; Solange >= 0, weiter subtrahieren
        ADD  A,DIG0+10          ; Rest (-10..-1) auf Einer-Tile-ID (4..13) abbilden
        PUSH AF                 ; Einer-Tile-ID sichern
        LD   A,B                ; Zehner-Tile-ID nach A
        LD   DE,4000H+68        ; VRAM-Ziel für Zehnerstelle
        CALL DIGIT              ; Zehner-Sprite zeichnen
        POP  AF                 ; Einer-Tile-ID wiederherstellen
        LD   DE,4000H+72        ; VRAM-Ziel für Einerstelle
; ----------------------------------------------------------------------------
; DIGIT: Lädt die Grafik für Kachel-ID A und schreibt sie per Tail-Call (PUT)
;        nach VRAM DE.
; In:    A = Kachel-ID, DE = Ziel-VRAM-Adresse, TGFX, PUT, TILES
; Out:   GDC-VRAM ab DE beschrieben; AF, BC, DE, HL verändert
; ----------------------------------------------------------------------------
DIGIT:  PUSH DE                 ; Ziel-VRAM-Adresse sichern
        CALL TGFX               ; HL = TILES + A * 128
        POP  DE                 ; Zieladresse wiederherstellen
        JP   GDC.PUT            ; 16 Zeilen nach DE kopieren (Tail-Call)
