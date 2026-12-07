`timescale 1ns/1ps
module tb_canny_pipeline;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=0,hs=0,de=0;reg [23:0] rgb=0;
 wire vo,ho,deo,ready,busy;wire [23:0] out_rgb;
 edge_pipeline #(.WIDTH(64),.HEIGHT(48),.CANNY_WIDTH(64),.CANNY_HEIGHT(32),.CANNY_X0(0),.CANNY_Y0(8)) dut(
   clk,rst,vs,hs,de,rgb,11'd240,3'd3,1'b1,1'b0,1'b0,1'b1,1'b1,vo,ho,deo,out_rgb,ready,busy);
 reg [23:0] source[0:3071];reg [10:0] gold_nms[0:3071];reg gold_edge[0:2047];
 integer f,h,v,i,checks=0,edges=0,seeds=0,published_passes=0;
 reg saw_ready=0;
 reg done=0;
 always @(posedge clk) begin
   #1;
   if(!rst&&ready&&!saw_ready) begin
     saw_ready=1;published_passes=dut.canny.passes;
   end
   if(!rst&&dut.nd) begin
     if(dut.nx>=64||dut.ny>=48) $fatal(1,"Canny raster coordinates invalid");
     if(dut.nms!==gold_nms[dut.ny*64+dut.nx])
       $fatal(1,"NMS mismatch at (%0d,%0d): got %0d expected %0d",dut.nx,dut.ny,dut.nms,gold_nms[dut.ny*64+dut.nx]);
     checks=checks+1;
   end
 end
 initial begin
   $readmemh("sim/reference_rgb.hex",source);
   $readmemh("sim/reference_nms.hex",gold_nms);
   $readmemh("sim/reference_edges.hex",gold_edge);
   repeat(4) @(negedge clk);rst=0;
   for(f=0;f<80&&!done;f=f+1) begin
     for(v=0;v<54;v=v+1) begin
       for(h=0;h<80;h=h+1) begin
         vs=(v>=2);hs=(h>=2);de=(v>=3&&v<51&&h>=4&&h<68);
         rgb=de?source[(v-3)*64+h-4]:24'd0;
         @(negedge clk);
       end
     end
     if(ready) done=1;
   end
   de=0;vs=1;
   if(!done) $fatal(1,"Integrated Canny did not converge within 80 video frames");
   for(i=0;i<2048;i=i+1) begin
     if((dut.canny.front?dut.canny.out1[i/16][i%16]:dut.canny.out0[i/16][i%16])!==gold_edge[i])
       $fatal(1,"Integrated Canny flood-fill mismatch at pixel %0d",i);
     edges=edges+gold_edge[i];
     if(gold_nms[(i/64+8)*64+i%64]>=240) seeds=seeds+1;
   end
   if(edges<40||checks<3072) $fatal(1,"Insufficient independent reference coverage");
   if(published_passes<2||edges<=seeds) $fatal(1,"Integration case did not exercise weak-edge promotion");
   $display("PASS integrated Canny: %0d NMS pixels and all 2048 output pixels against independent Python RGB/median/Gaussian/Sobel/NMS/flood-fill reference; %0d edges, %0d weak promotions, %0d published passes",checks,edges,edges-seeds,published_passes);
   $finish;
 end
 initial begin #4000000;$fatal(1,"Integrated Canny timeout");end
endmodule
