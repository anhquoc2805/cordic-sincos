`timescale 1ns/1ps
module tb_sweep;
    reg clk=0,rst_n=0,start=0;
    reg signed [15:0] angle=0;
    wire busy,done;
    wire signed [15:0] co,si;
    integer q,f;
    always #5 clk=~clk;
    cordic_core dut(clk,rst_n,1'b0,start,angle,busy,done,co,si);
    initial begin
        f=$fopen("rtl.csv","w"); $fdisplay(f,"q,cos,sin");
        repeat(3) @(negedge clk);rst_n=1;
        for(q=-25736;q<=25736;q=q+1) begin
            angle=q;start=1;@(negedge clk);start=0;
            repeat(16) @(negedge clk);
            if({busy,done}!==2'b01) begin $display("SWEEP FAIL %d",q);$finish;end
            $fdisplay(f,"%0d,%0d,%0d",q,co,si);
        end
        $fclose(f); $display("SWEEP PASS 51473");$finish;
    end
endmodule
