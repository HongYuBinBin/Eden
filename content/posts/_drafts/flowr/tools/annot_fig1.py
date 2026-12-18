"""Annotate the published FLOWR Fig. 1 (Nat Comput Sci 2026, CC BY 4.0).

Markers match the triangulation table in the post:
  1 pocket encoder depth   2 encode-once   3 pocket cross-attention   4 interaction channels
Usage: python3 -I tools/annot_fig1.py <raw_png> <out_png>
"""
import sys
from PIL import Image, ImageDraw
sys.path.insert(0, __file__.rsplit("/", 1)[0])
import ink

SRC, OUT = sys.argv[1], sys.argv[2]

base = Image.open(SRC).convert("RGB")
W, H = base.size
TOP, BOT = 104, 212
canvas = Image.new("RGB", (W, H + TOP + BOT), "#ffffff")
canvas.paste(base, (0, TOP))
d = ImageDraw.Draw(canvas, "RGBA")


def y(v):
    return v + TOP


# ---- top band memo -------------------------------------------------------
ink.memo(canvas, "논문 본문과 공개 코드가 어긋나는 네 자리", (28, 26), size=46, col=ink.RED)
ink.memo(canvas, "(원본 그림은 그대로, 표시만 더했다)", (28, 72), size=30, col="#6b6b6b")

# ---- boxes + markers -----------------------------------------------------
# 1 pocket encoder
ink.box(canvas, 1, (418, y(40), 806, y(196)), w=4, dash=True)
ink.marker(canvas, 1, (400, y(52)), r=24)

# 2 encoder -> decoder hand-off arrow (encode once)
ink.marker(canvas, 2, (660, y(228)), r=24)

# 3 pocket cross-attention
ink.box(canvas, 3, (526, y(270), 700, y(342)), w=4)
ink.marker(canvas, 3, (508, y(262)), r=24)

# 4 protein-ligand feature matrix
ink.box(canvas, 4, (914, y(52), 1052, y(188)), w=4, dash=True)
ink.marker(canvas, 4, (896, y(44)), r=24)

# ---- short on-figure notes in free space ---------------------------------
ink.memo(canvas, "13종? 9종?", (1066, y(196)), size=38, col=ink.MK[4])
ink.memo(canvas, "논문 4층 / 코드 6층", (424, y(6)), size=30, col=ink.MK[1])

# ---- bottom legend band --------------------------------------------------
ly = y(H) + 16
d.line([(28, ly - 6), (W - 28, ly - 6)], fill="#d8d8d8", width=2)
rows = [
    (1, "포켓 인코더 깊이: 논문 4층, 코드 기본값 6층, 배포된 학습 스크립트도 6층"),
    (2, "포켓 인코딩은 포켓당 한 번만 (fm_pocket.py:2062), 모든 적분 스텝이 재사용"),
    (3, "포켓 교차 어텐션 = SemlaCondAttention (pocket.py:689), L1582-1583에서 주입"),
    (4, "상호작용 채널: 논문은 13종, 코드는 9종 (4종이 주석 처리돼 있다)"),
]
for i, (n, text) in enumerate(rows):
    ry = ly + 20 + i * 46
    ink.marker(canvas, n, (50, ry + 12), r=18, w=3)
    ink.memo(canvas, text, (82, ry - 6), size=34, col="#23324a")

canvas.save(OUT)
print("saved", OUT, canvas.size)
