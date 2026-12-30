        ORG  0C000H

; Ram Bank 0
MAP     EQU  9000H          ; MapData           Bank 0
ENEM    EQU  9300H          ; EnemyData         Bank 0
ENEMCT  EQU  934FH          ; EnemyCount        Bank 0
PIPES   EQU  9350H          ; PipeData          Bank 0
UMAPSRC EQU  9360H          ; Untergrundkarte in der Raumdatei
FLAGSRC EQU  9660H          ; 32 Byte Kachel-Flags in der Raumdatei
ROOMGFX EQU  9680H          ; Temporärer 
DONE    EQU  0BFFFH

; Ram Bank 1
TILES   EQU  4000H          ; MapTiles          Bank 1
ENSPR   EQU  5180H          ; EnemyTile         Bank 1
FLAGS   EQU  7400H          ; TileFlags im Banking-RAM, muss auf xx00H liegen
UMAP    EQU  7000H          ; Untergrundkarte im Banking-RAM


COIN    EQU  24             ; hinter die 24 Maptiles
DIG0    EQU  25             ; die Nummern 0..9
CAMMAX  EQU  256-80

LEVELS  EQU  4              ; Levelanzahl

; ----------------------------------------------------------------------------
; START: Initialisiert den Spielzustand, lädt den Raum und betritt die
;        Hauptschleife (VSYNC, Kamera, Eingabe, Bewegung, Gravitation).
; In:    LOADROOM, VSYNC, SCROLL, KEY, KEYS, SETCAM, (GND), (POSX), (VY), (DX)
; Out:   (DONE)=0, (CAM)=0, (OLDX/OLDY), (DX), (POSX), (VY) verändert;
;        Interrupts beim Verlassen über QUIT wieder aktiviert (EI + RET)
; ----------------------------------------------------------------------------

        JP   START
MUTE:   DEFB 0                  ; &HC003, 1 = Music Off

START:  DI
        IN   A,(PPI_Port_A)
        LD   (OLDBANK),A        ; nur hier sichern (ROM eingeblendet)
        LD   (SPSAVE),SP

TITLE:  LD   SP,(SPSAVE)
        CALL INTRO
        JP   INITROOM

ROOM:   
        LD   SP,(SPSAVE)
        CALL LOADROOMFILE
        CALL COPYROOM
INITROOM:                   
        XOR  A                  ; A = 0
        LD   (LEVEL),A          ; Level-Zähler zurücksetzen
        LD   (ENSAVE),A         ; Gegner-Save/Status-Merker zurücksetzen
        XOR  A                  ; A = 0 (Carry gelöscht), z. B. als Startwert/Status
        LD   (DONE),A           ; Abschluss-/Abbruch-Flag zurücksetzen
        CALL LOADROOM           ; Raumkarte prüfen, Münzen zählen & Spieler spawnen

LOOP:   CALL VSYNC              ; Auf Vertikalsynchronisation (Frame-Takt) warten
        CALL SCROLL             ; Kamera auf POSX nachführen und Randspalte zeichnen
        LD   HL,KEYS+6          ; Key-Descriptor für ESC laden
        CALL KEY                ; Taste abfragen (Z = nicht gedrückt)
        JR   Z,GAME             ; Weiter im normalen Spielablauf
QUIT:   XOR  A
        LD   (CAM),A
        CALL SETCAM
        LD   A,(DONE)
        OR   A
        JP   Z,TITLE            ; ESC -> Titelbild
        LD   A,(ROOMNR)         ; Level geschafft
        INC  A
        CP   LEVELS+1
        JR   C,QU1
        LD   A,1
QU1:    LD   (ROOMNR),A
        JP   ROOM
