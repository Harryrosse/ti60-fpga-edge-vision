`timescale 1ns/1ps
module tb_reset;
 reg a=0,b=0,c=0,run_c=1,locked=0;
 always #5 a=~a;
 always #7 b=~b;
 always #11 if(run_c) c=~c;
 wire ra,rb,rc;
 edge_reset_sync sa(a,locked,ra),sb(b,locked,rb),sc(c,locked,rc);
 integer ca=0,cb=0,cc=0,checks=0;
 always @(negedge locked) begin ca=0;cb=0;cc=0;end
 always @(posedge a) begin
   if(locked) ca=ca+1;
   #1;if(ra!==(locked&&ca>=2)) $fatal(1,"System reset release was not two local edges");
   checks=checks+1;
 end
 always @(posedge b) begin
   if(locked) cb=cb+1;
   #1;if(rb!==(locked&&cb>=2)) $fatal(1,"Pixel reset release was not two local edges");
 end
 always @(posedge c) begin
   if(locked) cc=cc+1;
   #1;if(rc!==(locked&&cc>=2)) $fatal(1,"Camera reset release was not two local edges");
 end
 initial begin
   #23;locked=1;
   #100;
   if(!ra||!rb||!rc) $fatal(1,"Initial local resets failed to release");
   run_c=0;
   #32;locked=0;
   #1;if(ra||rb||rc) $fatal(1,"PLL loss did not assert all resets asynchronously");
   #2;locked=1;
   #60;if(!ra||!rb||rc) $fatal(1,"Stopped camera clock released reset");
   run_c=1;
   repeat(4) @(negedge c);
   if(!rc) $fatal(1,"Camera reset did not release after clock resumed");
   #3;locked=0;#1;if(ra||rb||rc) $fatal(1,"Repeated lock loss failed");
   #4;locked=1;repeat(6) @(negedge a);
   $display("PASS reset: %0d system edges, three unrelated clocks, two-edge release, asynchronous lock-loss assertion and stopped-camera restart",checks);
   $finish;
 end
 initial begin #10000;$fatal(1,"Reset timeout");end
endmodule
