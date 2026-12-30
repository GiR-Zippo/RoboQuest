from pathlib import Path
from PIL import Image

# --- Palette & Farbcodes ---
PALETTE = [
    (0, 0, 0),       (0, 0, 162),     (0, 162, 0),     (0, 162, 162),
    (162, 0, 0),     (162, 0, 162),   (162, 115, 0),   (162, 162, 162),
    (73, 73, 73),    (73, 73, 232),   (73, 232, 73),   (73, 232, 232),
    (232, 73, 73),   (232, 73, 232),  (232, 232, 73),  (232, 232, 232),
]

COLOR_MAP = {
    ".": 0,
    "o": 8,
    "g": 7,
    "G": 15,
    "c": 3,
    "r": 12,
    "y": 14,
    "w": 15,  # Weiß/Hell für Gegner-Augen/Glanz
    "b": 2,   # Dunkelgrün/Akzent
    "m": 4,   # Rot/Akzent
}

# --- Spieler-Definitionen ---
HEAD = [
    "......rr........",
    "......oo........",
    "..oooooooooooo..",
    "..oggggggggggo..",
    "..ogccccccccgo..",
    "..ogcccGccGcgo..",
    "..ogcccGccGcgo..",
    "..ogccccccccgo..",
    "..oggggggggggo..",
    "..oooooooooooo..",
    "....yyyyyyyy....",
    "...gyyyyyyyyg...",
    "...g.yyyyyy.g...",
]

LEGS = [
    [
        ".....oo..oo.....",
        ".....oo..oo.....",
        "....rrr..rrr....",
    ],
    [
        "....oo....oo....",
        "...oo......oo...",
        "..rrr......rrr..",
    ],
]

# --- Gegner-Definitionen (16x16 Pixel pro Frame -> 128 Bytes/Frame) ---
ENEMY_SPRITES = {
    "crawler_a": [
        "................",
        "................",
        "................",
        "................",
        "....mmmmmmmm....",
        "....mmmmmmmm....",
        "wwwwmwwwwywwwwww",
        "wwwwmwwwwywwwwww",
        "wwwwwwwwwwwwwwww",
        "wwwwwwwwwwwwwwww",
        "wwwwwwwwwwwwwwww",
        "wwwwwwwwwwwwwwww",
        "wwwwwwwwwwwwwwww",
        "wwwwwwwwwwwwwwww",
        "ooo..........ggg",
        "ooo..........ggg",
    ],
}


COLOR_MAP_EXT = {
    ".": 0,   # transparent
    "o": 8,   # dunkelgrau (Kontur / Füße)
    "g": 7,   # hellgrau
    "G": 15,  # weiß
    "c": 3,   # cyan
    "r": 12,  # rot (Brauen / Akzent)
    "y": 14,  # gelb (Glanz / Füße)
    "w": 15,  # weiß (Augen)
    "b": 6,   # braun/ocker (Körper, falls PALETTE[6] genutzt wird)
    "m": 4,   # dunkelrot
}

ENEMY_FRAMES = {
    "shroom_a": [
        ".....oooooo.....",
        "...oooggggooo...",
        "..ooggggggggoo..",
        "..oggggggggggo..",
        ".oggggggggggggo.",
        ".oggggrrrrggggo.",
        ".oggg.w..w.gggo.",
        ".oggg.w..w.gggo.",
        "..oggggggggggo..",
        "...oooooooooo...",
        "....ooyyygoo....",
        "...ooyyyyygoo...",
        "..ooy.yyyy.goo..",
        "..o...oooo...o..",
        ".oo..........oo.",
        "................",
    ],
    "shroom_b": [
        "................",
        ".....oooooo.....",
        "...oooggggooo...",
        "..ooggggggggoo..",
        "..oggggggggggo..",
        ".oggggggggggggo.",
        ".oggggrrrrggggo.",
        ".oggg.w..w.gggo.",
        ".oggg.w..w.gggo.",
        "..oggggggggggo..",
        "...oooooooooo...",
        "....oogggyyooo..",
        "...ooggyyyyooo..",
        "..oog.yyyy.ooo..",
        ".oo..........oo.",
        "................",
    ],
}


def encode_bitplane_word(pixels: list[int]) -> bytes:
    """Kodiert 4 Pixel (0..15) in ein 16-Bit-Bitplane-Wort (Little-Endian)."""
    assert len(pixels) == 4
    word = 0
    for p in range(4):
        for bit in range(4):
            if (pixels[p] >> bit) & 1:
                word |= 1 << (4 * bit + p)
    return word.to_bytes(2, "little")


def build_sprite_sheet(
    frames_rows: list[list[str]],
    *,
    flip_x_variants: bool = False,
) -> tuple[bytes, Image.Image]:
    """Kodiert eine Liste aus 16x16-ASCII-Frames in Bitplane-Bytes + Preview-Bild."""
    variants: list[tuple[bool, list[str]]] = []
    for rows in frames_rows:
        assert len(rows) == 16, f"Erwarte 16 Zeilen, bekam {len(rows)}"
        variants.append((False, rows))
        if flip_x_variants:
            variants.append((True, rows))

    data = bytearray()
    preview = Image.new("RGB", (16 * len(variants), 16))

    for frame_idx, (flip_x, rows) in enumerate(variants):
        for y, row in enumerate(rows):
            assert len(row) == 16, f"Zeile {y} hat nicht 16 Zeichen: {row}"
            if flip_x:
                row = row[::-1]

            indices = [COLOR_MAP[ch] for ch in row]
            for x, color_idx in enumerate(indices):
                preview.putpixel((frame_idx * 16 + x, y), PALETTE[color_idx])

            for x in range(0, 16, 4):
                data += encode_bitplane_word(indices[x : x + 4])

    return bytes(data), preview


def build_player_sprites() -> tuple[bytes, Image.Image]:
    """Erzeugt 4 Spieler-Frames (rechts/links x 2 Beinstellungen) + Preview-Bild."""
    frames = [HEAD + leg_frame for leg_frame in LEGS]
    return build_sprite_sheet(frames, flip_x_variants=True)

def expand_shifted_frames(raw_data: bytes) -> bytes:
    """Erzeugt pro 128-Byte-Frame eine unverschobene und eine um 2px verschobene Variante."""
    out = bytearray()
    for frame_offset in range(0, len(raw_data), 128):
        for shifted in (False, True):
            for y in range(16):
                row = raw_data[frame_offset + y * 8 : frame_offset + y * 8 + 8] + bytes(2)
                if shifted:
                    row = bytes(
                        ((row[i] << 2) & 0xCC) | (((row[i - 2] if i > 1 else 0) >> 2) & 0x33)
                        for i in range(10)
                    )
                out += row
    return bytes(out)


def main() -> None:
    DEBUG =False
    player_bin, player_preview = build_player_sprites()
    Path("playerspr.bin").write_bytes(player_bin)
    if DEBUG:
        player_preview.resize((512, 128), Image.NEAREST).save("playerspr.png")


if __name__ == "__main__":
    main()