; ============================================================================
; Sprite logic
; ============================================================================

; ----------------------------------------------------------------------------
; PLAYER: Aktualisiert Blickrichtung, Animationsframe, Dirty-Rect, BG-Puffer
;         und zeichnet den Spieler-Sprite über den µPD7220-GDC aus.
; In:    (POSX/POSY), (OLDX/OLDY), (DX), (GND), (CAM), PLRSPR, TILES, RAM-Variablen
; Out:   (NX/NY), (FACE), (GFX), (WID), (X0), (HGT), (Y0), (YEND), (OFF), (LEFT),
;        BG-Puffer sowie GDC-VRAM verändert; A, BC, DE, HL verändert
; ----------------------------------------------------------------------------
PLAYER: LD   HL,(POSX)        ; L = POSX, H = POSY (falls POSY direkt hinter POSX liegt)
        LD   (NX),HL          ; Neue Position (NX/NY) aus aktueller Spielerposition übernehmen
        LD   A,(DX)           ; Horizontale Bewegung prüfen
        OR   A
        JR   Z,PL1            ; Bei Stillstand Blickrichtung (FACE) beibehalten
        RLCA                  ; Vorzeichenbit (Bit 7) nach Bit 0 rotieren
        AND  1                ; 0 = rechts, 1 = links
        LD   (FACE),A
PL1:    LD   HL,PLRSPR        ; Basisadresse der Spieler-Sprites
        LD   A,(FACE)
        ADD  A,H
        LD   H,A              ; +256 Byte (1 Page) je Blickrichtung
        LD   A,(GND)          ; Bodenkontakt prüfen (0 = in der Luft)
        OR   A
        JP   SPRITE           ; In der Luft: Animationsframe nicht umschalten
        LD   A,(POSX)
        AND  2                ; Grober Schritt-Takt anhand X-Position
        JP   SPRITE
        LD   DE,128           ; Offset auf zweites Animationsbild
        ADD  HL,DE
        JP   SPRITE           ; Sprite zeichnen

; ----------------------------------------------------------------------------
; ENEMY: Wählt im Round-Robin einen von 3 Gegnern aus, bewegt ihn horizontal
;        zwischen seinen Grenzen und zeichnet ihn per Fallthrough in SPRITE.
; In:    (TICK), ENEM-Tabelle (je 5 Byte: X, Y, DX, MinX, MaxX), ENSPR, SPRITE
; Out:   (TICK) zyklisch 3..1, ENEM[i].X/DX, (OLDX/OLDY), (NX/NY), (GFX) verändert;
;        springt über JP SPRITE (Register wie in SPRITE verändert)
; ----------------------------------------------------------------------------
ENEMY:  LD   A,(ENEMCT)         ; Anzahl Gegner aus Bank 0 laden (9349h)
        OR   A                  ; Flags setzen (Z = 1, wenn 0 Gegner vorhanden)
        RET  Z                  ; Keine Gegner -> sofort raus
        LD   C,A                ; C = obere Slot-Grenze (1..ENEMCT)

        LD   HL,TICK          ; Zeiger auf den Round-Robin-/Frame-Zähler
        DEC  (HL)               ; Zähler um 1 herunterzählen
        JR   NZ,EN0           ; Noch nicht abgelaufen -> aktuellen Slot beibehalten
        LD   A,C                ; Wrap-Wert = ENEMCT
        LD   (HL),A             ; Auf N zurücksetzen (Zähler läuft N..1)
EN0:    LD   A,(HL)             ; Aktuellen Slot-Index (1..N) laden
        CP   C                  ; Mit ENEMCT vergleichen (Carry = 1, falls A < C)
        JR   C,EN0_OK           ; Kleiner als Max -> gültig
        JR   Z,EN0_OK           ; Gleich Max -> gültig
        LD   A,C                ; Falls ENEMCT geschrumpft ist, auf C begrenzen
        LD   (HL),A             ; Geklammerten Wert zurückschreiben
