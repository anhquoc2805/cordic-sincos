"""Đọc kết quả quét RTL, tính sai số và xuất hai hình PNG 300 dpi vào docs/."""
from pathlib import Path
import numpy as np
import matplotlib as mpl
mpl.use('Agg')
import matplotlib.pyplot as plt

THU_MUC = Path(__file__).resolve().parent
HINH = THU_MUC.parent / "docs"
HINH.mkdir(exist_ok=True)
mpl.rcParams.update({
    'font.family': 'serif', 'font.serif': ['Liberation Serif', 'TeX Gyre Termes',
                                          'Times New Roman', 'DejaVu Serif'],
    'font.size': 11, 'axes.labelsize': 11.5, 'xtick.labelsize': 10.5,
    'ytick.labelsize': 10.5, 'axes.linewidth': 0.58, 'axes.edgecolor': 'black',
    'axes.axisbelow': True, 'grid.color': '#D9D9D9', 'grid.linewidth': 0.42,
    'axes.facecolor': 'white', 'figure.facecolor': 'white',
    'pdf.fonttype': 42, 'path.simplify': False,
})


def dinh_dang(ax):
    ax.set_xlim(-90, 90)
    ax.set_xticks(np.arange(-90, 91, 15))
    ax.tick_params(length=3, width=0.55, pad=3)
    ax.grid(True)


def luu(fig, ten):
    fig.savefig(HINH / f'{ten}.png', dpi=300, facecolor='white')
    plt.close(fig)


du_lieu = np.genfromtxt(THU_MUC / 'rtl.csv', delimiter=',', names=True, dtype=int)
q, x, y = (du_lieu[cot] for cot in ['q', 'cos', 'sin'])
if not np.array_equal(q, np.arange(-25736, 25737)):
    raise ValueError('Thiếu mã góc, trùng mã hoặc sai thứ tự trong tệp RTL.')
Q = 2**14
# Kiểm tra độc lập mã RTL theo mô hình số nguyên của lõi Q2.16.
i = np.arange(16)
bang_goc = np.rint(np.arctan(2.0**(-i)) * 65536).astype(int)
xx, yy, zz = np.full_like(q, 39797), np.zeros_like(q), q * 4
for k, goc_buoc in enumerate(bang_goc):
    huong = np.where(zz >= 0, 1, -1)
    xx, yy, zz = (xx - huong * (yy >> k), yy + huong * (xx >> k),
                  zz - huong * goc_buoc)
if not (np.array_equal((xx+2) >> 2, x) and np.array_equal((yy+2) >> 2, y)):
    raise ValueError('Mã đầu ra RTL khác với kết quả của mô hình số nguyên.')
print(f'Đã đối chiếu từng bit của {len(q):,} cặp kết quả.'.replace(',', '.'))
theta = q / Q
goc = np.rad2deg(theta)
# Chỉ giới hạn tọa độ hiển thị của hai mã biên. Góc tham chiếu vẫn là q/Q.
goc_ve = np.clip(goc, -90, 90)
fig, ax = plt.subplots(figsize=(6.30, 3.30))
fig.subplots_adjust(left=0.116, right=0.973, bottom=0.181, top=0.97)
dinh_dang(ax)
ax.set_ylim(-1.08, 1.08)
ax.set_yticks([-1, -0.5, 0, 0.5, 1], ['−1', '−0,5', '0', '0,5', '1'])
ax.axhline(0, lw=0.58, color='#777777')
ax.plot(goc_ve, x / Q, lw=1.35, c='black', label='cos(θ)')
ax.plot(goc_ve, y / Q, lw=1.4, c='#4A4A4A', ls=(0, (5, 3)), label='sin(θ)')
ax.set_xlabel('Góc θ (°)')
ax.set_ylabel('Giá trị đầu ra')
leg = ax.legend(loc='lower right', borderaxespad=0.85, framealpha=1,
                fancybox=False, edgecolor='black', labelspacing=0.30, handlelength=2.5)
leg.get_frame().set_linewidth(0.52)
luu(fig, 'CORDIC_Sin_Cos')

# Mỗi cột là giá trị lớn nhất trong một khoảng 1°. Hai khoảng biên nhận cả mã ±25.736.
chi_so = np.clip(np.floor(goc + 90).astype(int), 0, 179)
tam = np.arange(180) - 89.5
fig, axes = plt.subplots(2, 1, figsize=(6.30, 4.90), sharex=True)
fig.subplots_adjust(left=0.104, right=0.97, bottom=0.125, top=0.982, hspace=0.11)
for ax, ten, ma, ham, mau in zip(axes, ('cos', 'sin'), (x, y),
                                (np.cos, np.sin), ('#4A4A4A', '#7A7A7A')):
    sai_so = np.abs(ma - Q * ham(theta))
    dinh = np.argmax(sai_so)
    lon_nhat = np.full(180, -np.inf)
    np.maximum.at(lon_nhat, chi_so, sai_so)
    assert np.isfinite(lon_nhat).all()
    rms = np.sqrt(np.mean((sai_so/Q)**2))
    print(f'{ten}  max = {sai_so[dinh]/Q:.8f}  RMS = {rms:.8f}  '
          f'q = {q[dinh]}  góc = {goc[dinh]:.3f}°  đỉnh = {sai_so[dinh]:.3f} LSB')
    dinh_dang(ax)
    ax.set_ylim(0, 4.68)
    ax.set_yticks(range(5))
    ax.set_ylabel(f'Sai số {ten}(θ) (LSB)')
    ax.bar(tam, lon_nhat, width=0.83, color=mau, linewidth=0)
    ax.axhline(4, color='black', ls=(0, (5, 3)), lw=0.78)
    ax.text(87, 4.10, '4 LSB', ha='right', va='bottom', fontsize=10.5)
    xp, yp = goc[dinh], sai_so[dinh]
    ax.plot(xp, yp, marker='D', ms=4.4, mec='black', mfc='white', mew=0.9, zorder=5)
    muc = f'{yp:.3f}'.replace('.', ',')
    ma_dinh = f'{q[dinh]:,}'.replace(',', '.')
    ax.annotate(f'{muc} LSB tại q = {ma_dinh}', xy=(xp, yp), xytext=(xp-14, 3.56),
                ha='right', va='center', fontsize=10.5,
                arrowprops=dict(arrowstyle='-', lw=0.7, color='black', shrinkB=3.4))
axes[1].set_xlabel('Góc θ (°)')
luu(fig, 'CORDIC_Sai_so')
