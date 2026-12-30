#!/usr/bin/env python3
"""Generate the edition's app icon without external artwork or dependencies."""
import struct, zlib, json, math, pathlib
root = pathlib.Path(__file__).resolve().parent / "Assets.xcassets"
app = root / "AppIcon.appiconset"; app.mkdir(parents=True, exist_ok=True)
(root/"Contents.json").write_text(json.dumps({"info":{"author":"xcode","version":1}}))
(app/"Contents.json").write_text(json.dumps({"info":{"author":"xcode","version":1},"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}]}))
n=1024; raw=bytearray()
for y in range(n):
    raw.append(0)
    for x in range(n):
        dx=(x-512)/340; dy=(y-512)/340; r=math.hypot(dx,dy)
        glow=max(0,1-r/1.45)
        inside=1/(1+math.exp(min(60,max(-60,(r-1)*130))))
        light=math.exp(-((dx+0.3)**2+(dy+0.35)**2)*2)
        red=10+int(40*glow+inside*(50+70*(1-light)))
        green=15+int(80*glow+inside*(60+100*light))
        blue=35+int(100*glow+inside*(95+25*light))
        edge=math.exp(-((r-1)*28)**2)
        raw.extend(max(0,min(255,int(c+edge*35))) for c in (red,green,blue))
def chunk(t,d):return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
(app/"icon.png").write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",n,n,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b""))