EN0_OK: LD   IX,ENEM-6          ; Basis-Offset vor Eintrag 0 (für 1-basierte Schleife)
        LD   DE,6               ; Struct-Größe: 6 Byte pro Gegner

EN1:    ADD  IX,DE              ; Zeiger um einen 6-Byte-Eintrag vorrücken
        DEC  A                  ; Restliche Schritte herunterzählen
        JR   NZ,EN1             ; Bis A == 0 zum Ziel-Gegner laufen

        LD   A,(IX+2)           ; Status/DX des gewählten Gegners laden
        OR   A                  ; Prüfen, ob 0 (tot/inaktiv)
        RET  Z                  ; Inaktiv -> nicht bewegen oder zeichnen

        LD   A,(IX+0)           ; Alte X-Position sichern
        LD   (OLDX),A           ; Für Hintergrund-Restore in SPRITE merken
        LD   A,(IX+1)           ; Alte Y-Position sichern
        LD   (OLDY),A           ; Für Hintergrund-Restore merken
        LD   (NY),A             ; Keine Vertikalbewegung -> neue Y = alte Y
        LD   A,(IX+0)           ; Aktuelle X-Position erneut laden
        ADD  A,(IX+2)           ; X + DX (horizontale Schrittweite) berechnen
        LD   (IX+0),A           ; Neue X-Position im Struct speichern
        LD   (NX),A             ; Neue X-Position für SPRITE übernehmen
        CP   (IX+3)             ; Linke Patrouillengrenze (MinX) erreicht?
        JR   Z,TURN             ; Ja -> Richtung umkehren
        CP   (IX+4)             ; Rechte Patrouillengrenze (MaxX) erreicht?
        JR   NZ,EDRAW           ; Nein -> direkt zum Sprite-Lookup/Draw
TURN:   XOR  A                  ; A = 0, Carry löschen
        SUB  (IX+2)             ; Vorzeichen von DX invertieren (0 - DX)
        LD   (IX+2),A           ; Invertiertes DX zurückschreiben

EDRAW:  LD   HL,ENSPR           ; Basisadresse des ersten Sprite-Sets (Set 0)
        LD   A,(IX+5)           ; Flags/Sprite-ID des Gegners laden (Byte 6 des Structs)
        AND  0F0H               ; Oberes Nibble isolieren (00h, 10h, ..., 0F0h)
        RRCA                    ; Rechts rotieren -> 08h, 18h, ...
        RRCA                    ; -> 04h, 14h, ...
        RRCA                    ; -> 02h, 12h, ...
        RRCA                    ; A = Sprite-Set-ID (0..15)
        OR   A                  ; Z-Flag setzen (prüft, ob ID == 0)
        JR   Z,EDIR             ; Set 0: kein 0300h-Offset nötig
        LD   D,A                ; D = Sprite-ID (High-Byte)
        LD   E,0                ; E = 0 -> DE = ID * 0100h
        LD   B,3                ; Schleifenzähler: 3× 0100h = 0300h pro Set
ESET:   ADD  HL,DE              ; HL um ID * 0100h weiterschalten
        DJNZ ESET               ; Bis alle 3 * 0100h-Schritte addiert sind

EDIR:   BIT  7,(IX+2)           ; Vorzeichenbit von DX prüfen (0 = rechts, 1 = links)
        JR   Z,EFR              ; Rechtsbewegung -> Basis des Sets behalten
        LD   DE,384             ; 3 * 128 Byte = Offset auf Links-Frames
        ADD  HL,DE              ; HL auf Beginn der Links-Animation setzen
EFR:    LD   A,(IX+0)           ; Aktuelle X-Position als Animationsbasis laden
        AND  3                  ; Auf 0..3 maskieren
        CP   3                  ; Frame-Phase 3?
        JR   NZ,EFR1            ; 0, 1, 2 unverändert übernehmen
        LD   A,1                ; Ping-Pong-Fold: 3 -> 1 (Muster 0, 1, 2, 1)
