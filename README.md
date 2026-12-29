# IP tính sin và cos bằng thuật toán CORDIC trên FPGA

## Tổng quan

`cordic_ip` tính đồng thời $\sin(\theta)$ và $\cos(\theta)$ bằng thuật toán CORDIC ở chế độ xoay (rotation mode). Góc vào tính theo radian. Đầu vào và hai đầu ra dùng số dấu phẩy cố định 16 bit có dấu `Q2.14`. Miền góc $[-\pi/2, +\pi/2]$ tương ứng với miền mã nguyên `[-25736, +25736]`.

Lõi được mô tả bằng Verilog, chỉ dùng phép dịch bit và cộng/trừ nên không cần DSP48E1. Trên kit Digilent Arty A7-35T (`xc7a35ticsg324-1L`), IP chạy ở 100 MHz và nhận lệnh từ MicroBlaze v11.0 qua AXI4-Lite.

Báo cáo đầy đủ: [BaoCao.pdf](BaoCao.pdf).

## Kiến trúc

![Block Design của hệ thống trên Arty A7-35T](docs/01_Block_Design.png)

*MicroBlaze truy cập BRAM cục bộ 128 KB và điều khiển các ngoại vi qua AXI Interconnect.*

| Khối | Chức năng |
|---|---|
| [`cordic_core`](rtl/cordic_core.v) | Chốt góc, thực hiện các phép quay và làm tròn hai tọa độ. |
| [`cordic_ip_v1_0_S00_AXI`](rtl/cordic_ip_v1_0_S00_AXI.v) | Nhận địa chỉ và dữ liệu ghi độc lập, giải mã thanh ghi và giữ phản hồi đến khi bên nhận sẵn sàng. |
| [`cordic_ip_v1_0`](rtl/cordic_ip_v1_0.v) | Đưa giao tiếp `S00_AXI`, clock và reset ra Block Design. |

- Lõi thực hiện 16 vòng lặp trong 16 chu kỳ, tương ứng 160 ns ở 100 MHz.
- Ba thanh ghi `x`, `y`, `z` dùng 18 bit có dấu `Q2.16`. Giá trị đầu `x_0 = 39797` bù hệ số khuếch đại của 16 phép quay.
- Sau vòng cuối, lõi cộng 2 vào mỗi mã tọa độ rồi lấy các bit `[17:2]` để làm tròn về `Q2.14`.

Địa chỉ cơ sở của `cordic_ip_0` là `0x44A00000`. Vùng địa chỉ rộng 4 KB, kết thúc tại `0x44A00FFF`.

| Độ lệch | Thanh ghi | Truy cập | Chức năng |
|---|---|---|---|
| `0x00` | `CTRL` | Ghi, đọc trả về 0 | Bit 0 `START`, bit 1 `SOFT_RST`. Reset được ưu tiên. |
| `0x04` | `STATUS` | Đọc | Bit 0 `DONE`, bit 1 `BUSY`. |
| `0x08` | `ANGLE` | Đọc/ghi | Mã góc Q2.14 ở các bit `[15:0]`. |
| `0x0C` | `COS_OUT` | Đọc | Mã cos Q2.14 mở rộng dấu lên 32 bit. |
| `0x10` | `SIN_OUT` | Đọc | Mã sin Q2.14 mở rộng dấu lên 32 bit. |

`WSTRB` chọn từng byte cần ghi. Trong vùng 4 KB của IP, truy cập ngoài năm địa chỉ trên hoặc ghi vào thanh ghi chỉ đọc đều nhận `SLVERR`. Lõi bỏ qua `START` khi `BUSY = 1` và giữ `DONE = 1` đến lệnh hợp lệ tiếp theo hoặc reset.

## Thử nghiệm trên kit

### Bài toán

MicroBlaze quét 3.601 góc từ −180° đến 180° với bước 0,1°. Phần mềm quy đổi góc về $[-\pi/2, +\pi/2]$ trước khi ghi vào IP. Với góc nằm ngoài miền này, phần mềm giữ nguyên sin và đổi dấu cos khi đọc kết quả.

Chương trình so sánh thời gian tính một cặp (sin, cos) bằng `cordic_ip` với thời gian gọi `sinf()` và `cosf()` của `libm` trên cùng MicroBlaze. Bộ xử lý không có FPU và dùng tùy chọn `-mxl-soft-mul`.

