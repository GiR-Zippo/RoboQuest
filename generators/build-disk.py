import struct

img = bytearray(b"\xE5" * 819200)
DIR, BLK = 20480, 2048
block, entry = 4, 0          # Block 0-3 bleiben fuers Verzeichnis frei

def add(name, data):
    global block, entry
    n, e = name.split(".")
    for ex, off in enumerate(range(0, len(data), 16384)):
        part = data[off:off+16384]
        blocks = []
        for i in range(0, len(part), BLK):
            chunk = part[i:i+BLK].ljust(BLK, b"\x1A")
            img[DIR+block*BLK : DIR+(block+1)*BLK] = chunk
            blocks.append(block); block += 1
        d = (b"\0" + n.ljust(8).encode() + e.ljust(3).encode()
             + bytes([ex, 0, 0, (len(part)+127)//128])
             + struct.pack("<8H", *(blocks + [0]*(8-len(blocks)))))
        img[DIR+entry*32 : DIR+entry*32+32] = d
        entry += 1

def binary(src, start, maxlen):
    d = open(src, "rb").read()
    assert len(d) <= maxlen, src + " zu gross"
    return struct.pack("<BHHH", 0xFE, start, start+len(d)-1, start) + d

def binary_header(src):
    d = open(src, "rb").read()
    return d


add("GAME.BIN", binary("game.bin", 0xC000, 0x1FFF))  # CFFF = DONE
add("INTROIMG.BIN", binary_header("Intro/IntroImage.bin")) # hat den head schon
add("INTROMUS.BIN", binary("Intro/Weekend.pt3", 0x9360, 0x2C00))
for r in (1, 2, 3, 4):
    add(f"RAUM{r}.BIN", binary(f"raum{r}.bin", 0x9000, 0x3000))
for r in (1, 2, 3, 4):
    add(f"RAUM{r}.BIN", binary(f"raum{r}.bin", 0x9000, 0x3000))
    add(f"PART{r}.BIN", binary(f"part{r}.bin", 0xA000, 0x1FFF))


#add("RAUM1MUS.BIN", binary("Levels/Hairdog - Soft.pt3", 0x9360, 0x2C00))

# The Loader
bas = ['10 CLEAR 200,&H8FFF:CLS:KEY OFF',
       '15 PRINT "LOADING...',
       '20 BLOAD"GAME.BIN"',
       '100 REM Music Select',
       '110 INPUT "Musik an (j/n)";A$',
       '120 IF A$="j" THEN GOTO 990',
       '200 REM SFX Select',
       '210 INPUT "SFX an (j/n)";A$',
       '220 IF A$="n" THEN GOTO 1000',
       '230 POKE &HC003,2 : REM SFX ONLY',
       '240 GOTO 1000',
       '990 POKE &HC003,1 : REM MUSIC ONLY',
       '1000 SCREEN 5:DEFUSR=&HC000:X=USR(0)']
add("AUTOEXEC.BAS", ("\r\n".join(bas) + "\r\n\x1A").encode())

# Soundtest for broken A5105 sound
bas2 =['10 CLS:DIM P(3),E(3)',
'20 FOR I=1 TO 3:P(I)=448:E(I)=0:NEXT:V=1',
'30 SOUND 7,7',
'40 GOSUB 500',
'100 K$=INKEY$:IF K$="" THEN 100',
'110 IF K$="1" OR K$="2" OR K$="3" THEN V=VAL(K$):E(V)=1-E(V):GOTO 200',
'120 D=0',
'130 IF K$="q" OR K$="Q" THEN D=-1',
'140 IF K$="a" OR K$="A" THEN D=1',
'150 IF K$="w" OR K$="W" THEN D=-10',
'160 IF K$="s" OR K$="S" THEN D=10',
'170 IF K$="0" THEN P(V)=448',
'175 IF K$="e" OR K$="E" THEN CLS:INPUT "Periode";P(V):CLS',
'180 IF K$="x" OR K$="X" THEN 400',
'190 P(V)=P(V)+D',
'195 IF P(V)<1 THEN P(V)=1',
'196 IF P(V)>4095 THEN P(V)=4095',
'200 GOSUB 500:GOTO 100',
'400 FOR I=8 TO 10:SOUND I,0:NEXT:END',
'500 FOR I=1 TO 3',
'510 SOUND 2*I-2,P(I)-256*INT(P(I)/256)',
'520 SOUND 2*I-1,INT(P(I)/256)',
'530 SOUND 7+I,15*E(I)',
'540 NEXT',
'550 LOCATE 0,0',
'560 FOR I=1 TO 3',
'570 C=INT(1200*LOG(448/P(I))/LOG(2)+.5)',
'580 M$=" ":IF I=V THEN M$=">"',
'590 S$="aus":IF E(I) THEN S$="AN "',
'600 PRINT M$;I;S$;" P=";P(I);INT(1171875/P(I)+.5)/10;"Hz";C;"ct    "',
'610 NEXT',
'620 PRINT "1-3 an/aus  Q/A fein  W/S grob"',
'630 PRINT "0 reset     X Ende"',
'640 RETURN']

bas3 =['10 CLS',
'20 PLAY"t150s9m5000l8","t150s9m5000l8","t150s9m5000v14l8"',
'30 PLAY"o4l8ggo5ce4g4g","o4l8eego5c4e4e","o4co5co4co5co5co4co5c"',
'40 PLAY"o5f+d4o4a2r8","o5do4a4f+2r8","o4do5do4do5do4do5do4do5d"'
]

add("STEST.BAS", ("\r\n".join(bas3) + "\r\n\x1A").encode())

#write the disk
open("game.bic.img", "wb").write(img)