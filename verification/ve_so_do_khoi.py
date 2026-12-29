"""Vẽ sơ đồ CORDIC từ các kết nối của design_1.bd. Chạy bằng Python 3 và Matplotlib."""
from pathlib import Path
import matplotlib as mpl
mpl.use("Agg")
from matplotlib import font_manager
from matplotlib.figure import Figure
from matplotlib.patches import Rectangle, Polygon

# Tọa độ tính bằng pt, gốc ở góc trên bên trái.
W, H, DPI = 720, 450, 300
INK, GREY, IRQ = "#111111", "#444444", "#333333"
WHITE, LIGHT = "#FFFFFF", "#EDEDED"
FONTS = ("Liberation Serif", "Times New Roman", "DejaVu Serif")
FONT = next(f for f in FONTS if f in {t.name for t in font_manager.fontManager.ttflist})
DOCS = Path(__file__).resolve().parent.parent / "docs"
mpl.rcParams.update({"font.family": FONT, "svg.fonttype": "path",
                     "svg.hashsalt": "cordic-sincos", "lines.scale_dashes": False})


def draw():
    fig = Figure(figsize=(W/72, H/72), dpi=DPI, facecolor=WHITE)
    ax = fig.add_axes([0, 0, 1, 1], xlim=(0, W), ylim=(H, 0))
    ax.set_axis_off()

    def text(x, y, label, size=12, bold=False, color=INK, rotation=0):
        ax.text(x, y, label, fontsize=size, color=color, rotation=rotation,
                ha="center", va="center", weight="bold" if bold else "normal",
                parse_math=False, zorder=4)

    def box(x, y, w, h, title, subtitle, *, ip=False, clock=False):
        ax.add_patch(Rectangle((x, y), w, h, facecolor=LIGHT if ip else WHITE,
                     edgecolor=GREY if clock else INK, linewidth=1.8 if ip else .95,
                     linestyle=(0, (4, 3)) if clock else "-", joinstyle="miter"))
        text(x+w/2, y+h/2-8, title, 12.5, True)
        text(x+w/2, y+h/2+8, subtitle, 9.7 if clock else 10.8, color=GREY)

    def wire(*points, kind="axi", arrow=False):
        # Đầu mũi tên kết thúc đúng tại mép khối, không lấn vào chữ.
        dashed = kind == "irq"
        width = 1.6 if kind == "axi" else 1.0
        color = IRQ if dashed else INK
        assert all(x == u or y == v for (x,y),(u,v) in zip(points,points[1:]))
        if arrow:
            x, y = points[-1]
            u, v = points[-2]
            d = abs(x-u) + abs(y-v)
            dx, dy = (x-u)/d, (y-v)/d
            bx, by = x-6*dx, y-6*dy
            ax.add_patch(Polygon([(x,y), (bx+2.7*dy,by-2.7*dx),
                                  (bx-2.7*dy,by+2.7*dx)], color=color, lw=0))
            points = (*points[:-1], (bx+dx, by+dy))
        ax.plot(*zip(*points), color=color, lw=width, solid_capstyle="butt",
                dash_capstyle="butt", solid_joinstyle="miter", dash_joinstyle="miter",
                ls=(0,(4,2.5)) if dashed else "-")

    # Hai bus LMB riêng cho lệnh và dữ liệu.
    box(12, 12, 198, 58, "BRAM cục bộ", "128 KB")
    box(12, 144, 198, 72, "MicroBlaze v11.0", "100 MHz")
    for x, name in [(58, "ILMB"), (149, "DLMB")]:
        wire((x,70), (x,144), kind="local")
        text(x+22, 107, name, 11.4)
    box(12, 268, 198, 46, "MDM", "mdm_1")
    wire((111,268), (111,216), kind="local")
    text(137, 242, "DEBUG", 11.4)
    box(12, 333, 198, 43, "Clock & Reset hệ thống",
        "Clocking Wizard 100 MHz / Proc Sys Reset", clock=True)

    box(296, 12, 112, 364, "AXI Interconnect", "1 × 6")
    wire((210,168), (296,168), arrow=True)
    text(253, 157, "M_AXI_DP", 11.5)

    # Thứ tự các cổng ra của microblaze_0_axi_periph trong Block Design.
    devices = [
        ("M05_AXI", "cordic_ip_0", "CORDIC Q2.14 • 0x44A00000"),
        ("M02_AXI", "GPIO 1", "axi_gpio_1 – LED"),
        ("M01_AXI", "GPIO 0", "axi_gpio_0 – Phím nhấn"),
        ("M00_AXI", "AXI UART Lite", "axi_uartlite_0 – USB–UART"),
        ("M04_AXI", "AXI Timer", "axi_timer_0 – Đo thời gian"),
        ("M03_AXI", "AXI INTC", "axi_intc_0 – Bộ điều khiển ngắt"),
    ]
    centers = {}
    for i, (port, name, label) in enumerate(devices):
        y = 36.5 + i*63
        centers[port] = y
        box(486, y-24.5, 156, 49, name, label, ip=(i == 0))
        wire((408,y), (486,y), arrow=True)
        text(447, y-10, port, 11.2)
        if i == 0:
            text(447, y+11, "AXI4-Lite", 10.6, color=GREY)

    # Chỉ GPIO đầu vào, UART Lite và Timer phát ngắt. IP CORDIC dùng polling.
    ax.add_patch(Rectangle((681,138), 27, 175, facecolor=WHITE, edgecolor=INK, lw=.95))
    text(694.5, 225.5, "xlconcat_0", 12.5, True, rotation=90)
    for i, port in enumerate(("M01_AXI","M00_AXI","M04_AXI")):
        y = centers[port]
        wire((642,y), (681,y), kind="irq", arrow=True)
        text(661.5, y-9, f"In{i}", 10.7, color=IRQ)
    y = centers["M03_AXI"]
    wire((694.5,313), (694.5,y), (642,y), kind="irq", arrow=True)
    wire((564,376), (564,394), (239,394), (239,199), (210,199), kind="irq", arrow=True)
    text(256, 288, "IRQ", 11.5, color=IRQ)

    ax.plot([12,708], [408,408], lw=.65, color=GREY)
    for x, center, kind, label in [(31,118,"axi","Bus AXI4-Lite"),
                                   (234,367,"local","Bộ nhớ cục bộ (LMB) và Debug"),
                                   (524,631,"irq","Tín hiệu ngắt (IRQ)")]:
        wire((x,428), (x+38,428), kind=kind)
        text(center, 428, label, 11.7)

    DOCS.mkdir(parents=True, exist_ok=True)
    for ext in ("png", "svg"):
        fig.savefig(DOCS / ("01_Block_Design." + ext), dpi=DPI,
                    facecolor=WHITE, transparent=False,
                    metadata={"Date": None} if ext == "svg" else {})


if __name__ == "__main__":
    draw()
