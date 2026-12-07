`timescale 1ns/1ps
// Two synchronous, read-before-write line RAMs. RAM contents are never reset;
// valid_o masks the first two rows/columns after every frame boundary.
module edge_window #(parameter WIDTH=1280, BITS=8)(
 input clk, rst, vs_i, hs_i, de_i, input [BITS-1:0] data_i,
 output reg vs_o, hs_o, de_o, valid_o,
 output reg [11:0] x_o,y_o,
 output reg [BITS-1:0] p00,p01,p02,p10,p11,p12,p20,p21,p22
);
 reg [BITS-1:0] line1[0:WIDTH-1],line2[0:WIDTH-1];
 reg [BITS-1:0] q1,q2,d;
 reg [11:0] x,y,xd,yd;
 reg vd,hd,dd,prev_de;
 always @(posedge clk) begin
   if(de_i) begin
     q1<=line1[x]; q2<=line2[x];
     line1[x]<=data_i; line2[x]<=line1[x];
   end
 end
 always @(posedge clk) begin
   if(rst) begin
     x<=0;y<=0;xd<=0;yd<=0; vd<=0;hd<=0;dd<=0;prev_de<=0;
     vs_o<=0;hs_o<=0;de_o<=0;valid_o<=0;x_o<=0;y_o<=0;d<=0;
     p00<=0;p01<=0;p02<=0;p10<=0;p11<=0;p12<=0;p20<=0;p21<=0;p22<=0;
   end else begin
     if(!vs_i) begin x<=0;y<=0; end
     else if(de_i) begin if(x==WIDTH-1) x<=0; else x<=x+1'b1; end
     else begin x<=0; if(prev_de) y<=y+1'b1; end
     prev_de<=de_i; xd<=x;yd<=y; vd<=vs_i;hd<=hs_i;dd<=de_i;d<=data_i;
     vs_o<=vd;hs_o<=hd;de_o<=dd;valid_o<=dd&&(xd>=2)&&(yd>=2);
     x_o<=xd;y_o<=yd;
     if(dd) begin
       if(xd==0) begin
         p00<=0;p01<=0;p02<=q2;p10<=0;p11<=0;p12<=q1;p20<=0;p21<=0;p22<=d;
       end else begin
         p00<=p01;p01<=p02;p02<=q2;
         p10<=p11;p11<=p12;p12<=q1;
         p20<=p21;p21<=p22;p22<=d;
       end
     end
   end
 end
endmodule