EFR1:   OR   A                  ; Prüfen, ob Frame-Offset 0 ist
        JP   Z,SPRITE           ; Frame 0 -> direkt ohne Addition zeichnen (Tail-Call)
        LD   DE,128             ; Größe eines einzelnen Sprite-Frames (128 Byte)
EFR2:   ADD  HL,DE              ; HL um einen Frame vorrücken
        DEC  A                  ; Restliche Frame-Schritte herunterzählen
        JR   NZ,EFR2            ; Bis Ziel-Frame erreicht ist
        JP   SPRITE             ; Tail-Call: Sprite mit HL ausgeben

; ----------------------------------------------------------------------------
; TOUCH: Prüft Rechteck-Kollision zwischen Spieler (POSX/POSY) und allen 3
;        Gegnern in ENEM; bei Treffer Sprung nach DEAD.
; In:    (POSX), (POSY), ENEM-Tabelle (3 Einträge à 5 Byte: X, Y, ...), DEAD
; Out:   A, B, DE, IX verändert (bei Kollision kein Rücksprung -> JP DEAD)
; ----------------------------------------------------------------------------
TOUCH:  LD   A,(ENEMCT)         ; Anzahl der Gegner aus Bank 0 laden
        OR   A                  ; Z-Flag setzen (0 = keine Gegner vorhanden)
        RET  Z                  ; Nichts zu prüfen -> sofort zurück
        LD   B,A                ; Schleifenzähler für DJNZ setzen
        LD   IX,ENEM            ; Zeiger auf den ersten 6-Byte-Gegner-Eintrag
TO1:    LD   A,(IX+2)           ; Status/DX des aktuellen Gegners laden
        OR   A                  ; Prüfen, ob 0 (tot/inaktiv)
        JR   Z,TO2              ; Inaktiv -> nächsten Gegner prüfen

        LD   A,(POSX)           ; Spieler-X laden
        SUB  (IX+0)             ; Differenz: POSX - ENEM.X
        ADD  A,2                ; Fenster auf [-2 .. +3] verschieben (signed)
        CP   6                  ; Außerhalb [0 .. 5] (Breite 6 px)?
        JR   NC,TO2             ; Ja -> kein X-Treffer, nächsten Gegner prüfen

        LD   A,(POSY)           ; Spieler-Y laden
        SUB  (IX+1)             ; Differenz: POSY - ENEM.Y
        ADD  A,11               ; Fenster auf [-11 .. +11] verschieben (signed)
        CP   23                 ; Außerhalb [0 .. 22] (Höhe 23 px)?
        JR   NC,TO2             ; Ja -> kein Y-Treffer, nächsten Gegner prüfen

        LD   A,(IX+5)           ; Byte 6: unteres Nibble = Flags, oberes = Sprite-ID
        BIT  0,A                ; Bit 0 prüfen (1 = stampfbar / platt hüpfbar)
        JP   Z,DEAD             ; Nicht stampfbar -> Spieler stirbt

        LD   A,(VY)             ; Vertikale Geschwindigkeit des Spielers laden
        OR   A                  ; 0?
        JP   Z,DEAD             ; Steht/schwebt -> kein Stomp
        JP   M,DEAD             ; Negativ (steigt nach oben) -> kein Stomp

        LD   C,A                ; C = aktuelles VY (positiv = nach unten)
        LD   A,(IX+1)           ; ENEM.Y laden
        LD   HL,POSY            ; Zeiger auf POSY (Achtung: HL wird unten für SPRITE überschrieben)
        SUB  (HL)               ; ENEM.Y - POSY (Abstand nach unten)
        ADD  A,C                ; Abstand vor diesem Schritt rekonstruieren
        JP   M,DEAD             ; Schon unter Gegner -> kein Stomp
        CP   6                  ; War vorher weniger als 6 px oberhalb?
        JP   C,DEAD             ; Ja -> kam eher von der Seite/unten

        LD   HL,sfx_stomp       ; Load stomp SFX
        CALL SFX_PLAY           ; Play SFX

        LD   (IX+2),0           ; Gegner als besiegt/tot markieren
        LD   A,(IX+0)           ; Gegner-X für Löschen/Update übernehmen
        LD   (OLDX),A
        LD   (NX),A
        LD   A,(IX+1)           ; Gegner-Y für Löschen/Update übernehmen
        LD   (OLDY),A
        LD   (NY),A
        LD   A,-8               ; Nach oben abprallen lassen
        LD   (VY),A
        LD   HL,BLANK           ; Leeres Tile/Sprite laden
        JP   SPRITE             ; Gegner-Sprite löschen (Tail-Call)
