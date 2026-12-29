"""Đối chiếu từng bit và tính sai số trên toàn miền Q2.14."""
import argparse
import csv
import math
from pathlib import Path

SCALE = 1 << 14
ITER = range(16)
GAIN = math.prod(math.sqrt(1 + 4.0**(-i)) for i in ITER)
ANGLES = [round(math.atan(2.0**(-i)) * 65536) for i in ITER]


def model(q, peaks):
    """Mô phỏng đường dữ liệu Q2.16, kiểm tra tràn sau từng vòng."""
    x, y, z = round(65536 / GAIN), 0, 4 * q
    for i, a in enumerate(ANGLES):
        d = 1 if z >= 0 else -1
        x, y, z = x - d * (y >> i), y + d * (x >> i), z - d * a
        for j, value in enumerate((x, y, z)):
            peaks[j] = max(peaks[j], abs(value))
            if not -131072 <= value < 131072:
                raise ValueError(f"Tràn 18 bit tại q={q}, i={i}, giá trị={value}")
    return (x + 2) // 4, (y + 2) // 4


def read_rtl(path):
    rtl = {}
    peaks = [0, 0, 0]
    with path.open(encoding="utf-8-sig", newline="") as src:
        for row in csv.DictReader(src):
            q = int(row["q"])
            if q != len(rtl) - 25736 or q > 25736:
                raise ValueError(f"Mã góc sai thứ tự hoặc ngoài miền tại q={q}")
            pair = int(row["cos"]), int(row["sin"])
            expected = model(q, peaks)
            if expected != pair:
                raise ValueError(f"q={q}, RTL={pair}, mô hình={expected}")
            rtl[q] = pair
    if len(rtl) != 51473:
        raise ValueError(f"Chỉ có {len(rtl)} mã góc")
    print("BIT EXACT PASS", len(rtl), "peak |x,y,z| after rotations", peaks)
    return rtl


def report(label, rows):
    print(label, len(rows))
    for i, name in enumerate(("cos", "sin"), start=1):
        errors = [(abs(row[i]), row[0]) for row in rows]
        peak, where = max(errors)
        rms = math.sqrt(math.fsum(e * e for e, _ in errors) / len(rows))
        print(f"{name} max={peak:.10f} rms={rms:.10f} peak_LSB={peak*SCALE:.5f} "
              f"rms_LSB={rms*SCALE:.5f} at={where:g}")
        if peak > 4 / SCALE:
            raise ValueError(f"Sai số {name} vượt 4 LSB tại {where}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", nargs="?", type=Path, default=Path(__file__).with_name("rtl.csv"))
    rtl = read_rtl(parser.parse_args().csv)
    report("CORE input q", [
        (q, c / SCALE - math.cos(q / SCALE), s / SCALE - math.sin(q / SCALE))
        for q, (c, s) in rtl.items()
    ])

    # Phép quét này dùng double của Python. Số đo trực tiếp trên kit nằm trong uart.txt.
    rows = []
    for n in range(-1800, 1801):
        deg = n / 10
        a = math.radians(deg)
        b, sign = a, 1
        if a > math.pi / 2:
            b, sign = math.pi - a, -1
        elif a < -math.pi / 2:
            b, sign = -math.pi - a, -1
        c, s = rtl[round(b * SCALE)]
        rows.append((deg, sign * c / SCALE - math.cos(a), s / SCALE - math.sin(a)))
    report("FOLDED deg, Python double", rows)


if __name__ == "__main__":
    main()
