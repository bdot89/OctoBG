# media/coffee.tga (64 x 64, 32-bit): Buy Me a Coffee's own cup on their yellow, for the support button in the window header.
# OctoBG, UpsiUI and DMorph use this same file. The cup is tools/bmc-logo.svg, unchanged, from
# https://cdn.buymeacoffee.com/buttons/bmc-new-btn-logo.svg (the logo on their own buttons); only used to link to our page there.
#   uv run --with pillow python tools/MakeCoffee.py [preview.png]
import os, struct, subprocess, sys, tempfile
from PIL import Image, ImageChops, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__)); N = 64
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
tmp = tempfile.mkdtemp(); page, shot = os.path.join(tmp, "p.html"), os.path.join(tmp, "p.png")
svg = open(os.path.join(HERE, "bmc-logo.svg"), encoding="utf-8").read()
open(page, "w", encoding="utf-8").write('<style>*{margin:0}body{width:1024px;height:1024px;overflow:hidden}div{position:absolute;inset:16px;border-radius:210px;'
  'background:#FFDD00}svg{position:absolute;height:800px;width:560px;left:232px;top:112px}</style><div></div>' + svg)
subprocess.run([CHROME, "--headless=new", "--user-data-dir=" + os.path.join(tmp, "u"), "--default-background-color=00000000",
  "--hide-scrollbars", "--window-size=1024,1024", "--screenshot=" + shot, "file:///" + page.replace("\\", "/")], check=True, capture_output=True)
im = Image.open(shot).convert("RGBA").crop((0, 0, 1024, 1024))
# premultiplied shrink, so no dark or light fringe; clear pixels keep the yellow
r, g, b, a = im.split()
pm = Image.merge("RGBA", [ImageChops.multiply(c, a) for c in (r, g, b)] + [a]).resize((N, N), Image.BOX)
out = Image.new("RGBA", (N, N))
for y in range(N):
    for x in range(N):
        R, G, B, A = pm.getpixel((x, y))
        out.putpixel((x, y), (min(255, R*255//A), min(255, G*255//A), min(255, B*255//A), A) if A else (255, 221, 0, 0))
with open(os.path.join(HERE, "..", "media", "coffee.tga"), "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 8))   # bottom-left origin
    for y in range(N - 1, -1, -1):
        for x in range(N):
            R, G, B, A = out.getpixel((x, y)); f.write(bytes((B, G, R, A)))
if len(sys.argv) > 1:
    pv = Image.new("RGBA", (420, 200), (18, 22, 28, 255)); pv.alpha_composite(out.resize((180, 180), Image.LANCZOS), (10, 10))
    for i, s in enumerate((16, 18, 20, 22, 32)): pv.alpha_composite(out.resize((s, s), Image.BILINEAR), (205 + i * 40, 80))
    pv.resize((1260, 600), Image.NEAREST).save(sys.argv[1])