TO2:    LD   DE,6               ; Struct-Größe eines Gegners (X, Y, Status, ...)
        ADD  IX,DE              ; Auf nächsten Gegner vorrücken
        DJNZ TO1                ; B dekrementieren; falls != 0, weiter mit TO1
        RET

; ============================================================================
; Sprite low level logic
; ============================================================================

; ----------------------------------------------------------------------------
; SPRITE: Berechnet das Dirty-Rect aus alter/neuer Position, clippt es auf
;         das Kamerafenster [CAM..CAM+79], kopiert den Hintergrund aus TILES
;         in den BG-Puffer, blendet das Sprite ein und gibt es via GDC aus.
; In:    HL = Sprite-Grafikzeiger (GFX), (NX), (NY), (OLDX), (OLDY), (CAM),
;        TILES, RAM-Variablen (WID, X0, HGT, Y0, YEND, OFF, LEFT, BG)
; Out:   (GFX), (WID), (X0), (HGT), (Y0), (YEND), (OFF), (LEFT), BG-Puffer
;        sowie GDC-VRAM verändert; AF, BC, DE, HL verändert
; ----------------------------------------------------------------------------
; alt = OLDX/OLDY, neu = NX/NY, HL = Grafik
SPRITE: LD   (GFX),HL          ; Aktuellen Sprite-Zeiger merken
        LD   A,(NX)
        LD   HL,OLDX
        CALL SPAN             ; B = Min-X, A = Spannweite |NX - OLDX|
        ADD  A,4              ; Sprite-Breite (4 Einheiten) addieren -> Dirty-Rect-Breite
        LD   (WID),A
        LD   A,B
        LD   (X0),A           ; Linker Rand des Dirty-Rects
        LD   A,(NY)
        LD   HL,OLDY
        CALL SPAN             ; B = Min-Y, A = Spannweite |NY - OLDY|
        ADD  A,16             ; Sprite-Höhe (16 Zeilen) addieren -> Dirty-Rect-Höhe
        LD   (HGT),A
        LD   C,B              ; C = oberer Rand (Y0) zwischenspeichern
; auf das sichtbare Fenster CAM..CAM+79 beschneiden
        LD   A,(CAM)
        LD   B,A
        LD   A,(X0)
        SUB  B                ; X0 relativ zur Kamera
        JR   NC,CL1           ; Nicht links aus dem Fenster herausragend
        LD   HL,WID
        ADD  A,(HL)           ; Restbreite nach Clipping links
        RET  NC               ; Komplett links außerhalb
        RET  Z
        LD   (HL),A           ; Sichtbare Breite kürzen
        LD   A,B
        LD   (X0),A           ; X0 auf linken Fensterrand klemmen
        JR   ROW
CL1:    CP   80               ; Sichtfensterbreite = 80
        RET  NC               ; Komplett rechts außerhalb
        LD   E,A
        LD   A,80
        SUB  E                ; Maximale Restbreite bis zum rechten Rand
        LD   HL,WID
        CP   (HL)
        JR   NC,ROW           ; Passt komplett ins Fenster
        LD   (HL),A           ; Rechte Überlappung abschneiden
ROW:    LD   A,C
        LD   (Y0),A           ; Oberer Rand des Dirty-Rects
        LD   HL,HGT
        ADD  A,(HL)
        LD   (YEND),A         ; Exklusives/unteres Ende in Y
