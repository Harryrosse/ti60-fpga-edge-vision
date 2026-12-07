`timescale 1ns/1ps
module tb_canny;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,enable=1,vs=1,de=0;reg [11:0] x=0,y=0,rx=0,ry=0;
 reg [10:0] mag=0;
 wire edge_o,busy,ready;wire [15:0] frames,passes;
 edge_canny_link #(.WIDTH(16),.HEIGHT(8),.X0(0),.Y0(0)) dut(
  clk,rst,enable,vs,de,x,y,mag,11'd100,rx,ry,edge_o,busy,ready,frames,passes);
 integer classes[0:127],gold[0:127],i,j,k,a,b,changed,total,cycles;
 initial begin
   for(i=0;i<128;i=i+1) begin classes[i]=0;gold[i]=0;end
   // Winding path with multiple scan-direction changes. Strong endpoint lies
   // late in raster order. Separate weak pixels must remain disconnected.
   for(i=1;i<15;i=i+1) begin classes[16+i]=1;classes[48+i]=1;classes[80+i]=1;end
   classes[2*16+14]=1;classes[4*16+1]=1;classes[5*16+14]=2;
   classes[7*16+7]=1;classes[7*16+8]=1;
   for(i=0;i<128;i=i+1) if(classes[i]==2) gold[i]=1;
   changed=1;
   while(changed) begin
     changed=0;
     for(i=0;i<128;i=i+1) if(classes[i]!=0&&!gold[i]) begin
       for(a=-1;a<=1;a=a+1) for(b=-1;b<=1;b=b+1) begin
         j=(i/16+a)*16+i%16+b;
         if(i/16+a>=0&&i/16+a<8&&i%16+b>=0&&i%16+b<16)
           if(gold[j]) begin gold[i]=1;changed=1;end
       end
     end
   end
   repeat(4) @(negedge clk);rst=0;
   repeat(4) @(negedge clk);vs=0;
   repeat(4) @(negedge clk);vs=1;
   for(i=0;i<128;i=i+1) begin
     de=1;x=i%16;y=i/16;mag=(classes[i]==2)?120:(classes[i]==1)?60:0;
     @(negedge clk);
   end
   de=0;cycles=0;
   while(dut.state!=12&&cycles<20000) begin @(negedge clk);cycles=cycles+1;end
   if(cycles>=20000) $fatal(1,"Canny convergence timeout state=%d cap=%d idx=%d passes=%d",dut.state,dut.cap_idx,dut.idx,passes);
   vs=0;repeat(4) @(negedge clk);vs=1;
   if(!ready||frames!=1||passes<2) $fatal(1,"Canny publish/pass failure");
   total=0;
   for(i=0;i<128;i=i+1) begin
     rx=i%16;ry=i/16;repeat(3) @(negedge clk);
     if(edge_o!==1'(gold[i])) $fatal(1,"Hysteresis pixel %d class=%d got=%b expected=%d",i,classes[i],edge_o,gold[i]);
     total=total+edge_o;
   end
   $display("PASS Canny: 128 pixels against independent 8-neighbor flood-fill, %0d connected pixels, %0d passes, %0d cycles",total,passes,cycles);
   // Capture a second, empty frame. The first published image must stay
   // intact through capture, linking and copying into the back buffer.
   enable=1;vs=0;repeat(4) @(negedge clk);vs=1;
   for(i=0;i<128;i=i+1) begin de=1;x=i%16;y=i/16;mag=0;@(negedge clk);end
   de=0;
   for(i=0;i<128;i=i+1) begin
     rx=i%16;ry=i/16;repeat(3) @(negedge clk);
     if(edge_o!==1'(gold[i])) $fatal(1,"Front buffer changed during rebuild at pixel %d",i);
   end
   cycles=0;
   while(dut.state!=12&&cycles<20000) begin @(negedge clk);cycles=cycles+1;end
   if(cycles>=20000) $fatal(1,"Second frame timeout");
   vs=0;repeat(4) @(negedge clk);vs=1;
   if(frames!=2) $fatal(1,"Second frame was not published");
   for(i=0;i<128;i=i+1) begin
     rx=i%16;ry=i/16;repeat(3) @(negedge clk);
     if(edge_o!==0) $fatal(1,"Old Canny edge leaked into empty frame at pixel %d",i);
   end
   $display("PASS Canny double buffer: old image stable while rebuilding; empty second frame published without stale edges");$finish;
 end
 initial begin #1000000;$fatal(1,"Timeout");end
endmodule
