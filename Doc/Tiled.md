# How to build a Map

---
This little thing uses [Tiled](https://github.com/mapeditor/tiled) to build the maps.

---

## Tiles
---

### MapTiles
Size: 384x16 
Tiles: 24 
Colors: 16

**MapTiles have to be Class: MapTiles**

---
### HUDTiles
Size: 176x16
Tile 0      - the coin we have to collect
Tile 1-10   - the numbers

**Coins have to be Class: HUD**

---
### Enemy Sprite Tiles
Type: Inline
Size: 96x16 
Tile 0-2 - right direction
Tile 2-5 - left direction

Type: Convert
Size: doesn't matter
User-Parameter:
Inices(String) - Tiles you need to extract [6, 7, 8, 9, 10, 11]

**Enemies have to be Class: Enemy**

---
## Tiled
Overworld maps and objects have to be in group: Overworld

Underworld maps and objects have to be in group: Underworld

Breite: 320 Spalten (64, 128, 192, 256 or 320)

Höhe: immer 12

Münzen: 99 pro Level, alle Parts und Underworld zusammen

Gegner: 13 per Part

Röhren: 4 per Part, Eingang und Ziel im selben Teil


### Tiles
### MapTiles
| Parameter   | Type        | Values       | Description            |
| ----------- | ----------- |  ----------- | ---------------------- |
| walkable    | bool        | true/false   | can walked on          |
| solid       | bool        | true/false   | is solid               |


### ObjectGroups
### Enemies -> Enemyname
| Parameter   | Type        | Values       | Description            |
| ----------- | ----------- |  ----------- | ---------------------- |
| Sprite      | int         | 0-9          | Spritenumer to be used |
| CanDie      | bool        | true/false   | enemy can be destroyed by jumping |

### Pipes
| Parameter   | Type        | Values       | Description            |
| ----------- | ----------- |  ----------- | ---------------------- |
| Sprite      | int         | 0-9          | Spritenumer to be used |
| CanDie      | bool        | true/false   | enemy can be destroyed by jumping |
