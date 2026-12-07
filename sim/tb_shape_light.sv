`timescale 1ns/1ps
// The fixture supplies only foreground pixels; the actual RGB->median->Sobel
// pipeline creates all edge evidence used by the contour classifier.
module tb_shape_light;
 `include "sim/shape_cases.svh"
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=0,hs=0,de=0;
 reg [23:0] rgb=0;
 reg [10:0] threshold=160;
 reg median_en=1,test_pattern=0;
 wire vo,ho,deo,ready,busy;
 wire [23:0] out_rgb;
 reg [1:0] fixture[0:SHAPE_PIXELS-1];
 edge_pipeline #(.WIDTH(SHAPE_WIDTH),.HEIGHT(SHAPE_HEIGHT),
   .CANNY_WIDTH(SHAPE_WIDTH),.CANNY_HEIGHT(SHAPE_HEIGHT),.CANNY_X0(0),.CANNY_Y0(0)) dut(
   clk,rst,vs,hs,de,rgb,threshold,3'd7,median_en,1'b0,test_pattern,1'b1,1'b1,
   vo,ho,deo,out_rgb,ready,busy);
 integer scene,index,f,h,v,px,py,bg,fg,value,failures=0,checks=0;
 reg [2:0] expected;
 reg object_pixel;
 reg [50:0] previous_result=0;
 reg allowed_change;
 always @(posedge clk) begin
   allowed_change=rst||dut.shape_reset||dut.candidate_update;
   if(!rst&&dut.candidate_update&&dut.pv[1]) $fatal(1,"Recognition result published outside vertical blank");
   #1;
   if(!rst&&!allowed_change&&previous_result!=={dut.shape,dut.xmin,dut.xmax,dut.ymin,dut.ymax})
     $fatal(1,"Display result changed between frame updates");
   previous_result={dut.shape,dut.xmin,dut.xmax,dut.ymin,dut.ymax};
 end
 initial begin
   repeat(4) @(negedge clk);rst=0;
   for(scene=0;scene<SHAPE_LIGHT_CASES;scene=scene+1) begin
     index=shape_light_case(scene);expected=shape_case_expected(index);
     bg=shape_light_background(scene);fg=shape_light_foreground(scene);
     $readmemh($sformatf("sim/shape_%s.mem",shape_case_name(index)),fixture);
     for(f=0;f<3;f=f+1) begin
       for(v=0;v<248;v=v+1) begin
         for(h=0;h<360;h=h+1) begin
           vs=(v>=2);hs=(h>=2);de=(v>=4&&v<244&&h>=8&&h<328);
           px=h-8;py=v-4;object_pixel=0;
           if(de) object_pixel=fixture[py*SHAPE_WIDTH+px][0];
           value=object_pixel?fg:bg;rgb={8'(value),8'(value),8'(value)};
           @(negedge clk);
         end
       end
     end
     // Falling VS publishes the final completed frame after the delayed
     // windows, Sobel, and contour features have drained.
     vs=0;de=0;repeat(80) @(negedge clk);checks=checks+1;
     if(dut.shape!==expected) begin
       failures=failures+1;
       $display("FAIL shape light %s bg=%0d fg=%0d expected=%0d actual=%0d bbox=(%0d,%0d)-(%0d,%0d)",
                shape_case_name(index),bg,fg,expected,dut.shape,dut.xmin,dut.ymin,dut.xmax,dut.ymax);
     end
     $display("CASE shape light %s bg=%0d fg=%0d expected=%0d actual=%0d",shape_case_name(index),bg,fg,expected,dut.shape);
     // Each change starts from an actually acquired, nonzero result. It must
     // invalidate both the raw contour reference and the display filter.
     if(scene<3) begin
       if(dut.shape==0) $fatal(1,"Configuration test needs an acquired label");
       if(scene==0) threshold=168;
       if(scene==1) median_en=0;
       if(scene==2) test_pattern=1;
       repeat(4) @(negedge clk);
       if(dut.shape!=0||dut.detector.reference_valid) $fatal(1,"Configuration change retained stale recognition");
       threshold=160;median_en=1;test_pattern=0;repeat(4) @(negedge clk);
     end
     vs=1;repeat(10) @(negedge clk);
   end
   if(failures) $fatal(1,"Integrated shape failures=%0d checks=%0d",failures,checks);
   $display("PASS shape lighting: %0d real RGB/median/Sobel fixture cases; varied light levels, filled/outlined circle/rectangle/square/triangle/star, diamond/pentagon/black rejected; frame-only result updates; threshold/median/source invalidation; no injected edge evidence",checks);
   $finish;
 end
 initial begin #120000000;$fatal(1,"Integrated shape timeout");end
endmodule
