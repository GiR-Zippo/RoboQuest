# Tiled (raum1.tmj ...) -> raum1.bin ...
import copy, json, glob, re
from pathlib import Path
import sys
from typing import Iterable, List, Optional, Tuple
from PIL import Image

'''
SpriteTiles:    3x4 Tiles : 
                1) Row: Front
                2) Row: Rear
                3) Row: Right
                4) Row: Left
Parameters:     CanDie (bool), SpriteNumber(int max. 15)

MapTiles:       24 Tiles :
                16x16 size, 4bitplanes, 2bytes per row, 16 rows per tile, 24 tiles

Layout:
MAP-DATA        0000H
ENEMY-DATA      0300H
ENEMY-COUNT     034FH
Tile-Data       0350H
'''


DEBUG = False


'''
Converts MapTile and Sprites to binary format for the game engine.
'''
class SpriteConverter:
    DEFAULT_PALETTE: List[Tuple[int, int, int]] = [
        (0, 0, 0),       (0, 0, 162),     (0, 162, 0),     (0, 162, 162),
        (162, 0, 0),     (162, 0, 162),   (162, 115, 0),   (162, 162, 162),
        (73, 73, 73),    (73, 73, 232),   (73, 232, 73),   (73, 232, 232),
        (232, 73, 73),   (232, 73, 232),  (232, 232, 73),  (232, 232, 232),
    ]

    def __init__(
        self,
        palette: Optional[List[Tuple[int, int, int]]] = None,
        size: int = 16,
    ) -> None:
        self.palette = palette if palette is not None else self.DEFAULT_PALETTE
        self.size = size
        self.image: Optional[Image.Image] = None
        self.mask: Optional[Image.Image] = None
        self.cells: List[Tuple[int, int, int, int]] = []

    '''
    Load a Sprite Tile PNG
    '''
    def load_image(self, image_path: str | Path) -> None:
        """Lädt das Bild, stellt ggf. den Hintergrund frei und erkennt alle Sprite-Zellen."""
        im = Image.open(image_path).convert("RGBA")

        if im.getextrema()[3][0] == 255:  # kein Alpha: Farbe oben links = Hintergrund
            bg = im.getpixel((0, 0))
            for y in range(im.height):
                for x in range(im.width):
                    if im.getpixel((x, y)) == bg:
                        im.putpixel((x, y), (0, 0, 0, 0))

        self.image = im
        self.mask = im.getchannel("A").point(lambda a: 255 if a > 127 else 0)
        self.cells = [
            (x0, y0, x1, y1)
            for y0, y1 in self._runs((0, 0, *im.size), axis=1)
            for x0, x1 in self._runs((0, y0, im.width, y1), axis=0)
        ]

    def _runs(
        self, box: Tuple[int, int, int, int], axis: int
    ) -> List[Tuple[int, int]]:
        """Findet belegte Abschnitte in x (axis=0) oder y (axis=1)."""
        assert self.mask is not None
        start, out = None, []
        for i in range(box[axis], box[axis + 2] + 1):
            strip = (
                (i, box[1], i + 1, box[3])
                if axis == 0
                else (box[0], i, box[2], i + 1)
            )
            full = i < box[axis + 2] and self.mask.crop(strip).getbbox()
            if full and start is None:
                start = i
            if not full and start is not None:
                out.append((start, i))
                start = None
        return out

    def _nearest_color(self, r: int, g: int, b: int, a: int) -> int:
        """Ordnet ein RGBA-Pixel dem nächstgelegenen Palettenindex (0 = transparent) zu."""
        if a < 128:
            return 0
        return min(
            range(1, len(self.palette)),
            key=lambda i: (
                (self.palette[i][0] - r) ** 2
                + (self.palette[i][1] - g) ** 2
                + (self.palette[i][2] - b) ** 2
            ),
        )

    def _nearest_color2(self, r: int, g: int, b: int, a: int, allow_zero: bool = False) -> int:
        if not allow_zero and a < 128:
            return 0
        start = 0 if allow_zero else 1
        return min(
            range(start, len(self.palette)),
            key=lambda i: (
                (self.palette[i][0] - r) ** 2
                + (self.palette[i][1] - g) ** 2
                + (self.palette[i][2] - b) ** 2
            ),
        )

    def convert_cell(
        self, box: Tuple[int, int, int, int]
    ) -> Tuple[bytes, Image.Image]:
        """Konvertiert eine einzelne Sprite-Zelle in 4-Bitplane-Rohdaten und Vorschaubild."""
        assert self.image is not None
        s = self.image.crop(box)
        s = s.crop(s.getbbox())
        s.thumbnail((self.size, self.size), Image.NEAREST)

        t = Image.new("RGBA", (self.size, self.size))
        t.paste(s, ((self.size - s.width) // 2, self.size - s.height))

        data = bytearray()
        prev = Image.new("RGB", (self.size, self.size))

        for y in range(self.size):
            row = []
            for x in range(self.size):
                r, g, b, a = t.getpixel((x, y))
                c = self._nearest_color(r, g, b, a)
                row.append(c)
                prev.putpixel((x, y), self.palette[c])
            for x in range(0, self.size, 4):
                w = sum(
                    1 << (4 * n + p)
                    for p in range(4)
                    for n in range(4)
                    if (row[x + p] >> n) & 1
                )
                data += w.to_bytes(2, "little")

        return bytes(data), prev

    '''
    Load a Map Tile PNG
    '''
    def Load_MapTiles(
        self,
        image_path: str | Path,
        tile_w: int = 16,
        tile_h: int = 16,
        punch_bg: bool = False,
    ) -> None:
        """Zerlegt ein lückenloses Tilesheet in ein festes Raster."""
        im = Image.open(image_path).convert("RGBA")
        if punch_bg and im.getextrema()[3][0] == 255:
            bg = im.getpixel((0, 0))
            px = im.load()
            for y in range(im.height):
                for x in range(im.width):
                    if px[x, y] == bg:
                        px[x, y] = (0, 0, 0, 0)

        self.image = im
        self.size = tile_h
        self.cells = [
            (x, y, x + tile_w, y + tile_h)
            for y in range(0, im.height - tile_h + 1, tile_h)
            for x in range(0, im.width - tile_w + 1, tile_w)
        ]

    def convert_tile(self, box: Tuple[int, int, int, int]) -> Tuple[bytes, Image.Image]:
        """Wie convert_cell, aber OHNE getbbox()-Crop und OHNE Thumbnail-Verschiebung."""
        assert self.image is not None
        tile = self.image.crop(box).resize((self.size, self.size), Image.NEAREST)
        data = bytearray()
        prev = Image.new("RGB", (self.size, self.size))

        for y in range(self.size):
            row = []
            for x in range(self.size):
                r, g, b, a = tile.getpixel((x, y))
                c = self._nearest_color2(r, g, b, a, True)
                row.append(c)
                prev.putpixel((x, y), self.palette[c])
            for x in range(0, self.size, 4):
                w = sum(
                    1 << (4 * n + p)
                    for p in range(4)
                    for n in range(4)
                    if (row[x + p] >> n) & 1
                )
                data += w.to_bytes(2, "little")
        return bytes(data), prev

    '''
    Export everything
    '''
    def export(
        self,
        output_prefix: str | Path,
        indices: Optional[Iterable[int]] = None,
        scale: int = 1,
        use_grid: bool = False,
    ) -> int:
        pick = list(indices) if indices else list(range(len(self.cells)))
        convert_fn = self.convert_tile if use_grid else self.convert_cell
        results = [convert_fn(self.cells[i]) for i in pick]

        sheet = Image.new("RGB", ((self.size ) * len(results), self.size), (60, 0, 60))
        for i, (_, preview) in enumerate(results):
            sheet.paste(preview, ((self.size ) * i, 0))

        prefix = str(output_prefix)
        if DEBUG:
            sheet.resize((sheet.width * scale, self.size * scale), Image.NEAREST).save(f"{prefix}.new.png")
            open(f"{prefix}.bin", "wb").write(b"".join(d for d, _ in results))
        return (len(self.cells), b"".join(d for d, _ in results))

class TitelConverter:

    def __init__(self, mapFile,
                       tile_w: int = 16, tile_h: int = 16,
                       map_w:  int = 64, map_h:  int = 12):
        self.mapFile = mapFile
        self.path = Path(mapFile).parent
        self.tile_w  = tile_w
        self.tile_h  = tile_h
        self.map_w   = map_w
        self.map_h   = map_h

        self.MapTileGfx = []
        self.HUDTileGfx = []
        self.EnemyTileGfx = []
        self.OverWorld = bytearray(self.map_w * self.map_h)
        self.UnderWorld = bytearray(self.map_w * self.map_h)
        self.Flags = bytearray(32)
        self.Pipes = bytearray()
        self.Enemies = bytearray()
        self.Objects = []

        self.MapNumber = int(re.search(r"(\d+)", mapFile).group(1))
        self.jSon = json.load(open(mapFile, encoding="utf-8"))
        w, h = self.jSon["width"], self.jSon["height"]
        assert w % self.map_w == 0 and h == self.map_h, f"{mapFile}: Breite muss Vielfaches von 64 sein, Hoehe 12"
        self.parts = w // self.map_w
        assert self.parts <= 5, f"{mapFile}: hoechstens 5 Teile (320 Spalten)"
        return

    '''
    Get json property value by name, supporting both dict and list formats.
    '''
    def get_property(self, obj: dict, key: str, default=None):
        props = obj.get("properties")
        if isinstance(props, dict):
            return props.get(key, default)
        if isinstance(props, list):
            for item in props:
                if isinstance(item, dict) and item.get("name") == key:
                    return item.get("value", default)
        return default

    def generateTileGfx(self):
        for tileset in self.jSon["tilesets"]:
            imageFile = str(self.path) + "/" +tileset["image"]

            converter = SpriteConverter()

            #Check for Indices property and use the right converter
            indices_raw = self.get_property(tileset, "Indices")
            if indices_raw is not None:
                converter.load_image(imageFile)
                indices = [int(x.strip()) for x in str(indices_raw).split(",") if x.strip()]
                count = converter.export(imageFile[:-4], indices=indices)
            else:
                converter.Load_MapTiles(imageFile, punch_bg=True)
                count = converter.export(imageFile[:-4], indices=None)
            print(count[0], "Figuren gefunden")
            
            if tileset["class"] == "MapTiles":
                assert tileset["tilecount"] >= 22, f"{self.mapFile}: Kachelsatz braucht 22 Kacheln"
                assert tileset["columns"] >= 22, f"{self.mapFile}: Kachelsatz braucht 22 Spalten"
                assert tileset["imagewidth"] >= 352 and tileset["imageheight"] == 16, f"{self.mapFile}: Kachelsatz braucht 352x16px"
                self.MapTileGfx.append(count[1])
            if tileset["class"] == "HUD":
                self.HUDTileGfx.append(count[1])
            if tileset["class"] == "Enemy":
                self.EnemyTileGfx.append(count[1])
        return

    def generateOverworld(self, jSon, isUnderworld):
        for layer in jSon["layers"]:    # spaetere Ebenen ueberdecken fruehere
            if layer["type"] == "tilelayer":
                assert isinstance(layer["data"], list), f"{self.mapFile}: Ebenenformat auf CSV stellen"
                for i, gid in enumerate(layer["data"]):
                    gid &= 0x0FFFFFFF        # Spiegel-Bits weg
                    if not gid:
                        continue
                    ts = max((s for s in self.jSon["tilesets"] if s["firstgid"] <= gid), key=lambda s: s["firstgid"])
                    t = gid - ts["firstgid"]
                    if ts["class"] == "HUD":
                        assert t == 0, f"{self.mapFile}: aus dem HUD-Set nur die Muenze verwenden"
                        t = 24
                    else:
                        assert ts["class"] == "MapTiles", f"{self.mapFile}: falsches Tileset in der Ebene"
                        if ts["tilecount"] == 22 and t == 3:
                            t = 24           # alte Karten
                    (self.UnderWorld if isUnderworld else self.OverWorld)[i] = t
            elif layer["type"] == "objectgroup":
                for o in layer["objects"]:
                    o["u"] = int(isUnderworld)
                self.Objects += layer["objects"]

    def generateMapData(self):
        for layergrp in self.jSon["layers"]:    #LayerGruppe
            print(layergrp["name"].lower())
            if layergrp["name"].lower() == "underworld":
                self.generateOverworld(layergrp, True)
            else:
                self.generateOverworld(layergrp, False)
            

    def generatePipes(self):
        named = {o.get("name","").lower(): o for o in self.Objects}
        self.Objects = [o for o in self.Objects if not o.get("name","").lower().startswith(("rohr","ziel"))]
        cell = lambda o: (int((o["x"]+o.get("width",0)/2)//16), int((o["y"]+o.get("height",0)/2)//16))

        for n, o in sorted(named.items()):
            if n.startswith("rohr"):
                (x, y), (zx, zy) = cell(o), cell(named["ziel"+n[4:]])
                self.Pipes += bytes([x*4 | o["u"], y*16-16, zx*4 | named["ziel"+n[4:]]["u"], zy*16])
        assert len(self.Pipes) <= 16, f"{self.mapFile}: hoechstens 4 Roehren"
        self.Pipes = self.Pipes.ljust(16, b"\xff")

    def generateEnemyData(self):
        enemy_count = 0
        
        for o in self.Objects:
            if o is None:
                self.Enemies += bytes(5)                # Richtung 0 = kein Gegner
                continue

            #Enemy Type
            # bit 0 = CanDie
            eType = 0
            SpriteNumber = 0
            prop = self.get_property(o, "CanDie")
            if prop is not None:
                eType = 1 if prop else 0
            prop = self.get_property(o, "Sprite")
            if prop is not None:
                SpriteNumber = int(prop)

            # HighNibble = SpriteNumber
            # LowNibble  = Flags
            eType=((SpriteNumber & 0x0F) << 4) | (1 if eType else 0)
            left = round(o["x"] / 16)
            right = round((o["x"] + o["width"]) / 16) - 1
            row = round(o["y"] / 16)
            assert 0 <= left < right <= self.map_w - 1 and 1 <= row <= 10, f"{self.mapFile}: Gegner-Rechteck pruefen"
            self.Enemies += bytes([left * 4, row * 16, 1, left * 4, right * 4, eType])
            enemy_count += 1

        # fill up to 79
        for p in range(len(self.Enemies)-1, 78): 
            self.Enemies += bytes([0])
        self.Enemies += bytes([enemy_count])

    def generateFlags(self):
        for ts in self.jSon["tilesets"]:
            if ts["class"] != "MapTiles":
                continue
            for tile in ts.get("tiles", []):
                if self.get_property(tile, "solid"):
                    self.Flags[tile["id"]] = 3      # solid ist auch begehbar
                elif self.get_property(tile, "walkable"):
                    self.Flags[tile["id"]] = 1
        assert any(self.Flags), f"{self.mapFile}: keine Kachel mit solid/walkable markiert"

    def slicePart(self, full, p):
        """Schneidet Teil p (64 Spalten) aus der breiten Karte."""
        width, px = full["width"], self.map_w * self.tile_w
        def walk(layer):
            if layer["type"] == "group":
                for sub in layer["layers"]:
                    walk(sub)
            elif layer["type"] == "tilelayer":
                d = layer["data"]
                layer["data"] = [v for y in range(self.map_h)
                                 for v in d[y*width + p*self.map_w : y*width + (p+1)*self.map_w]]
            elif layer["type"] == "objectgroup":
                def part(o):
                    pipe = o.get("name", "").lower().startswith(("rohr", "ziel"))
                    return int((o["x"] + (o.get("width", 0)/2 if pipe else 0)) // px)
                layer["objects"] = [o for o in layer["objects"] if part(o) == p]
                for o in layer["objects"]:
                    o["x"] -= p * px
        js = copy.deepcopy(full)
        for layer in js["layers"]:
            walk(layer)
        return js

    def GenerateBinary(self):
        self.generateTileGfx()
        self.generateFlags()
        full = self.jSon
        records, coins = [], 0
        for p in range(self.parts):
            self.jSon = self.slicePart(full, p)
            self.OverWorld = bytearray(self.map_w * self.map_h)
            self.UnderWorld = bytearray(self.map_w * self.map_h)
            self.Pipes, self.Enemies, self.Objects = bytearray(), bytearray(), []
            self.generateMapData()
            self.generatePipes()      # rohrN und zielN muessen im selben Teil liegen
            self.generateEnemyData()
            assert self.Enemies[-1] <= 13, f"{self.mapFile}: Teil {p+1} hat mehr als 13 Gegner"
            coins += self.OverWorld.count(24) + self.UnderWorld.count(24)
            records.append(bytes(self.OverWorld + self.Enemies + self.Pipes + self.UnderWorld))
        assert 0 < coins <= 99, f"{self.mapFile}: 1 bis 99 Muenzen noetig, sind {coins}"

        self.Flags[30] = len(self.EnemyTileGfx)   # Anzahl Gegner-Sets
        self.Flags[31] = self.parts               # Anzahl Teile

        maps = b"".join(self.MapTileGfx).ljust(24*128, b"\0")
        gfx = maps + b"".join(self.HUDTileGfx) + b"".join(self.EnemyTileGfx)

        with open(f"raum{self.MapNumber}.bin", "wb") as f:
            f.write(self.Flags + gfx)
        with open(f"part{self.MapNumber}.bin", "wb") as f:
            f.write(b"".join(records))
        print(self.mapFile, "->", f"raum{self.MapNumber}.bin, part{self.MapNumber}.bin ({self.parts} Teile)")


files = sys.argv[1:]
assert files, "keine raum*.tmj gefunden"
for fn in files:
    convert = TitelConverter(fn)
    convert.GenerateBinary()