; --- Kamera ---
; ----------------------------------------------------------------------------
; INITCAM: Initialisiert Kamera (CAM=0), Split-Screen, leeres HUD, Münz-Icon,
;          kompletten Weltaufbau (80 Spalten) und HUD-Anzeige.
; In:    SETCAM, DOWNW, PUT, DRAWCOL, HUD, TILES+180H, GDC_STATUS_PORT
; Out:   (CAM)=0, (HUDX)=68, HUD- und Welt-VRAM initialisiert;
;        springt über JP HUD (Register wie in HUD verändert)
; ----------------------------------------------------------------------------
INITCAM:XOR  A
        LD   (CAM),A          ; Kamera auf linkes Ende (0) setzen
        CALL SETCAM           ; GDC-Splitscreen (HUD + Welt) aktivieren
        LD   B,0              ; HUD leeren: Startspalte 0
IC0:    PUSH BC
        LD   C,0              ; Startzeile 0 im HUD
        CALL DOWNW            ; Vertikales Schreiben ab (B,0) vorbereiten
        LD   B,32             ; 32 Zeilen HUD löschen
        XOR  A
IC2:    OUT  (GDC_STATUS_PORT),A
        DJNZ IC2
        POP  BC
        INC  B                ; Nächste HUD-Spalte
        LD   A,B
        CP   80               ; Bildschirmbreite = 80 Spalten
        JR   C,IC0
        LD   HL,TILES+COIN*128; Münzsymbol im Kachelsatz
        LD   DE,4000H+62      ; Zieladresse im oberen HUD-Bereich
        CALL GDC.PUT          ; Symbol ins HUD schreiben
        XOR  A                ; Startspalte 0 für Vollbildaufbau
IC1:    PUSH AF
        CALL DRAWCOL          ; Eine Spalte der Welt zeichnen
        POP  AF
        INC  A
        CP   80               ; Alle 80 sichtbaren Spalten aufbauen
        JR   C,IC1
        LD   A,68             ; X-Position für HUD-Zahlenanzeige
        LD   (HUDX),A
        JP   HUD              ; HUD-Werte (z. B. Münzen) ausgeben

; ----------------------------------------------------------------------------
; SCROLL: Führt die Kamera anhand von POSX nach (Fenster [0..CAMMAX]) und
;         zeichnet bei Bewegung nur die neu freigelegte Randspalte.
; In:    (POSX), (CAM), CAMMAX, SETCAM, DRAWCOL
; Out:   (CAM) ggf. geändert, GDC-Splitscreen und Randspalte aktualisiert;
;        bei Bewegung Tail-Call über JP DRAWCOL
; ----------------------------------------------------------------------------
SCROLL: LD   A,(POSX)
        SUB  38               ; Spieler möglichst bei Spalte ~38 halten
        JR   NC,SC1
        XOR  A                ; Unteres Limit: 0
SC1:    CP   CAMMAX
        JR   C,SC2
        LD   A,CAMMAX         ; Oberes Limit: CAMMAX
SC2:    LD   HL,CAM
        CP   (HL)             ; Ziel-CAM mit aktueller CAM vergleichen
        RET  Z                ; Kein Scrollen nötig
        JR   C,SCLEFT         ; Ziel < CAM -> nach links scrollen
        INC  (HL)             ; Eine Spalte nach rechts
        CALL SETCAM
        LD   A,(CAM)
        ADD  A,79             ; Rechter Fensterrand
        JP   DRAWCOL          ; Neue rechte Spalte nachziehen
SCLEFT: DEC  (HL)             ; Eine Spalte nach links
        CALL SETCAM
        LD   A,(CAM)          ; Linker Fensterrand
        JP   DRAWCOL          ; Neue linke Spalte nachziehen

