`timescale 1ns/1ps
module tb_control;
 reg clk=0;always #5 clk=~clk;
 reg rst=1;reg [1:0] keys=3;reg rx=1,vs=1;
 wire [10:0] threshold;wire [2:0] mode;wire med,freeze,test_pattern,tx;
 integer i;
 edge_control #(.CLK_HZ(1000),.BAUD(100),.DEBOUNCE(3),.LONG_TICKS(30)) dut(
   clk,rst,keys,rx,vs,threshold,mode,med,freeze,test_pattern,tx);
 task ticks(input integer n); repeat(n) @(negedge clk);endtask
 task commit; begin vs=0;ticks(2);vs=1;ticks(2);end endtask
 task send(input [7:0] b);
   integer j;
   begin rx=0;ticks(10);for(j=0;j<8;j=j+1) begin rx=b[j];ticks(10);end rx=1;ticks(15);end
 endtask
 initial begin
   ticks(3);rst=0;ticks(3);
   // Contact bounce must produce only one increment on stable release.
   keys[0]=0;ticks(1);keys[0]=1;ticks(1);keys[0]=0;ticks(12);keys[0]=1;ticks(8);
   if(threshold!=160) $fatal(1,"Control changed outside vertical blank");
   commit;if(threshold!=168) $fatal(1,"Debounced short press");
   keys[1]=0;ticks(12);keys[1]=1;ticks(8);commit;
   if(threshold!=160) $fatal(1,"Threshold decrement");
   keys[0]=0;ticks(60);keys[0]=1;ticks(8);commit;
   if(mode!=1||threshold!=160) $fatal(1,"Long press repeats or triggers short action");
   keys[1]=0;ticks(60);keys[1]=1;ticks(8);commit;
   if(!freeze) $fatal(1,"Freeze long press");
   send("3");send("m");send("t");commit;
   if(mode!=3||med!=0||test_pattern!=1) $fatal(1,"UART command parsing");
   send("r");commit;
   if(mode!=0||threshold!=160||!med||freeze||test_pattern) $fatal(1,"Defaults restore");
   for(i=0;i<130;i=i+1) send("+");commit;
   if(threshold!=1023) $fatal(1,"Upper threshold saturation");
   for(i=0;i<140;i=i+1) begin
     send("-");commit;
     if(threshold<8) $fatal(1,"Threshold below minimum after decreasing from 1023");
   end
   if(threshold!=8) $fatal(1,"Lower threshold saturation");
   send("r");commit;
   send("7");commit;
   if(mode!=7) $fatal(1,"Shape recognition UART mode");
   keys[0]=0;ticks(60);keys[0]=1;ticks(8);commit;
   if(mode!=0) $fatal(1,"Long-press wrap from mode seven");
   send("r");commit;
   $display("PASS controls: bounce, short/long keys, no repeat, frame-boundary commit, 8N1 UART commands, saturation 8..1023");$finish;
 end
endmodule
