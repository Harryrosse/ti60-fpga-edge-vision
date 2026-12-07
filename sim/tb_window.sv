`timescale 1ns/1ps
module tb_window;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=0,hs=1,de=0;reg [7:0] data_i=0;
 wire vo,ho,do_,valid;wire [11:0] x,y;
 wire [7:0] p[0:8];
 edge_window #(.WIDTH(16),.BITS(8)) dut(clk,rst,vs,hs,de,data_i,vo,ho,do_,valid,x,y,p[0],p[1],p[2],p[3],p[4],p[5],p[6],p[7],p[8]);
 integer frame,row,col,i,j,n=0,pixels=0;
 always @(posedge clk) begin
   #1;
   if(!rst&&do_) begin
     pixels=pixels+1;
     if(valid) begin
       for(i=0;i<3;i=i+1) for(j=0;j<3;j=j+1)
         if(p[i*3+j]!==8'((y-2+i)*16+x-2+j+frame*7))
           $fatal(1,"Window mismatch frame=%0d x=%0d y=%0d tap=%0d got=%0d",frame,x,y,i*3+j,p[i*3+j]);
       n=n+1;
     end
     if(valid!==(x>=2&&y>=2)) $fatal(1,"Invalid boundary mask");
   end
 end
 initial begin
   repeat(3) @(negedge clk);rst=0;
   for(frame=0;frame<3;frame=frame+1) begin
     vs=0;de=0;repeat(5) @(negedge clk);vs=1;
     for(row=0;row<8;row=row+1) begin
       for(col=0;col<16;col=col+1) begin de=1;data_i=8'(row*16+col+frame*7);@(negedge clk);end
       de=0;repeat(5) @(negedge clk);
     end
     de=0;repeat(5) @(negedge clk);
   end
   if(n!=252||pixels!=384) $fatal(1,"Wrong counts n=%d pixels=%d",n,pixels);
   $display("PASS window: 3 frames / 384 pixels / 252 complete 3x3 windows; no cross-frame RAM leakage");$finish;
 end
endmodule
