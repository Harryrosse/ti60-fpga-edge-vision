`timescale 1ns/1ps
// Nine registered odd/even compare-exchange phases, 36 comparators total.
// Sustains one window per cycle; no serial software-like sort loop.
module edge_median(
 input clk,rst,enable_i,vs_i,hs_i,de_i,valid_i,
 input [31:0] p00,p01,p02,p10,p11,p12,p20,p21,p22,
 output vs_o,hs_o,de_o,output [31:0] data_o
);
 wire [7:0] s[0:9][0:8];
 assign s[0][0]=p00[7:0]; assign s[0][1]=p01[7:0]; assign s[0][2]=p02[7:0];
 assign s[0][3]=p10[7:0]; assign s[0][4]=p11[7:0]; assign s[0][5]=p12[7:0];
 assign s[0][6]=p20[7:0]; assign s[0][7]=p21[7:0]; assign s[0][8]=p22[7:0];
 reg [31:0] original[0:8];
 reg [8:0] vs,hs,de,valid,en;
 integer k;
 always @(posedge clk) begin
   if(rst) begin vs<=0;hs<=0;de<=0;valid<=0;en<=0;
     for(k=0;k<9;k=k+1) original[k]<=0;
   end else begin
     vs<={vs[7:0],vs_i};hs<={hs[7:0],hs_i};de<={de[7:0],de_i};
     valid<={valid[7:0],valid_i};en<={en[7:0],enable_i};
     original[0]<=p11;for(k=1;k<9;k=k+1) original[k]<=original[k-1];
   end
 end
 genvar phase,j;
 generate for(phase=0;phase<9;phase=phase+1) begin: PHASE
   for(j=0;j<9;j=j+1) begin: ELEM
     reg [7:0] value;
     if((j%2)==(phase%2) && j<8) begin
       always @(posedge clk) value<=(s[phase][j]<s[phase][j+1])?s[phase][j]:s[phase][j+1];
     end else if((j%2)!=(phase%2) && j>0) begin
       always @(posedge clk) value<=(s[phase][j-1]>s[phase][j])?s[phase][j-1]:s[phase][j];
     end else begin
       always @(posedge clk) value<=s[phase][j];
     end
     assign s[phase+1][j]=value;
   end
 end endgenerate
 assign vs_o=vs[8];assign hs_o=hs[8];assign de_o=de[8];
 assign data_o=valid[8]?{original[8][31:8],en[8]?s[9][4]:original[8][7:0]}:32'b0;
endmodule
