`timescale 1ns/1ps
// AXI4-Lite 32 bit. Độ rộng địa chỉ tối thiểu 5 bit, mặc định cửa sổ 4 KiB.
module cordic_ip_v1_0_S00_AXI #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 12
) (
    input  wire S_AXI_ACLK,
    input  wire S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input  wire [2:0] S_AXI_AWPROT,
    input  wire S_AXI_AWVALID,
    output wire S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input  wire [3:0] S_AXI_WSTRB,
    input  wire S_AXI_WVALID,
    output wire S_AXI_WREADY,
    output reg  [1:0] S_AXI_BRESP,
    output reg  S_AXI_BVALID,
    input  wire S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input  wire [2:0] S_AXI_ARPROT,
    input  wire S_AXI_ARVALID,
    output wire S_AXI_ARREADY,
    output reg  [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output reg  [1:0] S_AXI_RRESP,
    output reg  S_AXI_RVALID,
    input  wire S_AXI_RREADY
);
    localparam [C_S_AXI_ADDR_WIDTH-1:0] CTRL=0, STATUS=4, ANGLE=8,
                                           COS_OUT=12, SIN_OUT=16;
    reg aw_full, w_full;
    reg [C_S_AXI_ADDR_WIDTH-1:0] addr_q;
    reg [31:0] data_q;
    reg [3:0] strb_q;
    reg signed [15:0] angle_q;
    wire signed [15:0] cos_q, sin_q;
    wire busy, done;

    // AW và W có thể đến ở hai chu kỳ khác nhau. Giữ một giao dịch mỗi hướng.
    assign S_AXI_AWREADY = !aw_full && !S_AXI_BVALID;
    assign S_AXI_WREADY  = !w_full  && !S_AXI_BVALID;
    assign S_AXI_ARREADY = !S_AXI_RVALID;
    wire commit = aw_full && w_full && !S_AXI_BVALID;
    wire ctrl_wr = commit && (addr_q == CTRL) && strb_q[0];
    wire soft_rst = ctrl_wr && data_q[1];
    wire start = ctrl_wr && data_q[0] && !data_q[1] && !busy;

    cordic_core u_core (
        .clk(S_AXI_ACLK), .rst_n(S_AXI_ARESETN), .soft_rst(soft_rst),
        .start(start), .angle(angle_q), .busy(busy), .done(done),
        .cos_out(cos_q), .sin_out(sin_q)
    );

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            aw_full <= 0; w_full <= 0; addr_q <= 0; data_q <= 0; strb_q <= 0;
            angle_q <= 0; S_AXI_BVALID <= 0; S_AXI_BRESP <= 0;
        end else begin
            if (S_AXI_AWVALID && S_AXI_AWREADY) begin
                aw_full <= 1; addr_q <= S_AXI_AWADDR;
            end
            if (S_AXI_WVALID && S_AXI_WREADY) begin
                w_full <= 1; data_q <= S_AXI_WDATA; strb_q <= S_AXI_WSTRB;
            end
            if (S_AXI_BVALID && S_AXI_BREADY) S_AXI_BVALID <= 0;
            if (commit) begin
                aw_full <= 0; w_full <= 0; S_AXI_BVALID <= 1;
                S_AXI_BRESP <= 2'b00;
                case (addr_q)
                    CTRL: if (soft_rst) angle_q <= 0;
                    ANGLE: begin
                        if (strb_q[0]) angle_q[7:0]  <= data_q[7:0];
                        if (strb_q[1]) angle_q[15:8] <= data_q[15:8];
                    end
                    default: S_AXI_BRESP <= 2'b10; // SLVERR nếu ghi RO hoặc sai địa chỉ
                endcase
            end
        end
    end
    // Chụp dữ liệu tại bắt tay AR. Giữ RDATA/RRESP đến khi master nhận.
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_RVALID <= 0; S_AXI_RDATA <= 0; S_AXI_RRESP <= 0;
        end else if (S_AXI_ARREADY && S_AXI_ARVALID) begin
            S_AXI_RVALID <= 1; S_AXI_RRESP <= 2'b00;
            case (S_AXI_ARADDR)
                CTRL:    S_AXI_RDATA <= 0; // hai bit lệnh tự xóa
                STATUS:  S_AXI_RDATA <= {30'b0,busy,done};
                ANGLE:   S_AXI_RDATA <= {16'b0,angle_q};
                COS_OUT: S_AXI_RDATA <= {{16{cos_q[15]}},cos_q};
                SIN_OUT: S_AXI_RDATA <= {{16{sin_q[15]}},sin_q};
                default: begin S_AXI_RDATA <= 0; S_AXI_RRESP <= 2'b10; end
            endcase
        end else if (S_AXI_RVALID && S_AXI_RREADY) S_AXI_RVALID <= 0;
    end
endmodule