GAME:   LD   HL,(POSX)          ; L = POSX, H = POSY (falls direkt folgend)
        LD   (OLDX),HL          ; Vorherige Position für Dirty-Rect sichern
        LD   A,(GND)            ; Bodenkontakt prüfen (0 = in der Luft)
        OR   A
        JR   Z,KEEP             ; In der Luft: horizontalen Schwung behalten
        LD   HL,KEYS+4          ; Key-Descriptor für Sprung-/Aktionstaste
        CALL KEY
        JR   NZ,KEEP            ; Taste gedrückt -> DX nicht nullen
        XOR  A
        LD   (DX),A             ; Am Boden ohne Taste: Horizontalbewegung stoppen
KEEP:   LD   HL,KEYS            ; Key-Descriptor für Links
        CALL KEY
        JR   Z,NOLEFT           ; Links nicht gedrückt
        LD   A,-1               ; Bewegung nach links (-1)
        LD   (DX),A
NOLEFT: LD   HL,KEYS+2          ; Key-Descriptor für Rechts
        CALL KEY
        JR   Z,MOVE             ; Rechts nicht gedrückt
        LD   A,1                ; Bewegung nach rechts (+1)
        LD   (DX),A
MOVE:   LD   A,(DX)
        LD   B,A                ; B = DX
        LD   A,(POSX)
        ADD  A,B                ; Neue X-Position berechnen
        CP   253                ; Obere Grenze (und Wrap -1 -> 255) abfangen
        JR   NC,NORGT           ; Außerhalb -> X nicht übernehmen
        CALL TRYX               ; Neue X-Position speichern
NORGT:  LD   HL,KEYS+4          ; Key-Descriptor für Sprungtaste
        CALL KEY
        JR   Z,GRAV             ; Nicht gedrückt -> direkt Gravitation
        LD   A,(GND)
        OR   A
        JR   Z,GRAV             ; In der Luft -> kein Doppelsprung
        LD   A,-11              ; Startimpuls nach oben (VY = -11)
        LD   (VY),A
GRAV:   LD   A,(VY)
        INC  A                  ; Gravitation anwenden (VY += 1)
        BIT  7,A                ; Noch negative (aufsteigende) Geschwindigkeit?
        JR   NZ,SETV            ; Ja -> Terminal-Velocity-Cap überspringen
        CP   9                  ; Fallgeschwindigkeit auf max. 8 begrenzen
        JR   C,SETV
        LD   A,8                ; Cap auf +8
; ----------------------------------------------------------------------------
; SETV: Übernimmt die neue Vertikalgeschwindigkeit (VY), integriert POSY,
;       prüft Decken-/Boden- und Loch-Kollision, sammelt Münzen, zeichnet
;       Spieler/HUD/Gegner und prüft Raumabschluss (NEXTRM).
; In:    A = neue VY, (POSX/POSY), (OLDY), (GND), (NCOIN), (HUDF),
;        TILEAT, DEAD, COINS, PLAYER, VSYNC, HUD, ENEMY, TOUCH, QUIT
; Out:   (VY), (POSY), (GND), (DONE), (HUDF) sowie GDC-VRAM/RAM verändert;
;        springt per JP LOOP oder JP QUIT (Register wie aufgerufene Routinen)
; ----------------------------------------------------------------------------
SETV:   LD   (VY),A             ; Neue Vertikalgeschwindigkeit sichern
        LD   B,A                ; B = VY für Vorzeichenprüfung
        LD   A,(POSY)
        BIT  7,B                ; Aufwärtsbewegung (VY < 0)?
        JR   Z,DOWN             ; Nein -> nach unten addieren
        ADD  A,B                ; POSY + VY (negativ)
        JR   C,SETY             ; Kein Unterlauf -> Position behalten
        XOR  A                  ; Unterlauf abfangen: VY nullen
        LD   (VY),A
        JR   SETY
DOWN:   ADD  A,B                ; POSY + VY (positiv/0)
SETY:   CP   16                 ; Oberer HUD-Rand bei Y=16
        JR   NC,SY1             ; Unterhalb des HUDs -> weiter
        XOR  A                  ; Vertikalgeschwindigkeit stoppen
        LD   (VY),A
        LD   A,16               ; Auf HUD-Unterkante klemmen
