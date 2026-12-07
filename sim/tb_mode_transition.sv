`timescale 1ns/1ps
module tb_mode_transition;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=1,ready=0;
 reg [2:0] requested=4;
 wire [2:0] from_mode,to_mode;
 wire [3:0] weight;
 wire active;
 edge_mode_transition dut(clk,rst,vs,requested,ready,from_mode,to_mode,weight,active);
 integer phase,checks=0;
 task automatic frame;
   begin vs=1;repeat(3) @(negedge clk);vs=0;repeat(3) @(negedge clk);end
 endtask
 task automatic expect_state(input [2:0] a,b,input [3:0] w,input bit running);
   begin
     checks=checks+1;
     if({from_mode,to_mode,weight,active}!=={a,b,w,running})
       $fatal(1,"Unexpected transition: %0d -> %0d weight=%0d active=%0d",from_mode,to_mode,weight,active);
   end
 endtask
 initial begin
   repeat(3) @(negedge clk);rst=0;expect_state(4,4,8,0);
   requested=5;repeat(10) @(negedge clk);expect_state(4,4,8,0);
   for(phase=1;phase<=8;phase=phase+1) begin
     frame();expect_state((phase==8)?5:4,5,phase,phase!=8);
   end
   requested=3;repeat(3) begin frame();expect_state(5,5,8,0);end
   ready=1;frame();expect_state(5,3,1,1);
   for(phase=2;phase<=8;phase=phase+1) begin
     // Several requests while busy: consume the last one only after completion.
     if(phase==3) requested=1;
     if(phase==4) requested=2;
     frame();expect_state((phase==8)?3:5,3,phase,phase!=8);
   end
   frame();expect_state(3,2,1,1);
   for(phase=2;phase<=8;phase=phase+1) frame();
   expect_state(2,2,8,0);
   rst=1;requested=7;@(negedge clk);rst=0;expect_state(7,7,8,0);
   $display("PASS mode_transition: %0d state checks; 8 frame-aligned weights, no active-frame change, Canny readiness wait, latest request, reset",checks);
   $finish;
 end
endmodule
