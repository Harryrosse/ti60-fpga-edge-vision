`timescale 1ns/1ps
// Distinct per-word and last-lane markers catch prefetched RAM address/data
// misalignment. Include one-word images and a VS pulse during a longer copy.
module canny_copy_case #(parameter WORDS=1)(output reg done=0);
 localparam PIXELS=WORDS*16;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=1,de=0;
 reg [11:0] x=0,y=0;
 reg [10:0] magnitude=0;
 wire edge_o,busy,ready;
 wire [15:0] frames,passes;
 edge_canny_link #(.WIDTH(16),.HEIGHT(WORDS),.X0(0),.Y0(0)) dut(
   clk,rst,1'b1,vs,de,x,y,magnitude,11'd100,x,y,edge_o,busy,ready,frames,passes);
 integer i,cycles;
 function marker(input integer index);
   marker=(index%17==0)||(index==PIXELS-1);
 endfunction
 initial begin
   repeat(4) @(negedge clk);rst=0;repeat(4) @(negedge clk);
   vs=0;repeat(4) @(negedge clk);vs=1;
   for(i=0;i<PIXELS;i=i+1) begin
     de=1;x=i%16;y=i/16;magnitude=marker(i)?120:0;@(negedge clk);
   end
   de=0;cycles=0;
   while(dut.state!=12&&cycles<PIXELS*4) begin
     if(WORDS>8&&cycles==3) vs=0;
     if(WORDS>8&&cycles==6) vs=1;
     @(negedge clk);cycles=cycles+1;
     if(ready) $fatal(1,"Copy published prematurely words=%0d",WORDS);
   end
   if(cycles>WORDS+4||passes!=0) $fatal(1,"Copy throughput missed words=%0d cycles=%0d",WORDS,cycles);
   vs=0;repeat(4) @(negedge clk);vs=1;
   if(!ready||frames!=1) $fatal(1,"Copy not published words=%0d",WORDS);
   for(i=0;i<PIXELS;i=i+1) begin
     x=i%16;y=i/16;repeat(3) @(negedge clk);
     if(edge_o!==marker(i)) $fatal(1,"Copy marker mismatch words=%0d pixel=%0d",WORDS,i);
   end
   $display("CASE streamed copy: %0d words / %0d pixels / %0d processing-copy cycles",WORDS,PIXELS,cycles);
   done=1;
 end
endmodule
module tb_canny_copy;
 wire d1,d2,d3,d64;
 canny_copy_case #(.WORDS(1)) one_word(d1);
 canny_copy_case #(.WORDS(2)) two_words(d2);
 canny_copy_case #(.WORDS(3)) three_words(d3);
 canny_copy_case #(.WORDS(64)) many_words(d64);
 initial begin
   wait(d1&&d2&&d3&&d64);
   $display("PASS canny_copy: 1120 marker pixels across 1/2/3/64-word images; first/last word and lane, continuous read alignment, no early VS publication");
   $finish;
 end
 initial begin #200000;$fatal(1,"Streamed copy timeout");end
endmodule