SY1:    CALL HEAD
        LD   (POSY),A           ; Vorläufige Y-Position speichern
        CP   176                ; Unterer Rand / Loch erreicht?
        JR   C,INAIR            ; Nein -> Boden-/Kachelprüfung
        CALL DEAD               ; Respawn / Raum-Reset auslösen
        JP   LOOP               ; Zurück in die Hauptschleife
INAIR:  XOR  A
        LD   (GND),A            ; Standardmäßig als „in der Luft“ markieren
        LD   A,(VY)
        BIT  7,A                ; Steigt der Spieler noch?
        JR   NZ,DRAW            ; Ja -> keine Bodenlandung prüfen
        LD   A,(POSY)
        ADD  A,16               ; Fußzeile des Sprites (POSY + 16)
        LD   C,A
        LD   A,(POSX)
        LD   B,A
        CALL TILEAT             ; Kachel unter linker Fußhälfte lesen
        CALL SOLID
        JR   C,HIT              ; fest -> Landekante berechnen
        LD   A,B
        ADD  A,3                ; Rechte Fußseite prüfen
        LD   B,A
        CALL TILEAT
        CALL SOLID
        JR   NC,DRAW            ; nicht fest -> weiter in der Luft
HIT:    LD   A,C
        AND  0F0H               ; Auf 16px-Kachelgrenze ausrichten
        SUB  16                 ; Oberkante der Bodenkachel (Sprite-Y)
        LD   C,A
        LD   A,(OLDY)
        CP   C                  ; Vorherige Y-Position oberhalb der Kante?
        JR   C,LAND             ; Ja -> sauber gelandet
        JR   NZ,DRAW            ; Sonst seitlich/unten gestreift -> kein Stand
LAND:   LD   A,C
        LD   (POSY),A           ; Auf Kachel-Oberkante einrasten
        XOR  A
        LD   (VY),A             ; Vertikalgeschwindigkeit nullen
        INC  A
        LD   (GND),A            ; Bodenkontakt setzen (GND = 1)
DRAW:   
        CALL PIPE
        CALL COINS              ; Münzen an Spielerposition einsammeln
        LD   A,(NCOIN)
        OR   A                  ; Alle Münzen eingesammelt?
        JP   Z,NEXTRM           ; Ja -> Raum abschließen
        CALL PLAYER             ; Spieler-Dirty-Rect & Sprite zeichnen
        CALL VSYNC              ; Zweite Frame-Synchronisation (Phase 2)
        LD   A,(HUDF)
        OR   A                  ; HUD-Update angefordert?
        CALL NZ,HUD             ; Ja -> Münz-/Statusanzeige neu zeichnen
        CALL ENEMY              ; Nächsten Gegner bewegen & zeichnen
        CALL TOUCH              ; Gegnerkollision prüfen (ggf. JP DEAD)
        JP   LOOP               ; Nächster Frame

; ----------------------------------------------------------------------------
; NEXTRM: Markiert den Raum als abgeschlossen und verlässt die Loop über QUIT.
; In:    QUIT
; Out:   (DONE) = 1; springt über JP QUIT (CAM=0, SETCAM, EI, RET)
; ----------------------------------------------------------------------------
NEXTRM: LD   A,1
        LD   (DONE),A           ; Raum-/Level-Ende signalisieren
        JP   QUIT               ; Splitscreen zurücksetzen & sauber beenden

; ----------------------------------------------------------------------------
; COPYROOM: Kopiert die Raumdaten in Bank 1 und liest die Flags
; ----------------------------------------------------------------------------
COPYROOM:
        LD   C,0                ; Höchste gefundene Sprite-ID (als oberes Nibble 00h..0F0h)
        LD   A,(ENEMCT)         ; Anzahl der Gegner im aktuellen Level laden
        OR   A                  ; 0 Gegner?
        JR   Z,CNT2             ; Ja -> Maximum bleibt 0 (1 Set als Basis)
        LD   B,A                ; Schleifenzähler für ENEMCT Einträge
        LD   HL,ENEM+5          ; Zeiger auf Byte 6 (Flags + Sprite-ID) des 1. Gegners
        LD   DE,6               ; Struct-Größe: 6 Byte pro Gegner
