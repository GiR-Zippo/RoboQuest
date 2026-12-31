    MODULE LEVEL
; ============================================================================
; Raumdaten laden (RAUMn.BIN -> 9000H) und generischer ROM-Lader-Wrapper
; ============================================================================
LOAD:
        LD   A,(ROOMNR)         ; Aktuelle Raumnummer (0..9) aus RAM laden
        ADD  A,'0'              ; In ASCII-Ziffer ('0'..'9', 30H..39H) wandeln
        LD   (ROOMCH),A         ; Ziffer in den Dateinamen/FCB (z. B. RAUMn.BIN) patchen
        LD   HL,ROOM_FCB        ; Zeiger auf Beschreibung/FCB der Raumdatei setzen
        JP   LOADFILE           ; Tail-Call: in LOADFILE springen, Rücksprung geht an Aufrufer von LOADRM

; ----------------------------------------------------------------------------
; COPYBANK: Kopiert die Raumdaten in Bank 1 und liest die Flags
; ----------------------------------------------------------------------------
COPYBANK:
        LD   A,(FLAGSRC+30)     ; Anzahl Gegner-Sets (vom Konverter)
        LD   B,A
        ADD  A,A
        ADD  A,B                ; Sets * 300h
        ADD  A,11H              ; + 1180h Kacheln und Ziffern
        LD   B,A
        LD   C,80H              ; Low-Byte = 80h -> BC = Sets*300h + 1180h

        LD   HL,ROOMGFX         ; Quelle: Raum-Tiles + dynamisch benötigte Gegner-Sets
        LD   DE,TILES           ; Ziel: VRAM-/RAM-Tile-Puffer
        LDIR                    ; Block kopieren (BC Bytes)

        LD   HL,FLAGSRC         ; Quelle: Level-/Tile-Flags
        LD   DE,FLAGS           ; Ziel: aktive Flags
        LD   BC,32              ; 32 Byte kopieren
        LDIR
        RET

; ----------------------------------------------------------------------------
; LOADROOM: Zählt alle Münzen (Kachel-ID 3) in der 768-Byte-Raumkarte (MAP)
;           und fällt direkt in DEAD/SPAWN durch, um den Raum zu initialisieren.
; In:    MAP (768 Bytes), INITCAM, PLAYER, RAM-Variablen (POSX/POSY, OLDX/OLDY,
;        VY, DX, GND, NCOIN)
; Out:   (NCOIN), (POSX/POSY) = (2, 160), (OLDX/OLDY) = (2, 160),
;        (VY) = 0, (DX) = 0, (GND) = 0; Tail-Call über JP PLAYER
;        (Register wie in PLAYER verändert)
; ----------------------------------------------------------------------------
INIT:                           ; Muenzen in beiden Karten zaehlen
        CALL LEVELPARTS.COUNTALL
        LD   A,E
        LD   (NCOIN),A
RESPAWN:                        ; auch Neustart nach Treffer

; ----------------------------------------------------------------------------
; SPAWN: Setzt Kamera, Startkoordinaten und Bewegungsvariablen zurück und
;        zeichnet den Spieler initial per Tail-Call (JP PLAYER).
; In:    INITCAM, PLAYER
; Out:   (POSX/POSY) = (2, 160), (OLDX/OLDY) = (2, 160), (VY) = 0, (DX) = 0,
;        (GND) = 0; springt nach PLAYER (Register wie in PLAYER verändert)
; ----------------------------------------------------------------------------
SPAWN:  XOR  A
        CALL SWAPLV              ; Start immer oben
        CALL INITCAM             ; Kamera, Splitscreen und HUD neu aufbauen
        LD   HL,0A002H           ; L = X (2), H = Y (160)
        LD   (POSX),HL           ; Spieler-Startposition setzen
        LD   (OLDX),HL           ; Alte Position angleichen (vermeidet Dirty-Trail)
        XOR  A
        LD   (VY),A              ; Vertikale Geschwindigkeit nullen
        LD   (DX),A              ; Horizontale Geschwindigkeit nullen
        LD   (GND),A             ; Als „in der Luft“ starten
        JP   PLAYER              ; Spieler zeichnen (Tail-Call)