; ----------------------------------------------------------------------------
; SETCAM: Setzt den GDC-Scroll-/Split-Bereich (70H) für HUD oben und Welt unten.
; In:    (CAM), WAITFIFO, GDC_CMD_PORT, GDC_STATUS_PORT
; Out:   GDC-Scrollparameter programmiert; A verändert
; ----------------------------------------------------------------------------
SETCAM: 
        CALL GDC.WAITFIFO
        LD   A,70H            ; GDC-Kommando: SCROLL (Bereichsparameter)
        OUT  (GDC_CMD_PORT),A
        XOR  A                ; Oberer Bereich: Start 4000H, 16 Zeilen
        OUT  (GDC_STATUS_PORT),A
        LD   A,40H
        OUT  (GDC_STATUS_PORT),A
        XOR  A
        OUT  (GDC_STATUS_PORT),A
        LD   A,1
        OUT  (GDC_STATUS_PORT),A
        LD   A,(CAM)          ; Unterer Bereich: Start 4500H + CAM, 184 Zeilen
        OUT  (GDC_STATUS_PORT),A
        LD   A,45H
        OUT  (GDC_STATUS_PORT),A
        LD   A,80H
        OUT  (GDC_STATUS_PORT),A
        LD   A,0BH
        OUT  (GDC_STATUS_PORT),A
        RET

; ----------------------------------------------------------------------------
; DRAWCOL: Zeichnet eine Weltspalte (Wort-X in A) von Y=16..191 aus Kacheln
;          und löscht den unteren Randstreifen (192..199).
; In:    A = Welt-Spalte (Wort), TILEAT, TILES, DOWNW, GDC_STATUS_PORT
; Out:   GDC-VRAM für Spalte A aktualisiert; AF, BC, DE, HL verändert
; ----------------------------------------------------------------------------
DRAWCOL:LD   B,A              ; B = Welt-Spalte
        LD   C,16             ; Startzeile unterhalb des HUDs
DC1:    CALL TILEAT           ; Kachel-ID an (B,C) ermitteln
        LD   H,A
        LD   L,0
        SRL  H
        RR   L                ; HL = Kachel-ID * 128 (Offset in TILES)
        LD   A,B
        AND  3                ; Wort-Spalte innerhalb der 4-Wort-Kachel
        ADD  A,A
        LD   E,A
        LD   D,0
        ADD  HL,DE
        LD   DE,TILES
        ADD  HL,DE            ; HL = Startadresse der Kachelspalte
        PUSH HL
        CALL DOWNW            ; GDC auf vertikales Schreiben ab (B,C) setzen
        POP  HL
        LD   DE,7             ; Schrittweite zur nächsten Zeile (+8 inkl. INC HL)
        PUSH BC
        LD   B,16             ; 16 Zeilen pro Kachel
DC2:    LD   A,(HL)           ; Byte 1 ausgeben
        OUT  (GDC_STATUS_PORT),A
        INC  HL
        LD   A,(HL)           ; Byte 2 ausgeben
        OUT  (GDC_STATUS_PORT),A
        ADD  HL,DE
        DJNZ DC2
        POP  BC
        LD   A,C
        ADD  A,16             ; Nächste Kachelzeile
        LD   C,A
        CP   192              ; Bis Zeile 191 ausgeben
        JR   C,DC1
        CALL DOWNW            ; Reststreifen 192..199 ab (B,192) leeren
        PUSH BC
        LD   B,16
        XOR  A
DC3:    OUT  (GDC_STATUS_PORT),A
        DJNZ DC3
        POP  BC
        RET

; ----------------------------------------------------------------------------
; DOWNW: Positioniert den GDC-Cursor auf (B,C), aktiviert vertikales Schreiben
;        (4CH) und schaltet auf WDATA (20H).
; In:    B = X-Spalte, C = Y-Zeile, ADR, CURS, WAITFIFO, GDC_CMD_PORT/STATUS
; Out:   GDC-Cursor und Schreibmodus gesetzt; A, HL verändert
; ----------------------------------------------------------------------------
DOWNW:  LD   L,C              ; L = Y-Zeile
        LD   A,B              ; A = X-Spalte
        CALL GDC.ADR          ; VRAM-Adresse berechnen
        CALL GDC.CURS         ; Cursor setzen
        LD   A,4CH            ; GDC-Kommando: VECTW / Schreibrichtung vertikal
        OUT  (GDC_CMD_PORT),A
        XOR  A
        OUT  (GDC_STATUS_PORT),A
        OUT  (GDC_STATUS_PORT),A
        OUT  (GDC_STATUS_PORT),A
        CALL GDC.WAITFIFO
        LD   A,20H            ; WDATA: Datenstrom starten
        OUT  (GDC_CMD_PORT),A
        RET