### Phương pháp đo

Ứng dụng bare-metal chạy ở cấu hình Debug (`-O0 -g3`). Sau một lượt chạy thử mỗi phương pháp, `axi_timer_0` đo 7 lượt, mỗi lượt 128 cặp. Chương trình đảo thứ tự hai phương pháp sau mỗi lượt, trừ 61 tick chi phí đọc bộ đếm cho cả lượt rồi lấy trung vị.

Thời gian HW+AXI gồm quy đổi góc, ghi `ANGLE`, phát `START`, thăm dò trạng thái (polling) đến khi `DONE = 1` và `BUSY = 0`, đọc hai kết quả qua AXI4-Lite và chuyển về `float`. Thời gian truyền UART không tính vào kết quả đo.

### Kết quả

| Phương pháp | Trung vị cho 128 cặp | Tick/cặp | Tăng tốc |
|---|---:|---:|---:|
| `libm` | 4.101.010 tick | 32.039 | 1,00× |
| HW+AXI | 582.618 tick | 4.552 | **7,039×** |

![Giá trị cos và sin theo góc vào](docs/CORDIC_Sin_Cos.png)

*Hai đầu ra Q2.14 khi quét 51.473 mã góc trong mô phỏng RTL.*

![Sai số tuyệt đối của cos và sin theo góc](docs/CORDIC_Sai_so.png)

*Sai số lớn nhất trong từng khoảng 1° của phép quét RTL. Đường nét đứt ứng với 4 LSB.*

![Dạng sóng CORDIC ở góc 30 độ](docs/02_CORDIC_30_do.png)

*Lõi nhận mã 8579 tại 1045 ns và trả về mã cos 14190, mã sin 8192 tại 1205 ns.*

![Bản tin UART trên Vitis Serial Terminal](docs/05_UART_Ket_qua.png)

*Bản tin UART gồm 15 góc đặc trưng, sai số trên 3.601 góc và thời gian tính 128 cặp.*

### Video

[Chạy thử nghiệm trên kit Arty A7-35T (MP4, 5,94 MB)](docs/arty-a7-35t.mp4)
<video controls src="docs/arty-a7-35t.mp4" title="Title"></video>


https://github.com/user-attachments/assets/91f10f2b-0056-4571-bc93-94c14aa2915f


## Kiểm chứng và tài nguyên

| Hạng mục | Kết quả |
|---|---|
| Mô phỏng RTL | [`CORE PASS 9/9`](sim/cordic_core.log), [`AXI PASS starts=3 resets=1`](sim/axi.log), [`SWEEP PASS 51473`](sim/sweep.log), [`BIT EXACT PASS 51473`](verification/metrics.log). |
| Sai số trên [51473 mã RTL](verification/rtl.csv) | Sai số cos lớn nhất 0,00019460 (3,188 LSB tại `q = 24231`). Sai số sin lớn nhất 0,00019016 (3,116 LSB tại `q = 1505`). RMS của cos và sin lần lượt là 0,00003970 và 0,00003986. [verification/metrics.log](verification/metrics.log) |
| Kiểm tra trên kit | COM8, 115200 baud, 8N1. Quét 3.601 góc từ −180° đến 180°, bước 0,1°. Sai số cos lớn nhất 0,00016266 tại 84,5°. Sai số sin lớn nhất 0,00016270 tại 174,5°. RMS lần lượt là 0,00004164 và 0,00004242. `ACCURACY PASS (4 LSB)`. [verification/uart.txt](verification/uart.txt) |
| `cordic_ip_0` | 191 LUT (0,92%), 159 FF, 74 Slice, 0 BRAM, 0 DSP48E1. [soc/utilization_placed_trich.rpt](soc/utilization_placed_trich.rpt) |
| `design_1_wrapper` | 2.234 LUT (10,74%), 1.997 FF (4,80%), 788 Slice, 32 BRAM (64,00%), 13 IOB. [Báo cáo tài nguyên](soc/utilization_placed_trich.rpt) |
| Định thời ở 100 MHz | WNS = +1,338 ns, WHS = +0,030 ns, WPWS = +3,000 ns. TNS = THS = 0,000 ns. Không có vi phạm trên 6.828 endpoints của mỗi phép kiểm tra setup và hold. [soc/timing_summary_routed_trich.rpt](soc/timing_summary_routed_trich.rpt) |

