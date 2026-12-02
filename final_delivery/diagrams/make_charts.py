"""Final Delivery charts (static, print). Data: delivery_4/cost/capacity_model_final.csv and D4 §4.5.
Usage (repository root):  python final_delivery/diagrams/make_charts.py .   (needs matplotlib)"""
import csv, sys
from pathlib import Path
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(sys.argv[1])
OUT = [ROOT / "final_delivery/diagrams", ROOT / "final_delivery/src/paper/figures"]
D3, D4 = "#257de0", "#f47230"
INK, MUTED, GRID = "#1d232b", "#5b6573", "#e3e7ec"
plt.rcParams.update({"font.family": "DejaVu Sans", "font.size": 9, "axes.edgecolor": GRID,
                     "axes.labelcolor": MUTED, "xtick.color": MUTED, "ytick.color": INK,
                     "svg.fonttype": "none"})

def fmt(v):
    return format(v, ".3f").rstrip("0").rstrip(".")

def style(ax):
    for s in ("top", "right", "left"):
        ax.spines[s].set_visible(False)
    ax.spines["bottom"].set_color(GRID)
    ax.xaxis.grid(True, color=GRID, lw=0.6); ax.set_axisbelow(True)
    ax.tick_params(length=0)

def save(fig, name):
    for d in OUT:
        d.mkdir(parents=True, exist_ok=True)
    fig.savefig(OUT[0] / f"{name}.svg", bbox_inches="tight")   # report (HTML -> PDF)
    fig.savefig(OUT[1] / f"{name}.pdf", bbox_inches="tight")   # paper, poster, slides (LaTeX)
    plt.close(fig)

# 1) worst utilisation after losing one AZ at peak, core services
rows = [r for r in csv.DictReader(open(ROOT / "delivery_4/cost/capacity_model_final.csv")) if r["core_path"] == "True"]
rows.sort(key=lambda r: float(r["d3_peak_rho_after_az_loss"]))
labels = [f'{r["id"]} {r["name"]}' for r in rows]
a = [float(r["d3_peak_rho_after_az_loss"]) for r in rows]
b = [float(r["d4_peak_rho_after_az_loss"]) for r in rows]
fig, ax = plt.subplots(figsize=(6.4, 4.6))
y = range(len(rows)); h = 0.38
ax.barh([i + h/2 + 0.02 for i in y], a, height=h, color=D3, label="Delivery 3 sizing")
ax.barh([i - h/2 - 0.02 for i in y], b, height=h, color=D4, label="Final sizing (ADR-15)")
for i, (va, vb) in enumerate(zip(a, b)):
    ax.text(va + 0.015, i + h/2 + 0.02, fmt(va), va="center", fontsize=7.5, color=INK, bbox=dict(fc="white", ec="none", pad=0.4))
    ax.text(vb + 0.015, i - h/2 - 0.02, fmt(vb), va="center", fontsize=7.5, color=INK, bbox=dict(fc="white", ec="none", pad=0.4))
ax.axvline(1.0, color=INK, lw=1, ls=(0, (4, 3)))
ax.text(1.01, -0.75, "saturation (ρ = 1)", ha="left", fontsize=8, color=INK)
ax.set_yticks(list(y)); ax.set_yticklabels(labels)
ax.set_xlim(0, 1.32); ax.set_xlabel("Utilisation ρ of the surviving tasks after losing one AZ at peak")
style(ax)
ax.legend(loc="lower left", bbox_to_anchor=(0, 1.0), ncol=2, frameon=False, fontsize=8)
save(fig, "chart_az_loss_utilisation")

# 2) error budget consumption (equivalent full-outage minutes per month)
modes = ["A · task failure", "B · AZ loss", "C · RDS failover", "Total"]
d3 = [4.5, 1.25, 12.0, 17.8]
d4 = [0.2, 0.17, 4.0, 4.4]
fig, ax = plt.subplots(figsize=(6.4, 2.9))
y = list(range(len(modes)))[::-1]
ax.barh([i + h/2 + 0.02 for i in y], d3, height=h, color=D3, label="Delivery 3 design")
ax.barh([i - h/2 - 0.02 for i in y], d4, height=h, color=D4, label="Final design")
for i, va, vb in zip(y, d3, d4):
    ax.text(va + 0.4, i + h/2 + 0.02, f"{va:g} min", va="center", fontsize=7.5, color=INK, bbox=dict(fc="white", ec="none", pad=0.4))
    ax.text(vb + 0.4, i - h/2 - 0.02, f"{vb:g} min", va="center", fontsize=7.5, color=INK, bbox=dict(fc="white", ec="none", pad=0.4))
ax.axvline(43.8, color=INK, lw=1, ls=(0, (4, 3)))
ax.text(43.3, 3.45, "99.9 % budget\n43.8 min/month", ha="right", va="center", fontsize=8, color=INK)
ax.set_yticks(y); ax.set_yticklabels(modes)
ax.set_xlim(0, 46); ax.set_xlabel("Expected downtime of the ordering path (min/month)")
style(ax)
ax.legend(loc="center", frameon=False, fontsize=8, bbox_to_anchor=(0.62, 0.55))
save(fig, "chart_error_budget")
print("charts ok")
