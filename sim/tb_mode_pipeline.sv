`timescale 1ns/1ps
// Default transition logic in the actual processing chain. Uniform colored
// input makes endpoint colors and intermediate channel monotonicity independent
// of line-window position; changing the color proves the image stays live.
module tb_mode_pipeline;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=0,hs=0,de=0;
 reg [2:0] mode=4;
 reg [23:0] rgb=24'hc85014;
 wire vo,ho,deo,ready,busy;
 wire [23:0] out_rgb;
 edge_pipeline #(.WIDTH(64),.HEIGHT(64),.CANNY_WIDTH(32),.CANNY_HEIGHT(32),.CANNY_X0(16),.CANNY_Y0(16)) dut(
   clk,rst,vs,hs,de,rgb,11'd160,mode,1'b1,1'b0,1'b0,1'b1,1'b1,vo,ho,deo,out_rgb,ready,busy);
 integer h,v,f,frames=0,waiting_frames=0,checks=0,canny_done=0;
 reg saw_probe=0;
 reg [23:0] probe,previous;
 reg [3:0] probe_weight;
 reg [2:0] probe_to;
 reg probe_ready;
 always @(posedge clk) begin
   if(!rst&&dut.pd[1]&&dut.x1==48&&dut.y1==48) begin
     probe_weight=dut.transition_weight;probe_to=dut.display_to;probe_ready=ready;
     #1;probe=out_rgb;saw_probe=1;
   end
 end
 task automatic send_frame;
   begin
     saw_probe=0;
     for(v=0;v<72;v=v+1) begin
       for(h=0;h<80;h=h+1) begin
         vs=(v>=2);hs=(h>=2);de=(v>=4&&v<68&&h>=8&&h<72);
         @(negedge clk);
       end
     end
     de=0;repeat(80) @(negedge clk);frames=frames+1;
     if(!saw_probe||(^probe)===1'bx) $fatal(1,"Missing or unknown image pixel");
   end
 endtask
 task automatic expect_pixel(input [23:0] expected,input string reason);
   begin checks=checks+1;if(probe!==expected) $fatal(1,"%s: expected %h got %h",reason,expected,probe);end
 endtask
 initial begin
   repeat(4) @(negedge clk);rst=0;
   repeat(3) send_frame();expect_pixel(24'hc85014,"RGB endpoint");
   mode=5;previous=probe;
   for(f=1;f<=8;f=f+1) begin
     send_frame();checks=checks+1;
     if(probe_weight!=f||probe_to!=5) $fatal(1,"Fade did not advance one step per frame");
     if(probe[23:16]>previous[23:16]||probe[15:8]<previous[15:8]||probe[7:0]<previous[7:0])
       $fatal(1,"RGB->gray interpolation was not monotonic");
     if(f<8&&probe==24'h6d6d6d) $fatal(1,"Abrupt switch replaced the fade");
     previous=probe;
   end
   expect_pixel(24'h6d6d6d,"Gray endpoint (BT.601 rounded)");
   mode=4;repeat(8) send_frame();expect_pixel(24'hc85014,"Return to RGB");
   rgb=24'h1450c8;send_frame();expect_pixel(24'h1450c8,"Live source updates while mode remains unchanged");
   mode=3;
   // The probe lies outside Canny ROI, whose final background is black.
   // Before a valid result exists it must still show the live RGB image.
   f=0;
   while(f<24&&!canny_done) begin
     send_frame();
     if(probe_to!=3) begin
       waiting_frames=waiting_frames+1;expect_pixel(24'h1450c8,"Canny wait preserves previous view");
     end else if(!probe_ready) $fatal(1,"Transition entered Canny before result ready");
     if(probe_to==3&&probe_weight==8) canny_done=1;
     f=f+1;
   end
   if(waiting_frames<1||!canny_done) $fatal(1,"Canny readiness wait did not complete");
   expect_pixel(24'd0,"Completed Canny view outside ROI");
   mode=4;repeat(8) send_frame();expect_pixel(24'h1450c8,"Leaving Canny returns to live RGB");
   if(dut.analysis_canny) $fatal(1,"Canny processing not released after outgoing fade");
   $display("PASS mode_pipeline: %0d full 64x64 frames, %0d endpoint/transition checks; default 8-step RGB/gray fade, live image, Canny wait %0d frame(s), outgoing Canny retained then released",frames,checks,waiting_frames);
   $finish;
 end
 initial begin #10000000;$fatal(1,"Mode pipeline timeout");end
endmodule
