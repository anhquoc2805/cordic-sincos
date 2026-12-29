`timescale 1ns/1ps
// CORDIC quay tròn. Góc tính bằng radian, chỉ nhận |angle| <= 25736.
// Hai bit lẻ bảo vệ: Q2.14 ở biên, Q2.16 trong ba thanh ghi 18 bit.
module cordic_core (
    input wire clk, input wire rst_n, input wire soft_rst, input wire start,
    input wire signed [15:0] angle,
    output reg busy, output reg done,
    output reg signed [15:0] cos_out, output reg signed [15:0] sin_out
);
    reg signed [17:0] x, y, z;
    reg [3:0] iter;
    // Làm tròn trực tiếp từ atan thật, không dịch bảng Q2.14 đã làm tròn.
    function signed [17:0] atan_q16;
        input [3:0] i;
        begin
            case (i)
                0:  atan_q16 = 18'sd51472;
                1:  atan_q16 = 18'sd30386;
                2:  atan_q16 = 18'sd16055;
                3:  atan_q16 = 18'sd8150;
                4:  atan_q16 = 18'sd4091;
                5:  atan_q16 = 18'sd2047;
                6:  atan_q16 = 18'sd1024;
                7:  atan_q16 = 18'sd512;
                8:  atan_q16 = 18'sd256;
                9:  atan_q16 = 18'sd128;
                10: atan_q16 = 18'sd64;
                11: atan_q16 = 18'sd32;
                12: atan_q16 = 18'sd16;
                13: atan_q16 = 18'sd8;
                14: atan_q16 = 18'sd4;
                15: atan_q16 = 18'sd2;
                default: atan_q16 = 18'sd0;
            endcase
        end
    endfunction
    wire signed [17:0] dx = y >>> iter;
    wire signed [17:0] dy = x >>> iter;
    wire signed [17:0] da = atan_q16(iter);
    wire signed [17:0] xn = z[17] ? x + dx : x - dx;
    wire signed [17:0] yn = z[17] ? y - dy : y + dy;
    wire signed [17:0] zn = z[17] ? z + da : z - da;
    // Làm tròn gần nhất, nếu đúng nửa bước thì chọn phía dương.
    wire signed [17:0] xr = xn + 18'sd2;
    wire signed [17:0] yr = yn + 18'sd2;
    always @(posedge clk) begin
        if (!rst_n || soft_rst) begin
            x <= 0; y <= 0; z <= 0; iter <= 0;
            cos_out <= 0; sin_out <= 0; busy <= 0; done <= 0;
        end else if (busy) begin
            // RUN: bỏ qua start mới. Cả ba phép tính dùng trạng thái cũ.
            x <= xn; y <= yn; z <= zn;
            if (iter == 4'd15) begin
                cos_out <= xr[17:2]; sin_out <= yr[17:2];
                busy <= 0; done <= 1;
            end else iter <= iter + 1'b1;
        end else if (start) begin
            // IDLE: nạp 1/K16 và chốt góc. DONE giữ đến lệnh hợp lệ tiếp.
            x <= 18'sd39797; y <= 0; z <= {angle,2'b00};
            iter <= 0; busy <= 1; done <= 0;
        end
    end
endmodule
