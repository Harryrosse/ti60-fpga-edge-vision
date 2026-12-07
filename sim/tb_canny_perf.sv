`timescale 1ns/1ps
module tb_canny_perf;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,enable=1,vs=1,de=0;reg [11:0] x=0,y=0;
 wire edge_o,busy,ready;wire [15:0] frames,passes;
 edge_canny_link #(.X0(0),.Y0(0)) dut(clk,rst,enable,vs,de,x,y,11'd0,11'd160,x,y,edge_o,busy,ready,frames,passes);
 integer i,cycles;
 initial begin
   repeat(4) @(negedge clk);rst=0;
   repeat(4) @(negedge clk);
   vs=0;repeat(4) @(negedge clk);vs=1;
   for(i=0;i<640*480;i=i+1) begin de=1;x=i%640;y=i/640;@(negedge clk);end
   de=0;cycles=0;
   while(dut.state!=12&&cycles<150000) begin @(negedge clk);cycles=cycles+1;end
   if(cycles>20000||passes!=0) $fatal(1,"Canny streamed seed/weak-free fast path missed: %0d cycles",cycles);
   vs=0;repeat(4) @(negedge clk);vs=1;
   if(!ready||frames!=1||dut.state!=1) $fatal(1,"Published result did not immediately arm next full frame");
   for(i=0;i<19200;i=i+1)
     if((dut.front?dut.out1[i]:dut.out0[i])!==16'd0) $fatal(1,"Full-resolution blank image contains an edge");
   $display("PASS Canny performance: full 640x480 blank ROI, %0d processing/copy cycles versus 57600 previous released processing/copy cycles; all 307200 output pixels zero; next capture armed at publication",cycles);
   $finish;
 end
 initial begin #6000000;$fatal(1,"Canny performance timeout");end
endmodule