; 1 - Hintergrund spaltenweise kopieren (Puffer: 10 Byte je Zeile)
        LD   A,(X0)
        LD   B,A              ; B = aktuelle X-Spalte
        LD   DE,BG            ; DE = Zielzeiger im Hintergrundpuffer
        LD   A,(WID)          ; A = Anzahl zu sichernder Spalten
BGC:    PUSH AF
        PUSH DE
        PUSH BC
        LD   A,(Y0)
        LD   C,A              ; C = aktuelle Y-Zeile
        LD   A,(HGT)
        LD   (LEFT),A         ; Verbleibende Zeilen für diese Spalte
BGT:    PUSH DE
        CALL TILEAT           ; Kachel-ID an (B,C) ermitteln
        LD   H,A
        LD   L,0
        SRL  H
        RR   L                ; HL = Kachel-ID * 128 (Byte-Offset in TILES)
        LD   A,C
        AND  15               ; Zeile innerhalb der 16px-Kachel
        ADD  A,A
        ADD  A,A
        ADD  A,A              ; * 8
        LD   E,A
        LD   A,B
        AND  3                ; Spalte/Wort-Offset innerhalb der Kachel
        ADD  A,A
        ADD  A,E
        LD   E,A
        LD   D,0
        ADD  HL,DE
        LD   DE,TILES
        ADD  HL,DE            ; HL = Adresse der Kacheldaten an (B,C)
        LD   A,C              ; E = Zeilen bis zum Kachelende (16 - (C mod 16))
        AND  15
        NEG
        ADD  A,16
        LD   E,A
        LD   A,(LEFT)
        CP   E
        JR   NC,BG1           ; Mehr Zeilen nötig als bis Kachelende übrig sind
        LD   E,A              ; Sonst nur verbleibende Zeilen kopieren
BG1:    SUB  E
        LD   (LEFT),A         ; Restzeilen aktualisieren
        LD   A,C
        ADD  A,E
        LD   C,A              ; C auf nächste Kachelgrenze/Zeile vorrücken
        LD   A,E
        POP  DE               ; DE = Ziel im BG-Puffer wiederherstellen
        PUSH BC
        LD   B,A              ; B = Schleifenzähler für diese Kachelscheibe
BG2:    LD   A,(HL)           ; 1. Byte des Worts sichern
        LD   (DE),A
        INC  HL
        INC  DE
        LD   A,(HL)           ; 2. Byte des Worts sichern
        LD   (DE),A
        LD   A,L              ; Nächste Zeile in TILES (+8 inkl. vorherigem INC HL)
        ADD  A,7
        LD   L,A
        JR   NC,BG3
        INC  H
BG3:    LD   A,E              ; Nächste Zeile in BG (+10 inkl. vorherigem INC DE)
        ADD  A,9
        LD   E,A
        JR   NC,BG4
        INC  D
BG4:    DJNZ BG2
        POP  BC
        LD   A,(LEFT)
        OR   A
        JR   NZ,BGT           ; Bis HGT abgearbeitet ist, nächste Kachel laden
        POP  BC
        INC  B                ; Nächste X-Spalte
        POP  DE
        INC  DE
        INC  DE               ; BG-Spaltenbasis um 2 Byte (1 Wort) weiterschalten
        POP  AF
        DEC  A
        JR   NZ,BGC
; 2 - Figur darueberlegen, leere Worte ueberspringen
        LD   A,(X0)
        LD   B,A
        LD   A,(NX)
        SUB  B                ; X-Offset des Sprites innerhalb des Dirty-Rects
        LD   (OFF),A
        LD   B,0              ; B = Sprite-Spalte (0..3)
