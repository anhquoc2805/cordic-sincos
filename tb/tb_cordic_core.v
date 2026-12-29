`timescale 1ns/1ps
module tb_cordic_core;
    reg clk=0, rst_n=0, soft_rst=0, start=0;
    reg signed [15:0] angle=0;
    wire busy, done;
    wire signed [15:0] co, si;
    integer failed=0, passed=0;
    localparam real PI=3.14159265358979323846, SCALE=16384.0, LIMIT=4.0/16384.0;
    cordic_core dut(clk,rst_n,soft_rst,start,angle,busy,done,co,si);
    always #5 clk=~clk;
    function real mag;
        input real u;
        begin mag=(u<0.0)?-u:u; end
    endfunction
    task check_angle;
        input integer deg;
        integer q,n;
        real a,c,s,ec,es;
        reg bad;
        begin
            a=deg*PI/180.0;
            q=$rtoi(a*SCALE+((deg<0)?-0.5:0.5));
            @(negedge clk); angle=q; start=1;
            @(negedge clk); start=0; bad=({busy,done}!==2'b10);
            // Kiểm tra đủ 16 cạnh, kể cả khi DONE không lên.
            for(n=1;n<=16;n=n+1) begin
                @(negedge clk);
                if ({busy,done} !== ((n==16)?2'b01:2'b10)) bad=1;
            end
            if ((^co===1'bx)||(^si===1'bx)) bad=1;
            c=$itor($signed(co))/SCALE; s=$itor($signed(si))/SCALE;
            ec=mag(c-$cos(a)); es=mag(s-$sin(a));
            $display("deg=%0d q=%0d cos=%0.8f sin=%0.8f abs_cos=%0.9f abs_sin=%0.9f",deg,q,c,s,ec,es);
            repeat(2) @(negedge clk);
            if(bad || done!==1 || ec>LIMIT || es>LIMIT) begin
                $display("FAIL %0d",deg); failed=failed+1;
            end else begin $display("PASS %0d",deg); passed=passed+1; end
        end
    endtask
    initial begin
`ifdef DUMP
        $dumpfile("core.vcd"); $dumpvars(0,tb_cordic_core);
`endif
        repeat(3) @(negedge clk); rst_n=1;
        check_angle(-90); check_angle(-60); check_angle(-45); check_angle(-30);
        check_angle(0); check_angle(30); check_angle(45); check_angle(60); check_angle(90);
        if(failed==0) $display("CORE PASS %0d/9",passed);
        else $display("CORE FAIL count=%0d",failed);
        $finish;
    end
endmodule