<details>
<summary>Tài nguyên và định thời trong Vivado</summary>

![Phân cấp tài nguyên của IP](docs/01_Utilization_IP.png)

*Tài nguyên của lõi CORDIC và giao tiếp AXI4-Lite nằm trên dòng `cordic_ip_0`.*

![Tài nguyên toàn hệ thống](docs/02_Utilization_He_thong.png)

*Vivado thống kê 1.997 Slice Registers, gồm 1.996 phần tử dùng làm FF và một phần tử dùng cho AND/OR.*

![Định thời sau định tuyến](docs/03_Timing_Summary.png)

*Độ dư nhỏ nhất của các kiểm tra setup, hold và độ rộng xung sau định tuyến.*

</details>

## Hạn chế

- Lõi tính trong 16 chu kỳ (160 ns). Phần lớn thời gian trong 4.552 tick/cặp nằm ngoài lõi, gồm quy đổi góc, truy cập thanh ghi AXI4-Lite và polling trên MicroBlaze. Các thao tác này làm giảm mức tăng tốc ở cấp hệ thống.
- Kiến trúc tuần tự dùng lại đường dữ liệu qua 16 vòng, chiếm 191 LUT và 0 DSP48E1. Lõi chưa hỗ trợ kiến trúc pipeline để nhận một mẫu mỗi chu kỳ.
- Hệ số tăng tốc đo ở cấu hình Debug (`-O0 -g3`) trên MicroBlaze không có FPU. Phần mềm vẫn phải quy đổi các góc ngoài $[-\pi/2, +\pi/2]$.

## Cấu trúc mã nguồn

```text
rtl/            Lõi CORDIC và giao tiếp AXI4-Lite
ip_repo/        IP Vivado đã đóng gói, driver và thiết kế mẫu
tb/             Testbench cho lõi, giao tiếp AXI4-Lite và phép quét góc
sim/            Script mô phỏng và nhật ký của ba testbench
soc/            Bitstream, XSA, ELF và báo cáo Vivado
sw/             Firmware bare-metal trên MicroBlaze
verification/   Mô hình Python, dữ liệu RTL, đồ thị và bản tin UART
docs/           Ảnh minh họa và video chạy kit
```

## Hướng dẫn sử dụng

Chạy các lệnh từ thư mục gốc của repository.

**Mô phỏng RTL** với Icarus Verilog, Bash và Python 3.8 trở lên.

```sh
bash sim/run.sh
```

Kết quả mới nằm trong `build/icarus/`. Mở `core.vcd` bằng GTKWave để xem dạng sóng. Với Vivado 2022.2, chạy `sim\xsim.bat` trong Vivado Command Prompt. Để xem dạng sóng AXI trong một phiên Vivado mới, nhập `set tb tb_axi` rồi `source sim/sim.tcl` trong Tcl Console.

**Kiểm chứng dữ liệu có sẵn** và vẽ lại hai đồ thị trong `docs/`. Lệnh đầu chỉ dùng thư viện chuẩn Python. Lệnh thứ hai cần NumPy và Matplotlib.

```sh
python3 verification/check.py
python3 verification/ve_do_thi.py
```

**Chạy trên kit** với Vivado và Vitis 2022.2.

1. Nối kit qua USB. Mở cổng UART tương ứng ở 115200 baud, 8N1.
2. Nạp [design_1_wrapper.bit](soc/design_1_wrapper.bit) bằng Vivado Hardware Manager.
3. Trong Vitis, chọn `microblaze_0` và nạp [cordic.elf](soc/cordic.elf) qua JTAG. Chạy chương trình và đối chiếu bản tin với [uart.txt](verification/uart.txt).

Để biên dịch lại firmware, tạo platform từ [design_1_wrapper.xsa](soc/design_1_wrapper.xsa), chọn miền standalone cho `microblaze_0` và đặt stdout là `axi_uartlite_0`. Tạo Empty Application, thêm [main.c](sw/main.c), liên kết `libm` (`-lm`) và chọn Debug.

Để tích hợp IP vào dự án khác, thêm `ip_repo/` vào IP Repository của Vivado. Khi sửa RTL, đồng bộ ba tệp trong `rtl/` với `ip_repo/cordic_ip_1_0/hdl/` trước khi đóng gói lại.
