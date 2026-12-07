`timescale 1ns/1ps
// Display-only temporal filter. Never feeds a held result back to the classifier.
// Two matching classifications acquire/change a label. Only one disagreement
// may retain an old label, and invalid/moving geometry clears it immediately.
module edge_shape_track(
 input clk,rst,update_i,geometry_ok,input [2:0] shape_i,
 input [11:0] xmin_i,xmax_i,ymin_i,ymax_i,
 output reg [2:0] shape,
 output reg [11:0] xmin,xmax,ymin,ymax
);
 reg [2:0] pending;
 reg disagreement;
 function [11:0] follow;
   input [11:0] current,target;
   reg [11:0] distance;
   begin
     distance=(current>=target)?current-target:target-current;
     // Ignore <=2px contour jitter. Larger motion follows halfway per frame;
     // a large correction snaps to the new target rather than trailing it.
     if(distance<=2) follow=current;
     else if(distance>=16) follow=target;
     else if(target>current) follow=current+((distance+1'b1)>>1);
     else follow=current-((distance+1'b1)>>1);
   end
 endfunction
 always @(posedge clk) begin
   if(rst) begin
     shape<=0;pending<=0;disagreement<=0;
     xmin<=0;xmax<=0;ymin<=0;ymax<=0;
   end else if(update_i) begin
     if(!geometry_ok) begin
       shape<=0;pending<=0;disagreement<=0;
       xmin<=0;xmax<=0;ymin<=0;ymax<=0;
     end else if(shape_i!=0&&shape_i==shape) begin
       pending<=0;disagreement<=0;
       xmin<=follow(xmin,xmin_i);xmax<=follow(xmax,xmax_i);
       ymin<=follow(ymin,ymin_i);ymax<=follow(ymax,ymax_i);
     end else if(shape_i!=0&&shape_i==pending) begin
       shape<=shape_i;pending<=0;disagreement<=0;
       xmin<=xmin_i;xmax<=xmax_i;ymin<=ymin_i;ymax<=ymax_i;
     end else begin
       pending<=shape_i;disagreement<=1;
       // Expire a stale label even if successive disagreements alternate
       // between UNKNOWN and several different class codes.
       if(disagreement) begin
         shape<=0;xmin<=0;xmax<=0;ymin<=0;ymax<=0;
       end
     end
   end
 end
endmodule
