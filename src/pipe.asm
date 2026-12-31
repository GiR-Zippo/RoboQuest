; --- Teleport-Roehre ---
; PIPES (in der Raumdatei): 4 Eintraege a 4 Byte = EingangX, EingangY, ZielX, ZielY
; EingangX = 0FFH.  Ausloeser: auf dem Eingang stehen und S druecken
PIPE:   LD   HL,KEYDN           ; Tastencode-Struktur für Taste S laden
        CALL KEY                ; Prüfen, ob S gedrückt ist (Z = 1 wenn nicht, NZ wenn gedrückt)
        JR   NZ,PI0             ; Taste gedrückt -> Entprell-/Lock-Prüfung fortsetzen
        LD   (SLOCK),A          ; Taste losgelassen -> Sperre lösen (A = 0)
        RET

PI0:    LD   A,(SLOCK)          ; Sperrflag lesen
        OR   A                  ; Schon einmal nach dem Drücken ausgelöst?
        RET  NZ                 ; Ja -> erst S loslassen, bevor erneut geportet wird
        LD   A,(GND)            ; Bodenkontakt-Flag des Spielers prüfen
        OR   A                  ; Steht der Spieler auf dem Boden?
        RET  Z                  ; Nein -> kein Teleport aus der Luft

        LD   HL,sfx_pipe        ; Load pipe SFX
        CALL SFX_PLAY           ; Play SFX

        LD   IX,PIPES           ; Zeiger auf den ersten 4-Byte-Pipe-Eintrag
        LD   B,4                ; 4 mögliche Rohre prüfen
PI1:    LD   A,(IX+0)           ; EingangX (kodiert: Bits 7..2 = X, Bit 0 = Ebene) laden
        LD   C,A                ; Rohwert in C sichern
        AND  1                  ; Bit 0 = Ebene des Eingangs (0 = oben, 1 = unten)
        LD   HL,LEVEL           ; Aktuelle Ebene laden
        CP   (HL)               ; Passt das Rohr zur aktuellen Ebene?
        JR   NZ,PI2             ; Nein -> nächstes Rohr prüfen
        LD   A,C                ; Rohwert zurückholen
        AND  0FCH               ; Untere Bits ausmaskieren -> ausgerichtete X-Koordinate
        LD   C,A                ; C = EingangX (maskiert)
        LD   A,(POSX)           ; Spieler-X laden
        SUB  C                  ; Differenz: POSX - EingangX
        INC  A                  ; Auf [-1 .. +1] verschieben (0..2)
        CP   3                  ; Innerhalb Toleranzfenster [0..2]?
        JR   NC,PI2             ; Nein -> nächstes Rohr prüfen
        LD   A,(POSY)           ; Spieler-Y laden
        CP   (IX+1)             ; Exakt auf EingangY?
        JR   Z,WARP             ; Treffer -> Teleport ausführen
PI2:    LD   DE,4               ; Struct-Größe: 4 Byte pro Pipe
        ADD  IX,DE              ; Auf nächsten Pipe-Eintrag vorrücken
        DJNZ PI1                ; Schleife über alle 4 Rohre
        RET

WARP:   
        POP  HL                 ; Rücksprungadresse von CALL PIPE verwerfen (Tail-Jump nach LOOP)
        LD   A,(IX+2)           ; ZielX (kodiert: Bits 7..2 = X, Bit 0 = Ebene) laden
        AND  1                  ; Bit 0 = Zielebene (0 oben, 1 unten)
        CALL SWAPLV             ; Ebene ggf. wechseln (MAP <-> UMAP, ENEMCT <-> ENSAVE)
        LD   A,(IX+2)           ; ZielX erneut laden
        AND  0FCH               ; Auf 4er-Raster maskieren
        LD   (POSX),A           ; Neue Spieler-X setzen
        LD   (OLDX),A           ; Alte X für Sprite-Update angleichen
        LD   A,(IX+3)           ; ZielY laden
        LD   (POSY),A           ; Neue Spieler-Y setzen
        LD   (OLDY),A           ; Alte Y für Sprite-Update angleichen
        XOR  A                  ; A = 0
        LD   (VY),A             ; Vertikale Geschwindigkeit nullen
        LD   (DX),A             ; Horizontale Geschwindigkeit nullen
        LD   (GND),A            ; Bodenflag zurücksetzen (wird ggf. neu bestimmt)
        INC  A                  ; A = 1
        LD   (SLOCK),A          ; Sperre setzen, damit nicht sofort zurückgeportet wird
        LD   A,(POSX)           ; Kamera direkt auf Ziel-X zentrieren
        SUB  38                 ; Linker Rand relativ zum Spieler (ca. 38 Einheiten)
        JR   NC,WA1             ; Kein Unterlauf -> Wert behalten
        XOR  A                  ; Unter 0 -> auf 0 klemmen
