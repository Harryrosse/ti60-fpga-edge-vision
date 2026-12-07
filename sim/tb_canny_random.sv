`timescale 1ns/1ps
module tb_canny_random;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=1,de=0;reg [11:0] x=0,y=0;reg [10:0] mag=0;
 wire edge_o,busy,ready;wire [15:0] frames,passes;
 edge_canny_link #(.WIDTH(32),.HEIGHT(16),.X0(0),.Y0(0)) dut(
   clk,rst,1'b1,vs,de,x,y,mag,11'd100,x,y,edge_o,busy,ready,frames,passes);
 integer classes[0:511],gold[0:511],queue[0:511];
 integer f,i,a,b,j,head,tail,p,xx,yy,cycles,total=0,seed=136773;
 task boundary;begin de=0;vs=0;repeat(4) @(negedge clk);vs=1;repeat(2) @(negedge clk);end endtask
 initial begin
   i=$urandom(seed);
   repeat(4) @(negedge clk);rst=0;repeat(4) @(negedge clk);
   for(f=0;f<24;f=f+1) begin
     head=0;tail=0;
     for(i=0;i<512;i=i+1) begin
       case(f%6)
         0:classes[i]=0;
         1:classes[i]=2;
         2:classes[i]=1;
         3:classes[i]=(i%32<16)?0:((i==511)?2:1);
         4:classes[i]=($urandom_range(0,99)<80)?0:$urandom_range(1,2);
         5:classes[i]=($urandom_range(0,99)<90)?1:$urandom_range(0,2);
       endcase
       gold[i]=(classes[i]==2);
       if(gold[i]) begin queue[tail]=i;tail=tail+1;end
     end
     // Queue flood fill differs from the RTL's alternating scan schedule.
     while(head<tail) begin
       p=queue[head];head=head+1;
       for(a=-1;a<=1;a=a+1) for(b=-1;b<=1;b=b+1) begin
         xx=p%32+b;yy=p/32+a;j=yy*32+xx;
         if(xx>=0&&xx<32&&yy>=0&&yy<16)
           if(classes[j]!=0&&!gold[j]) begin gold[j]=1;queue[tail]=j;tail=tail+1;end
       end
     end
     boundary;
     for(i=0;i<512;i=i+1) begin
       de=1;x=i%32;y=i/32;mag=(classes[i]==2)?120:(classes[i]==1)?60:0;
       @(negedge clk);
     end
     de=0;cycles=0;
     while(dut.state!=12&&cycles<200000) begin @(negedge clk);cycles=cycles+1;end
     if(cycles==200000) $fatal(1,"Random Canny timeout frame %0d",f);
     boundary;
     if(frames!=f+1||!ready) $fatal(1,"Random Canny publication mismatch");
     for(i=0;i<512;i=i+1) begin
       if((dut.front?dut.out1[i/16][i%16]:dut.out0[i/16][i%16])!==1'(gold[i]))
         $fatal(1,"Word-skip Canny differs from independent BFS frame %0d pixel %0d",f,i);
       total=total+1;
     end
   end
   $display("PASS randomized Canny: 24 frames / %0d pixels against queue BFS; blank, strong, isolated weak, word/row boundaries, sparse and dense random maps",total);
   $finish;
 end
 initial begin #20000000;$fatal(1,"Random Canny test timeout");end
endmodule
