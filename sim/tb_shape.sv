`timescale 1ns/1ps
module tb_shape;
 `include "sim/shape_cases.svh"
 reg clk=0;always #5 clk=~clk;
 reg rst=1,vs=1,de=0;
 reg [11:0] x=0,y=0;
 reg [7:0] gray=240;
 reg edge_i=0;
 wire [2:0] shape;
 wire [11:0] xmin,xmax,ymin,ymax;
 wire result_valid,geometry_ok;
 reg [1:0] fixture[0:SHAPE_PIXELS-1];
 edge_shape #(.X0(0),.Y0(0),.WIDTH(SHAPE_WIDTH),.HEIGHT(SHAPE_HEIGHT)) dut(
   clk,rst,vs,de,x,y,gray,edge_i,shape,xmin,xmax,ymin,ymax,result_valid,geometry_ok);
 integer scene,f,px,py,frames=0,failures=0,checks=0;
 reg [2:0] expected;

 task automatic load_fixture(input integer index);
   begin
     $readmemh($sformatf("sim/shape_%s.mem",shape_case_name(index)),fixture);
   end
 endtask

 task automatic send_frame;
   begin
     vs=1;
     for(py=0;py<SHAPE_HEIGHT;py=py+1) begin
       for(px=0;px<SHAPE_WIDTH;px=px+1) begin
         x=px;y=py;de=1;
         gray=fixture[py*SHAPE_WIDTH+px][0]?0:240;
         edge_i=fixture[py*SHAPE_WIDTH+px][1];
         @(negedge clk);
       end
       de=0;edge_i=0;repeat(5) @(negedge clk);
     end
     // Drain every feature pipeline before VS falls and permit the frame
     // classifier to commit before checking its result.
     de=0;edge_i=0;repeat(12) @(negedge clk);
     vs=0;repeat(16) @(negedge clk);frames=frames+1;
   end
 endtask

 task automatic check_result(input [2:0] want,input string context_name);
   begin
     checks=checks+1;
     if(shape!==want) begin
       failures=failures+1;
       $display("FAIL shape %s expected=%0d actual=%0d bbox=(%0d,%0d)-(%0d,%0d)",
                context_name,want,shape,xmin,ymin,xmax,ymax);
     end
   end
 endtask

 initial begin
   repeat(3) @(negedge clk);rst=0;
   for(scene=0;scene<SHAPE_CASES;scene=scene+1) begin
     load_fixture(scene);expected=shape_case_expected(scene);
     for(f=0;f<3;f=f+1) begin
       send_frame();
       if(scene==0&&f==0) check_result(3'd0,"first frame after reset");
       if(f>=1) check_result(expected,$sformatf("%s frame%0d",shape_case_name(scene),f));
       vs=1;repeat(3) @(negedge clk);
     end
     $display("CASE shape %s expected=%0d actual=%0d",shape_case_name(scene),expected,shape);
   end

   load_fixture(SHAPE_MOVE_START);
   repeat(3) send_frame();
   check_result(3'd3,"movement baseline acquired");
   load_fixture(SHAPE_MOVE_SHIFTED);
   send_frame();check_result(3'd0,"first displaced frame invalidates old label");
   send_frame();check_result(3'd3,"second displaced frame reacquires square");

   if(failures) $fatal(1,"Shape contour failures=%0d checks=%0d frames=%0d",failures,checks,frames);
   $display("PASS shape contours: %0d independent geometric fixtures, %0d checks, %0d frames; filled/outlined circle/rectangle/square, 8 triangle orientations, upright regular star, unsupported contours, motion invalidation and reacquisition",SHAPE_CASES,checks,frames);
   $finish;
 end
 initial begin #300000000;$fatal(1,"Shape timeout");end
endmodule