OVC:    LD   A,(OFF)
        ADD  A,B
        LD   HL,WID
        CP   (HL)             ; Clipping rechts am Dirty-Rect prüfen
        JR   NC,OVN
        ADD  A,A              ; * 2 Byte pro Wort
        LD   E,A
        LD   A,(Y0)
        LD   C,A
        LD   A,(NY)
        SUB  C                ; Y-Offset des Sprites innerhalb des Dirty-Rects
        LD   D,A
        ADD  A,A
        ADD  A,A
        ADD  A,D
        ADD  A,A              ; * 10 (Zeilenbreite von BG)
        ADD  A,E
        LD   E,A
        LD   D,0
        LD   HL,BG
        ADD  HL,DE            ; HL -> Ziel im BG-Puffer
        EX   DE,HL            ; DE -> BG-Puffer
        PUSH BC
        LD   C,B
        SLA  C                ; C = Sprite-Spalte * 2
        LD   B,0
        LD   HL,(GFX)
        ADD  HL,BC            ; HL -> Sprite-Grafikspalte
        LD   B,16             ; 16 Sprite-Zeilen
OV1:    LD   A,(HL)
        INC  HL
        OR   (HL)             ; Wort auf Transparenz (0) prüfen
        JR   Z,OV2            ; Komplett leeres Wort überspringen
        LD   C,A              ; Maske aus beiden Nibbles/Bits aufbauen
        RRCA
        RRCA
        RRCA
        RRCA
        OR   C
        CPL
        LD   C,A
        DEC  HL
        LD   A,(DE)           ; Hintergrund-Byte 1 maskieren & Sprite einblenden
        AND  C
        OR   (HL)
        LD   (DE),A
        INC  HL
        INC  DE
        LD   A,(DE)           ; Hintergrund-Byte 2 maskieren & Sprite einblenden
        AND  C
        OR   (HL)
        LD   (DE),A
        DEC  DE
OV2:    LD   A,L              ; Nächste Zeile in GFX (+8 inkl. vorherigem INC HL)
        ADD  A,7
        LD   L,A
        JR   NC,OV3
        INC  H
OV3:    LD   A,E              ; Nächste Zeile in BG (+10)
        ADD  A,10
        LD   E,A
        JR   NC,OV4
        INC  D
OV4:    DJNZ OV1
        POP  BC
OVN:    INC  B
        LD   A,B
        CP   4                ; Sprite ist 4 Wörter breit
        JR   C,OVC
; 3 - Ausgeben
        LD   A,(Y0)
        LD   C,A              ; Start-Zeile
        LD   HL,BG            ; Zeiger auf composierten Puffer
OUTR:   PUSH HL
        LD   L,C
        LD   A,(X0)
        CALL ADR              ; GDC-Adresse für (X0, C) berechnen
        CALL CURS             ; Cursor/DMA-Startadresse setzen
        CALL FIGS             ; Figuren-/Zeilenparameter an GDC senden
        CALL WAITFIFO         ; Auf freien GDC-FIFO warten
        LD   A,20H            ; GDC-Kommando: Daten schreiben (WDATA)
        OUT  (GDC_CMD_PORT),A
        POP  HL
        PUSH HL
        PUSH BC
        LD   A,(WID)
        ADD  A,A              ; Bytes = Wörter * 2
        LD   B,A
        LD   C,GDC_STATUS_PORT
        OTIR                  ; Zeile an GDC ausgeben
        POP  BC
        POP  HL
        LD   DE,10            ; Nächste Zeile im BG-Puffer
        ADD  HL,DE
        INC  C
        LD   A,(YEND)
        CP   C
        JR   NZ,OUTR          ; Bis YEND alle Zeilen ausgeben
        RET

; ----------------------------------------------------------------------------
; SPAN: Berechnet Minimum und Spannweite zweier 8-Bit-Werte (Dirty-Span).
; In:    A = neuer Wert, (HL) = alter/Minimum-Wert
; Out:   B = kleinerer Wert, A = |neu - alt|; C verändert
; ----------------------------------------------------------------------------
SPAN:   LD   B,(HL)           ; B = Minimum (alter Wert), A = neuer Wert
        SUB  B
        RET  NC               ; A >= B: B bleibt Min, A = Differenz
        NEG                   ; Sonst Differenz positiv machen
        LD   C,A
        LD   A,B
        SUB  C
        LD   B,A              ; B = neuer Min-Wert (A)
        LD   A,C              ; A = |neu - alt|
        RET