CNT1:   
        LD   A,(HL)             ; Flags/Sprite-ID des aktuellen Gegners laden
        AND  0F0H               ; Nur oberes Nibble (Sprite-Set-ID * 16) betrachten
        CP   C                  ; Mit bisherigem Maximum vergleichen
        JR   C,CNTN             ; Kleiner -> Maximum beibehalten
        LD   C,A                ; Neues Maximum merken
CNTN:   
        ADD  HL,DE              ; Auf Byte 6 des nächsten Gegners vorrücken
        DJNZ CNT1               ; Alle Gegner durchsuchen
CNT2:   
        LD   A,C                ; Höchstes oberes Nibble (00h..0F0h) holen
        RRCA                    ; Nach unten schieben -> Sprite-Set-ID (0..15)
        RRCA
        RRCA
        RRCA
        INC  A                  ; Anzahl Sets = max_id + 1 (mindestens 1)
        LD   B,A                ; B = Anzahl Sets merken
        ADD  A,A                ; A = Sets * 2
        ADD  A,B                ; A = Sets * 3 (in 100h-Einheiten -> 300h Bytes/Set)
        ADD  A,11H              ; + 1180h (35 Tiles à 128 Byte = 4480 Byte) addieren
        LD   B,A                ; High-Byte der Kopierlänge für ROOMGFX setzen
        LD   C,80H              ; Low-Byte = 80h -> BC = Sets*300h + 1180h

        LD   HL,ROOMGFX         ; Quelle: Raum-Tiles + dynamisch benötigte Gegner-Sets
        LD   DE,TILES           ; Ziel: VRAM-/RAM-Tile-Puffer
        LDIR                    ; Block kopieren (BC Bytes)

        LD   HL,UMAPSRC         ; Quelle: Level-Map
        LD   DE,UMAP            ; Ziel: aktive Map
        LD   BC,768             ; 768 Byte kopieren
        LDIR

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
LOADROOM:                       ; Muenzen in beiden Karten zaehlen
        LD   E,0
        LD   HL,MAP
        CALL CNTC
        LD   HL,UMAP
        CALL CNTC
        LD   A,E
        LD   (NCOIN),A
DEAD:                            ; auch Neustart nach Treffer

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

; ----------------------------------------------------------------------------
; TGFX: Berechnet den Zeiger auf die 128-Byte-Kachelgrafik zu Kachel-ID A.
; In:    A = Kachel-ID (0..255), TILES
; Out:   HL = TILES + A * 128; AF, DE verändert
; ----------------------------------------------------------------------------
CNTC:   LD   BC,768             ; 768 Map-Tiles durchsuchen (32x24 o. ä.)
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

TGFX:   LD   H,A                ; H = Tile-ID (vorher: A = Tile-ID)
        LD   L,0                ; HL = ID * 256
        SRL  H                  ; Durch 2 teilen (Carry = Bit 0 von H)
        RR   L                  ; HL = ID * 128 (16x16 in 4-Bit-Bitplanes)
        LD   DE,TILES           ; Basisadresse der geladenen Kacheln
        ADD  HL,DE              ; HL = Zeiger auf Tile-Grafik
        RET

; SOLID: Carry = auf Kachel A kann man stehen (Flag Bit 0)
SOLID:  PUSH HL                 ; Aufrufer-HL sichern
        LD   L,A                ; Index = Tile-ID (setzt 256-Byte-Alignment von FLAGS voraus)
        LD   H,HIGH FLAGS       ; High-Byte der Flag-Tabelle
        LD   A,(HL)             ; Flag-Byte laden
        POP  HL                 ; HL wiederherstellen
        RRCA                    ; Bit 0 -> Carry (1 = begehbar/stehend)
        RET