WA1:    CP   CAMMAX             ; Mit maximaler Kameraposition vergleichen
        JR   C,WA2              ; Kleiner als CAMMAX -> ok
        LD   A,CAMMAX           ; Sonst auf CAMMAX begrenzen
WA2:    LD   (CAM),A            ; Neue Kameraposition speichern
        CALL VSYNC              ; Auf Vertikalsynchronisation warten
        CALL SETCAM             ; Hardware-/Scroll-Register für Kamera setzen
        LD   A,(CAM)            ; Startspalte für Neuaufbau laden
        LD   B,80               ; 80 Spalten neu zeichnen
WA3:    PUSH AF                 ; Aktuelle Spalte sichern
        PUSH BC                 ; Restzähler sichern
        CALL DRAWCOL            ; Eine Spalte der Ebene zeichnen
        POP  BC                 ; Zähler wiederherstellen
        POP  AF                 ; Spalte wiederherstellen
        INC  A                  ; Nächste Spalte
        DJNZ WA3                ; Alle 80 Spalten abarbeiten
        CALL PLAYER             ; Spieler-Sprite an neuer Position zeichnen
        JP   LOOP               ; Zurück in die Hauptschleife (ohne RET)

; SWAPLV: A = gewuenschte Ebene (0 oben, 1 unten)
; tauscht Karte und Gegneranzahl, gesammelte Muenzen bleiben erhalten
SWAPLV: LD   HL,LEVEL           ; Zeiger auf aktive Ebene
        CP   (HL)               ; Schon auf dieser Ebene?
        RET  Z                  ; Ja -> nichts zu tauschen
        LD   (HL),A             ; Neue Ebene speichern
        LD   HL,MAP             ; Aktive Karte
        LD   DE,UMAP            ; Untere/alternative Karte
        LD   BC,768             ; 768 Bytes tauschen
SW1:    LD   A,(DE)             ; Byte aus UMAP lesen
        PUSH AF                 ; Sichern
        LD   A,(HL)             ; Byte aus MAP lesen
        LD   (DE),A             ; In UMAP schreiben
        POP  AF                 ; Gesichertes UMAP-Byte holen
        LD   (HL),A             ; In MAP schreiben
        INC  HL                 ; Nächste MAP-Adresse
        INC  DE                 ; Nächste UMAP-Adresse
        DEC  BC                 ; Restzähler dekrementieren
        LD   A,B                ; Prüfen, ob BC == 0
        OR   C
        JR   NZ,SW1             ; Bis alle 768 Bytes getauscht sind
        LD   A,(ENEMCT)         ; Aktuelle Gegneranzahl sichern (Kommentar: unten keine Gegner)
        LD   B,A                ; In B zwischenspeichern
        LD   A,(ENSAVE)         ; Gespeicherte Gegneranzahl holen
        LD   (ENEMCT),A         ; Aktive Gegneranzahl setzen
        LD   A,B                ; Alten Wert zurückholen
        LD   (ENSAVE),A         ; In ENSAVE ablegen
        RET

LEVEL:  DEFB 0                  ; Aktuelle Ebene (0 = oben, 1 = unten)
ENSAVE: DEFB 0                  ; Gesicherter Gegnerzähler für Ebenenwechsel
KEYDN:  DEFB 5,01H              ; Matrix-/Port-Definition für Taste S
SLOCK:  DEFB 0                  ; Entprell-/Wiederholsperre für S (0 = frei, 1 = gesperrt)