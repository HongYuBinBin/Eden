"""Charts drawn by the reviewer from the paper text and the repository.

1) hparams.png - paper value vs code default vs shipped training script,
   for the seven architecture hyperparameters the paper names.
Usage: python3 -I tools/charts.py <outdir>
"""
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.lines import Line2D

OUT = sys.argv[1].rstrip("/")

font_manager.fontManager.addfont("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc")
plt.rcParams["font.family"] = ["Noto Sans CJK KR", "DejaVu Sans"]
plt.rcParams["axes.unicode_minus"] = False

C_PAPER, C_DEF, C_SCRIPT = "#cf3f37", "#8b5a8f", "#2d6bb3"
X_PAPER, X_DEF, X_SCRIPT = 0.10, 0.42, 0.74

# (label, paper, code default, train_spindr.sh)
ROWS = [
    ("$L_{enc}$   포켓 인코더 층수", 4, 6, 6),
    ("$d_{inv}^{enc}$   포켓 인코더 차원", 256, 256, 384),
    ("$d_{equi}$   등변 차원", 64, 128, 256),
    ("$d_{inv}^{dec}$   리간드 디코더 차원", 384, 384, 512),
    ("$L_{dec}$   리간드 디코더 층수", 12, 12, 12),
    ("$d_{\\ell}$   잠재 어텐션 차원", 64, 64, 64),
    ("$n_{heads}$   어텐션 헤드", 32, 32, 32),
]

fig, ax = plt.subplots(figsize=(12.2, 5.4), dpi=190)
n = len(ROWS)

for i, (label, paper, dflt, script) in enumerate(ROWS):
    yy = n - 1 - i
    agree = len(set((paper, dflt, script))) == 1
    ax.plot([X_PAPER, X_SCRIPT], [yy, yy],
            color="#ececec" if agree else "#d9d9d9", lw=2.5, zorder=1)
    if not agree:
        ax.axhspan(yy - 0.42, yy + 0.42, xmin=0.0, xmax=0.995,
                   color="#cf3f37", alpha=0.045, zorder=0)
    for x, v, c, m in ((X_PAPER, paper, C_PAPER, "o"),
                       (X_DEF, dflt, C_DEF, "s"),
                       (X_SCRIPT, script, C_SCRIPT, "D")):
        ax.scatter([x], [yy], s=150, color=c, marker=m, zorder=3,
                   edgecolor="white", linewidth=1.5)
        ax.annotate(str(v), (x, yy), textcoords="offset points", xytext=(17, 0),
                    ha="left", va="center", color=c, fontsize=12.5,
                    fontweight="bold" if c is C_PAPER else "normal")
    if agree:
        ax.annotate("일치", (0.95, yy), ha="left", va="center",
                    fontsize=11.5, color="#9a9a9a")
    else:
        ax.annotate("어긋남", (0.95, yy), ha="left", va="center",
                    fontsize=11.5, color=C_PAPER, fontweight="bold")

ax.set_yticks(range(n))
ax.set_yticklabels([r[0] for r in ROWS][::-1], fontsize=13)
ax.set_xticks([X_PAPER, X_DEF, X_SCRIPT])
ax.set_xticklabels(["논문 Results 본문", "flowr/train.py 기본값", "scripts/train_spindr.sh"],
                   fontsize=12)
for t, c in zip(ax.get_xticklabels(), (C_PAPER, C_DEF, C_SCRIPT)):
    t.set_color(c)
ax.xaxis.set_ticks_position("top")
ax.xaxis.set_label_position("top")
ax.set_xlim(-0.02, 1.12)
ax.set_ylim(-0.75, n - 0.25)
for s in ("top", "right", "bottom", "left"):
    ax.spines[s].set_visible(False)
ax.tick_params(axis="both", length=0)

ax.annotate("어긋나는 네 행에서 방향이 전부 같다 - 코드 쪽이 논문보다 크다.\n"
            "포켓 인코더 층수만 기본값에서 이미 어긋나고, 나머지 셋은 학습 스크립트가 키운다.",
            xy=(0.0, -0.62), fontsize=12, color="#23324a", va="top",
            annotation_clip=False)

fig.tight_layout()
fig.savefig(f"{OUT}/hparams.png", bbox_inches="tight", facecolor="white")
print("saved", f"{OUT}/hparams.png")
