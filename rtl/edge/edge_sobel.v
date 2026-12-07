`timescale 1ns/1ps
module edge_sobel(
 input clk,rst,vs_i,hs_i,de_i,valid_i,
 input [31:0] p00,p01,p02,p10,p11,p12,p20,p21,p22,
 output reg vs_o,hs_o,de_o, output reg [44:0] data_o
);
 reg [9:0] left_sum,right_sum,top_sum,bottom_sum;
 reg [31:0] color0,color1;
 reg [2:0] vs,hs,de,valid;
 reg signed [10:0] gx,gy;
 wire [10:0] ax=gx[10]?-gx:gx,ay=gy[10]?-gy:gy;
 wire [18:0] ay256={ay,8'b0},ax256={ax,8'b0};
 wire [18:0] ax106=ax*19'd106,ay106=ay*19'd106;
 wire [1:0] direction=(ay256<=ax106)?2'd0:(ay106>=ax256)?2'd2:
                         ((gx[10]==gy[10])?2'd1:2'd3);
 always @(posedge clk) begin
   if(rst) begin
     left_sum<=0;right_sum<=0;top_sum<=0;bottom_sum<=0;gx<=0;gy<=0;
     vs<=0;hs<=0;de<=0;valid<=0;color0<=0;color1<=0;
     vs_o<=0;hs_o<=0;de_o<=0;data_o<=0;
   end else begin
     left_sum<={2'b0,p00[7:0]}+{1'b0,p10[7:0],1'b0}+{2'b0,p20[7:0]};
     right_sum<={2'b0,p02[7:0]}+{1'b0,p12[7:0],1'b0}+{2'b0,p22[7:0]};
     top_sum<={2'b0,p00[7:0]}+{1'b0,p01[7:0],1'b0}+{2'b0,p02[7:0]};
     bottom_sum<={2'b0,p20[7:0]}+{1'b0,p21[7:0],1'b0}+{2'b0,p22[7:0]};
     gx<=$signed({1'b0,right_sum})-$signed({1'b0,left_sum});
     gy<=$signed({1'b0,bottom_sum})-$signed({1'b0,top_sum});
     color0<=p11;color1<=color0;
     vs<={vs[1:0],vs_i};hs<={hs[1:0],hs_i};de<={de[1:0],de_i};valid<={valid[1:0],valid_i};
     vs_o<=vs[1];hs_o<=hs[1];de_o<=de[1];
     data_o<=valid[1]?{color1,direction,ax+ay}:45'b0;
   end
 end
endmodule
