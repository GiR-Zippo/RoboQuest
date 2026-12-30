; ============================================================================
; Bank-/Slot-Umschaltung über PPI Port A (0A8H, MSX-/BIC-A5105-kompatibel)
; Bits 3..2 steuern Page 1 (4000H..7FFFH); andere Seiten bleiben unberührt.
; Achtung: Beide Routinen müssen im dauerhaft sichtbaren Adressbereich liegen,
; sonst schlägt RET nach dem Umschalten fehl.
; ============================================================================
OLDBANK: DEFB 0                 ; Die Bank welche wir beim Starten hatten

BANKRAM:
        IN   A,(PPI_Port_A)     ; Aktuelle Slot-Belegung aller 4 Speicherseiten lesen
        AND  0F3H               ; Bits 3..2 ausmaskieren (1111_0011b -> Page 1 löschen)
        OR   08H                ; Slot-Code 2 (02h << 2 = 08h) für Page 1 = RAM setzen
        OUT  (PPI_Port_A),A     ; Neue Slot-Konfiguration sofort aktivieren
        RET                     ; Rücksprung zum Aufrufer (A und Flags sind geändert)

BANKROM:
        LD   A,(OLDBANK)        ; Beim Start gesicherten Ausgangs-Slot laden
        OUT  (PPI_Port_A),A     ; Gesamtes Slot-Register zurückschreiben (ROM wieder ein)
        RET                     ; Rücksprung zum Aufrufer (A ist geändert)