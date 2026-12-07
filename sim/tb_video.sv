`timescale 1ns/1ps
// Full 1650x750 raster, including horizontal/vertical blanking. Tests the
// actual competition processing pipeline; no Efinix IP is mocked here.
module tb_video;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=0,hs=0,de=0;reg [23:0] rgb=0;
 reg [2:0] mode=2;
 wire vo,ho,deo;wire [23:0] out_rgb;wire ready,busy;
 // Pixel-exact endpoint regression; default smooth switching is exercised by
 // tb_mode_pipeline with the actual processing chain and frame timing.
 edge_pipeline #(.SMOOTH_SWITCH(0)) dut(clk,rst,vs,hs,de,rgb,11'd160,mode,1'b1,1'b0,1'b1,1'b1,1'b1,vo,ho,deo,out_rgb,ready,busy);
 integer f,h,v,count=0,lines=0,line_pixels=0,previous_count=0,checks=0;
 integer ox=0,oy=0,fileout,shape_file,red_count=0,green_count=0,caption_count=0,roi_count=0;
 reg last_de=0,last_vs=0;
 always @(posedge clk) begin
   #1;
   if(!rst) begin
     if(deo) begin
       if((^out_rgb)===1'bx) $fatal(1,"Unknown active RGB at (%0d,%0d)",ox,oy);
       line_pixels=line_pixels+1;count=count+1;
       if(f==2) begin
         $fwrite(fileout,"%c%c%c",out_rgb[23:16],out_rgb[15:8],out_rgb[7:0]);
         if(out_rgb==24'hff0000) red_count=red_count+1;
       end
       if(f==3) begin
         $fwrite(shape_file,"%c%c%c",out_rgb[23:16],out_rgb[15:8],out_rgb[7:0]);
         if(out_rgb==24'h20ff20) green_count=green_count+1;
         if(out_rgb==24'h2080ff) roi_count=roi_count+1;
         if(ox>=16&&ox<176&&oy>=44&&oy<76&&out_rgb==24'hffff60) caption_count=caption_count+1;
       end
       ox=ox+1;
     end
     if(last_de&&!deo) begin
       if(line_pixels!=1280) $fatal(1,"Output line length %0d",line_pixels);
       lines=lines+1;line_pixels=0;ox=0;oy=oy+1;
     end
     if(last_vs&&!vo) begin
       if(count!=0) begin
         if(count!=1280*720||lines!=720) $fatal(1,"Frame size count=%0d lines=%0d",count,lines);
         checks=checks+1;
       end
       count=0;lines=0;oy=0;
     end
     last_de=deo;last_vs=vo;
   end
 end
 initial begin
   fileout=$fopen("sim/preview_overlay.ppm","wb");$fwrite(fileout,"P6\n1280 720\n255\n");
   shape_file=$fopen("sim/preview_shape.ppm","wb");$fwrite(shape_file,"P6\n1280 720\n255\n");
   repeat(4) @(negedge clk);rst=0;
   for(f=0;f<4;f=f+1) begin
     mode=(f==0)?0:(f==3)?7:2;
     for(v=0;v<750;v=v+1) begin
       for(h=0;h<1650;h=h+1) begin
         // Active low VS/HS matches the supplied board example.
         vs=(v>=5);hs=(h>=40);de=(v>=25&&v<745&&h>=260&&h<1540);
         rgb=24'he0e0e0;@(negedge clk);
       end
     end
   end
   de=0;vs=0;repeat(100) @(negedge clk);
   if(checks!=4||red_count<500||green_count<500||caption_count<100||roi_count<1000||dut.shape!=2)
     $fatal(1,"Video checks=%d red=%d green=%d caption=%d ROI=%d shape=%d",checks,red_count,green_count,caption_count,roi_count,dut.shape);
   $fclose(fileout);
   $fclose(shape_file);
   $display("PASS video: 4 full 1280x720 frames / 1650x750 raster, split/overlay/shape modes, no unknown RGB, red overlay, green RECT box, blue ROI, %0d Chinese-caption pixels; preview_overlay.ppm and preview_shape.ppm",caption_count);$finish;
 end
 initial begin #80000000;$fatal(1,"Video timeout");end
endmodule
