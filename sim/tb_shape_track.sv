`timescale 1ns/1ps
module tb_shape_track;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,update_i=0,geometry_ok=0;
 reg [2:0] input_shape=0;
 reg [11:0] ix0=40,ix1=140,iy0=50,iy1=150;
 wire [2:0] shape;
 wire [11:0] x0,x1,y0,y1;
 edge_shape_track dut(clk,rst,update_i,geometry_ok,input_shape,ix0,ix1,iy0,iy1,shape,x0,x1,y0,y1);
 integer checks=0,offset,jitter_changes=0,direct_changes=0,previous_input=0,report_file;
 reg [11:0] previous_output;
 task automatic publish(input bit geometry,input [2:0] code,input integer shift);
   begin
     @(negedge clk);update_i=1;geometry_ok=geometry;input_shape=code;
     ix0=40+shift;ix1=140+shift;iy0=50+shift;iy1=150+shift;
     @(negedge clk);update_i=0;
   end
 endtask
 task automatic expect_shape(input [2:0] code,input string reason);
   begin
     checks=checks+1;
     if(shape!==code) $fatal(1,"%s: wanted %0d got %0d",reason,code,shape);
   end
 endtask
 initial begin
   repeat(3) @(negedge clk);rst=0;
   publish(1,1,0);expect_shape(0,"one-frame false positive not published");
   publish(1,1,0);expect_shape(1,"two confirmations acquire circle");
   publish(1,0,0);expect_shape(1,"one uncertain classification held");
   publish(1,1,0);expect_shape(1,"valid next frame recovers without blink");
   publish(1,2,0);expect_shape(1,"single wrong class does not switch");
   publish(1,1,0);expect_shape(1,"correct class cancels proposed switch");
   publish(1,2,0);expect_shape(1,"new class pending");
   publish(1,2,0);expect_shape(2,"two confirmations change to rectangle");
   previous_output=x0;
   for(offset=0;offset<6;offset=offset+1) begin
     case(offset)
       0:publish(1,2,1);1:publish(1,2,-1);2:publish(1,2,2);
       3:publish(1,2,-2);4:publish(1,2,1);5:publish(1,2,0);
     endcase
     if(ix0!=previous_input) direct_changes=direct_changes+1;
     if(x0!=previous_output) jitter_changes=jitter_changes+1;
     previous_input=ix0;previous_output=x0;
     if(x0!=40||x1!=140||y0!=50||y1!=150) $fatal(1,"Small contour jitter moved box");
     expect_shape(2,"jitter preserves rectangle label");
   end
   if(jitter_changes!=0||direct_changes!=6) $fatal(1,"Jitter comparison failed");
   publish(1,2,8);
   if(x0!=44||x1!=144||y0!=54||y1!=154) $fatal(1,"Half-step box following failed");
   publish(1,2,32);
   if(x0!=72||x1!=172) $fatal(1,"Large correction must snap to target");
   publish(0,2,32);expect_shape(0,"moving or invalid geometry clears immediately");
   if({x0,x1,y0,y1}!==48'd0) $fatal(1,"Invalid geometry left a stale box");
   publish(1,3,0);publish(1,3,0);expect_shape(3,"reacquire square");
   publish(1,0,0);expect_shape(3,"first unknown held");
   publish(1,0,0);expect_shape(0,"second unknown expires old label");
   publish(1,4,0);publish(1,4,0);expect_shape(4,"acquire triangle");
   publish(1,1,0);expect_shape(4,"first disagreement held");
   publish(1,5,0);expect_shape(0,"alternating wrong classes cannot hold old label indefinitely");
   publish(1,5,0);expect_shape(5,"second star confirmation acquires star");
   @(negedge clk);input_shape=1;ix0=200;repeat(8) @(negedge clk);
   expect_shape(5,"no changes between result strobes");
   if(x0!=40) $fatal(1,"Box changed between frame results");
   rst=1;@(negedge clk);rst=0;expect_shape(0,"reset/config invalidation clears held result");
   report_file=$fopen("reports/visual_stability_comparison.json","w");
   $fwrite(report_file,"{\n  \"synthetic_test_not_hardware\": true,\n  \"jitter_frame_count\": 6,\n  \"direct_box_changes\": %0d,\n  \"filtered_box_changes\": %0d,\n  \"max_uncertain_hold_frames\": 1,\n  \"consecutive_classifications_required\": 2\n}\n",direct_changes,jitter_changes);
   $fclose(report_file);
   $display("PASS shape_track: %0d temporal checks; jitter 6 direct box changes -> 0 filtered; confirmation, single miss, expiry, class changes, motion, strobe gating and reset",checks);
   $finish;
 end
endmodule
