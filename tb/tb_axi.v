`timescale 1ns/1ps
module tb_axi;
    reg clk=0,rst_n=0;
    reg [11:0] aw=0,ar=0;
    reg [31:0] wd=0;
    reg [3:0] st=0;
    reg av=0,wv=0,br=0,rv=0,rr=0;
    wire aok,wok,bv,rok,dv;
    wire [1:0] bp,rp;
    wire [31:0] rd;
    integer bad=0,starts=0,resets=0;
    cordic_ip_v1_0 dut(clk,rst_n,aw,3'b0,av,aok,wd,st,wv,wok,bp,bv,br,
                       ar,3'b0,rv,rok,rd,rp,dv,rr);
    always #5 clk=~clk;
    always @(posedge clk) begin
        if(dut.u_axi.start) starts=starts+1;
        if(dut.u_axi.soft_rst) resets=resets+1;
    end
    initial begin #50000; $display("AXI FAIL timeout"); $finish; end
    // Trễ độc lập kênh địa chỉ và dữ liệu. Cố tình giữ BREADY thấp.
    task wr;
        input [11:0] a; input [31:0] val; input [3:0] mask;
        input integer ad,dd; input [1:0] resp;
        begin
            fork
                begin repeat(ad) @(negedge clk); aw=a; av=1;
                    @(posedge clk); while(!aok) @(posedge clk); @(negedge clk); av=0; aw=0; end
                begin repeat(dd) @(negedge clk); wd=val; st=mask; wv=1;
                    @(posedge clk); while(!wok) @(posedge clk); @(negedge clk); wv=0; wd=0; st=0; end
            join
            while(!bv) @(negedge clk);
            repeat(2) begin
                if(bv!==1||bp!==resp||aok!==0||wok!==0) begin bad=bad+1; $display("FAIL B %h",a); end
                @(negedge clk);
            end
            br=1; @(negedge clk); br=0;
        end
    endtask
    task read_check;
        input [11:0] a; input [31:0] val; input [1:0] resp;
        begin
            ar=a;rv=1; @(posedge clk); while(!rok) @(posedge clk);
            @(negedge clk); rv=0; ar=0;
            repeat(3) begin
                if(dv!==1||rd!==val||rp!==resp||rok!==0) begin
                    bad=bad+1; $display("FAIL R %h expected=%h got=%h resp=%h",a,val,rd,rp);
                end
                @(negedge clk);
            end
            rr=1; @(negedge clk); rr=0;
        end
    endtask
    initial begin
        repeat(3) @(negedge clk);rst_n=1;
        read_check(4,0,0);
        wr(8,16'h1234,15,0,3,0); wr(8,16'h00bc,1,3,0,0); read_check(8,16'h12bc,0);
        wr(8,16'hcd00,2,0,0,0); read_check(8,16'hcdbc,0);
        wr(0,1,2,0,0,0); read_check(4,0,0);
        wr(8,-25736,15,2,0,0); wr(0,1,15,0,2,0); read_check(4,2,0);
        wr(0,1,15,0,0,0); // START khi đang bận
        wr(8,8579,15,0,0,0); // góc mới không được làm đổi phép cũ
        repeat(10) @(negedge clk);
        read_check(4,1,0); read_check(12,0,0); read_check(16,32'hffffc000,0);
        read_check(0,0,0); wr(0,1,15,0,0,0); read_check(4,2,0);
        repeat(17) @(negedge clk); read_check(12,14190,0); read_check(16,8192,0);
        wr(0,1,15,0,0,0); wr(0,3,15,0,0,0); // hủy giữa chừng
        read_check(4,0,0); read_check(8,0,0); read_check(12,0,0);read_check(16,0,0);
        wr(4,1,15,0,0,2);wr(12,7,15,0,0,2);wr(16,7,15,0,0,2);
        wr(12'h024,1,15,0,0,2);read_check(12'h020,0,2); read_check(9,0,2);
        if(starts!=3||resets!=1) bad=bad+1;
        if(bad==0) $display("AXI PASS starts=%0d resets=%0d",starts,resets);
        else $display("AXI FAIL errors=%0d",bad);
        $finish;
    end
endmodule
