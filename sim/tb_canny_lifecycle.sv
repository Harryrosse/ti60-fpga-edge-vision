`timescale 1ns/1ps
module tb_canny_lifecycle;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,enable=1,vs=1,de=0;
 reg [11:0] x=0,y=0,rx=0,ry=0;
 reg [10:0] mag=0,threshold=100;
 wire edge_o,busy,ready;wire [15:0] frames,passes;
 edge_canny_link #(.WIDTH(16),.HEIGHT(8),.X0(0),.Y0(0)) dut(
   clk,rst,enable,vs,de,x,y,mag,threshold,rx,ry,edge_o,busy,ready,frames,passes);
 integer i,cycles;
 task ticks(input integer n);repeat(n) @(negedge clk);endtask
 task boundary;begin de=0;vs=0;ticks(4);vs=1;ticks(2);end endtask
 task pixels(input integer n,input integer value);
   integer j;
   begin
     for(j=0;j<n;j=j+1) begin de=1;x=j%16;y=j/16;mag=value;ticks(1);end
     de=0;
   end
 endtask
 task publish;
   begin
     cycles=0;
     while(dut.state!=12&&cycles<20000) begin ticks(1);cycles=cycles+1;end
     if(cycles==20000) $fatal(1,"Lifecycle convergence timeout");
     boundary;
     if(!ready) $fatal(1,"Full frame did not publish");
   end
 endtask
 initial begin
   ticks(4);rst=0;ticks(4);
   boundary;pixels(32,120);
   enable=0;ticks(4);
   if(busy||ready||dut.state!=0) $fatal(1,"Disabling Canny did not abort capture");
   enable=1;ticks(3);
   if(busy) $fatal(1,"Canny resumed in middle of a video frame");
   boundary;pixels(128,0);publish;
   for(i=0;i<128;i=i+1) begin
     rx=i%16;ry=i/16;ticks(3);
     if(edge_o!==0) $fatal(1,"Aborted frame leaked into new frame");
   end
   // Capture is restarted at VSYNC when an ROI was truncated.
   boundary;pixels(48,120);boundary;pixels(128,0);publish;
   for(i=0;i<128;i=i+1) begin
     rx=i%16;ry=i/16;ticks(3);
     if(edge_o!==0) $fatal(1,"Truncated frame was mixed with its successor");
   end
   // Changing a UI threshold during capture must not split the edge map.
   threshold=100;boundary;
   for(i=0;i<128;i=i+1) begin
     de=1;x=i%16;y=i/16;mag=120;if(i==64) threshold=200;ticks(1);
   end
   de=0;publish;
   for(i=0;i<128;i=i+1) begin
     rx=i%16;ry=i/16;ticks(3);
     if(edge_o!==1) $fatal(1,"Threshold changed within a captured Canny frame");
   end
   enable=0;ticks(4);
   if(ready||busy||edge_o) $fatal(1,"Disabled Canny still presents stale result");
   $display("PASS Canny lifecycle: mode exit/reentry, truncated-frame restart, per-frame threshold snapshot, stale output invalidation");
   $finish;
 end
 initial begin #1000000;$fatal(1,"Lifecycle timeout");end
endmodule