; ISWALL: Carry = Kachel bei (B,C) ist massiv (Flag Bit 1)
ISWALL: CALL TILEAT             ; Tile-ID an Pixel-/Map-Koordinate (B,C) in A holen
        LD   L,A                ; Index in FLAGS
        LD   H,HIGH FLAGS       ; High-Byte der Flag-Tabelle
        LD   A,(HL)             ; Flag-Byte laden
        AND  2                  ; Bit 1 (Wand) isolieren
        RET  Z                  ; 0 -> Carry bleibt 0 (keine Wand)
        SCF                     ; 1 -> Carry setzen (Wand!)
        RET

; TRYX: A = neues POSX, nur uebernehmen, wenn keine Wand im Weg ist
TRYX:   LD   E,A                ; Kandidat für neues POSX in E sichern
        LD   A,(DX)             ; Horizontale Geschwindigkeit laden
        BIT  7,A                ; Vorzeichen prüfen (0 = rechts, 1 = links)
        LD   A,E                ; Kandidat zurückholen (Flags bleiben erhalten)
        JR   NZ,TX1             ; Links -> linke Kante (A) prüfen
        ADD  A,3                ; Rechts -> rechte Kante (A + 3) prüfen
TX1:    LD   B,A                ; X-Koordinate für TILEAT/ISWALL
        LD   A,(POSY)           ; Obere Y-Kante laden
        LD   C,A                ; C = Y
        PUSH DE                 ; Kandidat E über ISWALL retten
        CALL ISWALL             ; Wand oben an der Kante?
        POP  DE
        RET  C                  ; Ja -> abbrechen, POSX nicht ändern
        LD   A,C                ; Y wiederholen
        ADD  A,15               ; Untere Kante (ca. 16 px hoch)
        LD   C,A
        PUSH DE
        CALL ISWALL             ; Wand unten an der Kante?
        POP  DE
        RET  C                  ; Ja -> abbrechen, POSX nicht ändern
        LD   A,E                ; Beide Kanten frei -> neues POSX übernehmen
        LD   (POSX),A
        RET

; HEAD: A = neues POSY; beim Steigen unter massiven Kacheln stoppen
HEAD:   LD   E,A                ; Kandidat für neues POSY sichern
        LD   A,(VY)             ; Vertikale Geschwindigkeit laden
        BIT  7,A                ; Negativ = nach oben steigend (Bit 7 == 1)
        LD   A,E                ; Kandidat zurückholen
        RET  Z                  ; Nicht steigend -> unverändert zurück
        LD   C,E                ; C = neues Y (Kopf-Kante)
        LD   A,(POSX)           ; Linke Spieler-X-Kante
        LD   B,A
        PUSH DE
        CALL ISWALL             ; Decke links getroffen?
        POP  DE
        JR   C,HD1              ; Ja -> Kopf anstoßen
        LD   A,B                ; X wiederholen
        ADD  A,3                ; Rechte Spieler-X-Kante
        LD   B,A
        PUSH DE
        CALL ISWALL             ; Decke rechts getroffen?
        POP  DE
        LD   A,E                ; Rückgabewert vorbereiten
        RET  NC                 ; Frei -> neues Y zurückgeben
HD1:    XOR  A                  ; VY = 0 (Steigen abbrechen)
        LD   (VY),A
        LD   A,E                ; Auf nächste 16er-Kachelreihe unter der Decke ausrichten
        AND  0F0H
        ADD  A,16
        RET

