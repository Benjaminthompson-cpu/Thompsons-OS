"""Generate a small brand-matching app icon, using only Python's standard library."""
import struct,zlib,sys
from pathlib import Path
out=Path(sys.argv[1]);out.mkdir(parents=True,exist_ok=True)
def chunk(t,d):return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
def icon(n,filename):
 rows=bytearray()
 for y in range(n):
  rows.append(0)
  for x in range(n):
   u,v=(x+.5)/n,(y+.5)/n
   bg=(12+int(v*8),22+int(v*10),38+int(v*15))
   qx,qy=max(abs(u-.5)-.22,0),max(abs(v-.5)-.22,0)
   rounded=qx*qx+qy*qy<=.11*.11
   tri=(.41<=u<=.65 and abs(v-.5)<=.145*(.65-u)/.24)
   rows.extend((13,26,38) if tri and rounded else (112,230,199) if rounded else bg)
 data=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",n,n,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(bytes(rows),9))+chunk(b"IEND",b"")
 (out/filename).write_bytes(data)
icon(120,"AppIcon60x60@2x.png");icon(180,"AppIcon60x60@3x.png")