; ============================================================================
; Routinen für die Münzen
; ============================================================================
; ----------------------------------------------------------------------------
; COINS: Prüft die 4 Eckpunkte der Spieler-Hitbox (POSX..POSX+3, POSY..POSY+15)
;        auf Münzkacheln (ID 3) und sammelt getroffene Münzen ein.
; In:    (POSX), (POSY), TILEAT, ADR, PUT, TILES, (NCOIN), 0AAH (Beleuchtungs-/
;        Beep-Port), RAM-Variablen (HUDF)
; Out:   MAP-Einträge auf 0 gesetzt, (NCOIN) dekrementiert, (HUDF)=1, GDC-VRAM
;        an getroffener Kachel überschrieben; AF, BC, DE, HL verändert
; ----------------------------------------------------------------------------
COINS:  LD   A,(POSY)           ; Obere Hitbox-Kante laden
        LD   C,A
        CALL CROW               ; Obere Zeile (links & rechts) prüfen
        LD   A,(POSY)
        ADD  A,15               ; Untere Hitbox-Kante (POSY + 15)
        LD   C,A
; ----------------------------------------------------------------------------
; CROW: Prüft eine horizontale Zeile C an der linken (POSX) und rechten
;       (POSX+3) Spieler-Kante über CHECK.
; In:    C = Y-Koordinate, (POSX), CHECK
; Out:   Siehe CHECK (fällt in CHECK durch)
; ----------------------------------------------------------------------------
CROW:   LD   A,(POSX)           ; Linke X-Kante
        LD   B,A
        CALL CHECK              ; Links prüfen
        LD   A,(POSX)
        ADD  A,3                ; Rechte X-Kante (Breite 4 Wörter -> +3)
        LD   B,A
; ----------------------------------------------------------------------------
; CHECK: Liest die Kachel an (B,C); bei Münze (ID 3) wird sie gelöscht,
;        im VRAM mit Kachel 0 überzeichnet, per Port 0AAH ein Ton-Blip
;        ausgegeben, NCOIN decremented und HUDF gesetzt.
; In:    B = X-Koordinate, C = Y-Koordinate, TILEAT, ADR, PUT, TILES, (NCOIN)
; Out:   MAP-Feld ggf. 0, GDC-VRAM aktualisiert, (NCOIN)--, (HUDF)=1;
;        AF, BC, DE, HL verändert
; ----------------------------------------------------------------------------
CHECK:  CALL TILEAT             ; Kachel-ID an (B,C) in A, Zeiger in MAP in HL
        CP   COIN               ; Ist Kachel-ID == COIN (3 = Muenze)?
        RET  NZ                 ; Keine Muenze -> sofort zurueck
        LD   (HL),0             ; Muenze aus der MAP loeschen (leeres Feld 0)
        PUSH BC                 ; (B,C) fuer Rueckkehr sichern
        LD   A,C                ; Y-Koordinate holen
        AND  0F0H               ; Y auf 16px-Kachelgrenze abrunden (untere 4 Bits loeschen)
        LD   L,A                ; Ausgerichtetes Y nach L fuer ADR
        LD   A,B                ; X-Koordinate holen
        AND  0FCH               ; X auf 4-Wort-Kachelgrenze abrunden (untere 2 Bits loeschen)
        CALL GDC.ADR            ; VRAM-Adresse in DE berechnen
        LD   HL,TILES           ; Grafikzeiger auf leere Kachel (ID 0)
        CALL GDC.PUT            ; Muenze im GDC-VRAM mit leerer Kachel ueberschreiben
        LD   D,60               ; Ueberbleibsel einer alten Beep-Schleife (wird nicht mehr genutzt)
BLIP:
        LD   HL,sfx_coin        ; Zeiger auf Muenzen-Soundeffekt laden
        CALL SFX_PLAY           ; SFX ueber AY/PSG-Treiber starten

        LD   HL,NCOIN           ; Zeiger auf Zaehler der Restmuenzen
        DEC  (HL)               ; Restmuenzen um 1 verringern
        LD   A,1                ; Flag-Wert 1
        LD   (HUDF),A           ; HUD-Neuzeichnung anfordern
        POP  BC                 ; (B,C) wiederherstellen
        RET                     ; Zurueck zum Aufrufer


ROOM_FCB: DB 34,"RAUM"
ROOMCH:   DB "1   BIN",34,0
ROOMNR:   DB 1
SPSAVE:   DW 0

        ENDMODULE