; ----------------------------------------------------------------------------
; TILEAT: Ermittelt die Kachel-ID aus MAP für Weltkoordinate (B, C) und
;         liefert den Zeiger auf den Karteneintrag in HL.
; In:    B = X-Koordinate (Wort/Spalte), C = Y-Koordinate (Zeile), MAP
; Out:   A = Kachel-ID (MAP[row*64 + col]), HL = &MAP[row*64 + col];
;        AF, DE, HL verändert
; ----------------------------------------------------------------------------
TILEAT: LD   A,C                ; Y-Koordinate laden
        AND  0F0H               ; Auf 16-Pixel-Kachelzeile runden (0, 16, 32, ...)
        LD   L,A                ; L = row * 16 (da row = C / 16)
        LD   H,0
        ADD  HL,HL              ; HL = row * 32
        ADD  HL,HL              ; HL = row * 64 (Kartenbreite = 64 Spalten)
        LD   A,B                ; X-Koordinate laden
        RRCA
        RRCA                    ; Durch 4 teilen (4 Wörter pro Kachel)
        AND  3FH                ; Auf 0..63 maskieren (64 Spalten)
        LD   E,A
        LD   D,0
        ADD  HL,DE              ; HL = row * 64 + col
        LD   DE,MAP
        ADD  HL,DE              ; HL -> Eintrag in MAP (768 Bytes = 64 * 12)
        LD   A,(HL)             ; Kachel-ID lesen
        RET

; --- Muenzen ---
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
CHECK:  CALL TILEAT             ; Kachel-ID in A, Zeiger in MAP in HL
        CP   COIN               ; Kachel-ID 3 = Münze?
        RET  NZ                 ; Keine Münze -> fertig
        LD   (HL),0             ; Münze aus MAP entfernen (leeres Feld 0)
        PUSH BC                 ; (B,C) für Rückkehr sichern
        LD   A,C
        AND  0F0H               ; Y auf 16px-Kachelgrenze ausrichten
        LD   L,A
        LD   A,B
        AND  0FCH               ; X auf 4-Wort-Kachelgrenze ausrichten
        CALL ADR                ; VRAM-Adresse DE berechnen
        LD   HL,TILES           ; Grafik für leere Kachel (ID 0)
        CALL PUT                ; Kachel im GDC-VRAM überschreiben
        LD   D,60               ; 60 Toggle-Zyklen für kurzes Audio-Feedback
BLIP:   IN   A,(0AAH)           ; Aktuellen Portzustand lesen
        XOR  80H                ; Bit 7 (Lautsprecher/Piezo) toggeln
        OUT  (0AAH),A
        LD   B,120              ; Kurze Verzögerungsschleife
        DJNZ $
        DEC  D
        JR   NZ,BLIP
        LD   HL,NCOIN           ; Restmünzen um 1 verringern
        DEC  (HL)
        LD   A,1
        LD   (HUDF),A           ; HUD-Neuzeichnung anfordern
        POP  BC
        RET


        INCLUDE "src/CONSTANTS.asm"
        INCLUDE "src/banking.asm"
        INCLUDE "src/bload.asm"
        INCLUDE "src/keyboard.asm"
        INCLUDE "src/VSYNC.asm"
        INCLUDE "src/WAIT-FIFO.asm"
        INCLUDE "src/gdc-misc.asm"
        INCLUDE "src/hud.asm"
        INCLUDE "src/levelcam.asm"
        INCLUDE "src/sprites.asm"
        INCLUDE "src/pipe.asm"
        INCLUDE "src/intro.asm"
        INCLUDE "src/pt3.asm"

; --- Daten ---
POSX:   DEFB 2              ; POSX/POSY zusammen lassen
POSY:   DEFB 160
OLDX:   DEFB 2
OLDY:   DEFB 160
NX:     DEFB 0              ; NX/NY zusammen lassen
NY:     DEFB 0
VY:     DEFB 0
GND:    DEFB 0
DX:     DEFB 0
FACE:   DEFB 0
CAM:    DEFB 0
HUDX:   DEFB 68
HUDF:   DEFB 0
NCOIN:  DEFB 0
TICK:   DEFB 3
X0:     DEFB 0
WID:    DEFB 0
HGT:    DEFB 0
GFX:    DEFW 0
Y0:     DEFB 0
YEND:   DEFB 0
LEFT:   DEFB 0
OFF:    DEFB 0
BG:     DEFS 320
BLANK:  DEFS 128

PLRSPR: INCBIN "playerspr.bin"