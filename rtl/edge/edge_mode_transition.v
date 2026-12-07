`timescale 1ns/1ps
// Eight frame-aligned interpolation steps, without a second frame buffer.
// The latest request is consumed when the current transition has finished.
// Entering Canny waits for a valid result while the previous view stays live.
module edge_mode_transition #(parameter ENABLE=1)(
 input clk,rst,vs_i,input [2:0] requested,input canny_ready,
 output [2:0] from_mode,to_mode,output [3:0] weight,output active
);
 generate if(ENABLE==0) begin: BYPASS
   assign from_mode=requested;assign to_mode=requested;
   assign weight=8;assign active=0;
 end else begin: SMOOTH
   reg vs_d;
   reg [2:0] previous,current;
   reg [3:0] phase;
   reg changing;
   assign from_mode=previous;assign to_mode=current;
   assign weight=phase;assign active=changing;
   always @(posedge clk) begin
     if(rst) begin
       vs_d<=vs_i;previous<=requested;current<=requested;phase<=8;changing<=0;
     end else begin
       vs_d<=vs_i;
       if(vs_d&&!vs_i) begin
         if(changing) begin
           if(phase==7) begin phase<=8;previous<=current;changing<=0;end
           else phase<=phase+1'b1;
         end else if(requested!=current&&(requested!=3||canny_ready)) begin
           previous<=current;current<=requested;phase<=1;changing<=1;
         end
       end
     end
   end
 end endgenerate
endmodule
