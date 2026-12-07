`timescale 1ns/1ps
// Single-contour geometric classifier. First frame acquires the Sobel edge
// bounds; the next frame measures border/corner/radial/quadrant evidence.
// Filled and outlined circles, rectangles, squares, triangles and upright stars on
// a clean background. No connected-component or general object recognition.
module edge_shape #(parameter X0=320,Y0=120,WIDTH=640,HEIGHT=480)(
 input clk,rst,vs_i,de_i,input [11:0] x_i,y_i,
 input [7:0] gray,input edge_i,
 output reg [2:0] shape,
 output reg [11:0] xmin,xmax,ymin,ymax,
 output reg result_valid,geometry_ok
);
 reg [11:0] minx,maxx,miny,maxy,bw,bh;
 reg [19:0] raw_edges;
 reg vs_d;
 reg [1:0] calc;
 reg reference_valid;
 reg [11:0] ref_minx,ref_maxx,ref_miny,ref_maxy,ref_w,ref_h;
 reg [12:0] center_x2,center_y2,diameter;
 reg [25:0] radius2;
 reg [19:0] total,border,corner,radial;
 reg [19:0] sides[0:3],quadrants[0:3];
 reg signed [13:0] dx2,dy2;
 reg [27:0] dx_sq,dy_sq;
 reg [28:0] distance2;
 reg [2:0] edge_valid;
 reg [8:0] features0,features1,features2;
 reg signed [13:0] xr,yr;
 reg signed [25:0] norm_u,norm_v;
 reg [25:0] ref_area;
 reg [28:0] radial_min,radial_max;
 reg [2:0] tri_features[0:7];
 reg [19:0] tri_fit[0:7],tri_sides[0:23];
 reg [4:0] star_features;
 reg star_left;
 reg [19:0] star_fit,star_segments[0:9];
 reg [3:0] side_core_features;
 reg [19:0] side_core[0:3],star_core;
 reg star_core_feature;
 reg [2:0] tri_core_features[0:7];
 integer i,j,k;
 wire in_roi=de_i&&(x_i>X0+8)&&(x_i<X0+WIDTH-8)&&
                        (y_i>Y0+8)&&(y_i<Y0+HEIGHT-8);
 wire contour_pixel=in_roi&&edge_i;
 wire [11:0] bx=(ref_w>>4)+2,by=(ref_h>>4)+2;
 wire [11:0] cx=(ref_w>>3),cy=(ref_h>>3);
 wire left_side=(x_i<=ref_minx+bx),right_side=(x_i+bx>=ref_maxx);
 wire top_side=(y_i<=ref_miny+by),bottom_side=(y_i+by>=ref_maxy);
 wire is_corner=((x_i<=ref_minx+cx)||(x_i+cx>=ref_maxx))&&
                ((y_i<=ref_miny+cy)||(y_i+cy>=ref_maxy));
 wire x_left=({x_i,1'b0}<center_x2),y_top=({y_i,1'b0}<center_y2);
 wire [11:0] tolerance=(((ref_w<ref_h)?ref_w:ref_h)>>5)+3;
 function [11:0] difference;
   input [11:0] a,b;
   begin difference=(a>=b)?a-b:b-a;end
 endfunction
 wire stable_bounds=reference_valid&&difference(minx,ref_minx)<=tolerance&&
     difference(maxx,ref_maxx)<=tolerance&&difference(miny,ref_miny)<=tolerance&&
     difference(maxy,ref_maxy)<=tolerance;
 wire valid_bounds=(raw_edges>=40)&&(bw>=24)&&(bh>=24)&&
                   (bw<=WIDTH-32)&&(bh<=HEIGHT-32);
 wire all_sides=(sides[0]>=4)&&(sides[1]>=4)&&(sides[2]>=4)&&(sides[3]>=4);
 wire all_side_cores=(side_core[0]>=4)&&(side_core[1]>=4)&&
                     (side_core[2]>=4)&&(side_core[3]>=4);
 wire all_quadrants=(quadrants[0]>=(total>>3))&&(quadrants[1]>=(total>>3))&&
                    (quadrants[2]>=(total>>3))&&(quadrants[3]>=(total>>3));
 wire circle_aspect=(bw*16'd8>=bh*16'd7)&&(bh*16'd8>=bw*16'd7);
 wire square_aspect=(bw*32'd100>=bh*32'd90)&&(bh*32'd100>=bw*32'd90);
 wire circle_radius_span=(radial_max-radial_min)<=(radius2>>2);
 wire ring_pixel=({distance2,2'b00}>={5'd0,radius2}*31'd3)&&
                 ({distance2,2'b00}<={5'd0,radius2}*31'd5);
 // Shared normalized cross-products; no per-pixel division or frame RAM.
 wire signed [31:0] u={{6{norm_u[25]}},norm_u};
 wire signed [31:0] v={{6{norm_v[25]}},norm_v};
 wire signed [31:0] a={6'd0,ref_area};
 wire signed [31:0] fx=(2*u-a<0)?-(2*u-a):(2*u-a);
 wire [31:0] eps={6'd0,ref_area}>>3;
 wire template_box=(u>=-$signed(eps))&&(u<=a+$signed(eps))&&
                   (v>=-$signed(eps))&&(v<=a+$signed(eps));
 function near_line;
   input signed [31:0] value;
   input [31:0] band;
   begin near_line=(value>=-$signed(band))&&(value<=$signed(band));end
 endfunction
 wire [2:0] tri_lines[0:7];
 assign tri_lines[0]={near_line(v-a,eps),near_line(2*u-v-a,eps),near_line(2*u+v-a,eps)};
 assign tri_lines[1]={near_line(v,eps),near_line(2*u+v-2*a,eps),near_line(2*u-v,eps)};
 assign tri_lines[2]={near_line(u-a,eps),near_line(u-2*v+a,eps),near_line(u+2*v-a,eps)};
 assign tri_lines[3]={near_line(u,eps),near_line(u+2*v-2*a,eps),near_line(u-2*v,eps)};
 assign tri_lines[4]={near_line(u+v-a,eps),near_line(v,eps),near_line(u,eps)};
 assign tri_lines[5]={near_line(u+v-a,eps),near_line(v-a,eps),near_line(u-a,eps)};
 assign tri_lines[6]={near_line(u-v,eps),near_line(v-a,eps),near_line(u,eps)};
 assign tri_lines[7]={near_line(u-v,eps),near_line(v,eps),near_line(u-a,eps)};
 // Segment interiors exclude the vertices: two open arms cannot supply the
 // missing third side merely through their endpoints.
 wire u_middle=(u>=a/4)&&(u<=a*3/4);
 wire v_middle=(v>=a/4)&&(v<=a*3/4);
 wire [2:0] tri_core_mask[0:7];
 assign tri_core_mask[0]={u_middle,v_middle,v_middle};
 assign tri_core_mask[1]={u_middle,v_middle,v_middle};
 assign tri_core_mask[2]={v_middle,u_middle,u_middle};
 assign tri_core_mask[3]={v_middle,u_middle,u_middle};
 assign tri_core_mask[4]={u_middle,u_middle,v_middle};
 assign tri_core_mask[5]={u_middle,u_middle,v_middle};
 assign tri_core_mask[6]={u_middle,u_middle,v_middle};
 assign tri_core_mask[7]={u_middle,u_middle,v_middle};
 wire [7:0] triangle_ok;
 genvar t;
 generate for(t=0;t<8;t=t+1) begin: TRIANGLE
   assign triangle_ok[t]=(tri_fit[t]*32'd100>=total*32'd82)&&
       tri_sides[t*3]>=4&&tri_sides[t*3+1]>=4&&tri_sides[t*3+2]>=4;
 end endgenerate
 // Folded left/right outline of a canonical upright five-point star.
 // Every bounded segment on both halves must contribute contour evidence.
 wire [4:0] star_lines;
 assign star_lines[0]=(v<=(a*3/8)+$signed(eps))&&(fx<=a/4+$signed(eps))&&near_line(3*fx-2*v,{6'd0,ref_area}>>2);
 assign star_lines[1]=(fx>=a/4-$signed(eps))&&near_line(v-a*3/8,eps>>1);
 assign star_lines[2]=(v>=a*3/8-$signed(eps))&&(v<=a*5/8+$signed(eps))&&(fx>=a*3/8-$signed(eps))&&near_line(16*fx+40*v-31*a,{6'd0,ref_area}*3);
 assign star_lines[3]=(v>=a*5/8-$signed(eps))&&(fx>=a*3/8-$signed(eps))&&(fx<=a*5/8+$signed(eps))&&near_line(24*fx-16*v+a,{6'd0,ref_area}*2);
 assign star_lines[4]=(v>=a*3/4-$signed(eps))&&(fx<=a*5/8+$signed(eps))&&near_line(8*fx-20*v+15*a,{6'd0,ref_area}*2);
 reg star_complete;
 always @* begin
   star_complete=1;
   for(k=0;k<10;k=k+1) if(star_segments[k]<4) star_complete=0;
 end
 wire star_ok=(bw>=64)&&(bh>=64)&&circle_aspect&&all_quadrants&&star_complete&&
              (star_fit*32'd100>=total*32'd82)&&(star_core*32'd64<=total);
 always @(posedge clk) begin
   if(rst) begin
     minx<=4095;miny<=4095;maxx<=0;maxy<=0;bw<=0;bh<=0;
     raw_edges<=0;vs_d<=0;calc<=0;reference_valid<=0;
     ref_minx<=0;ref_maxx<=0;ref_miny<=0;ref_maxy<=0;ref_w<=0;ref_h<=0;
     center_x2<=0;center_y2<=0;diameter<=0;radius2<=0;
     shape<=0;xmin<=0;xmax<=0;ymin<=0;ymax<=0;result_valid<=0;geometry_ok<=0;
     total<=0;border<=0;corner<=0;radial<=0;edge_valid<=0;
     dx2<=0;dy2<=0;dx_sq<=0;dy_sq<=0;distance2<=0;
     features0<=0;features1<=0;features2<=0;
     xr<=0;yr<=0;norm_u<=0;norm_v<=0;ref_area<=0;
     radial_min<=29'h1fffffff;radial_max<=0;star_features<=0;star_left<=0;star_fit<=0;
     side_core_features<=0;star_core_feature<=0;star_core<=0;
     for(i=0;i<4;i=i+1) begin sides[i]<=0;quadrants[i]<=0;side_core[i]<=0;end
     for(i=0;i<8;i=i+1) begin tri_features[i]<=0;tri_core_features[i]<=0;tri_fit[i]<=0;end
     for(i=0;i<24;i=i+1) tri_sides[i]<=0;
     for(i=0;i<10;i=i+1) star_segments[i]<=0;
   end else begin
     result_valid<=0;
     vs_d<=vs_i;
     // Three-stage squared distance, with exactly matched feature validity.
     edge_valid<={edge_valid[1:0],contour_pixel&&reference_valid};
     if(contour_pixel&&reference_valid) begin
       dx2<=$signed({1'b0,x_i,1'b0})-$signed({1'b0,center_x2});
       dy2<=$signed({1'b0,y_i,1'b0})-$signed({1'b0,center_y2});
       xr<=$signed({2'b00,x_i})-$signed({2'b00,ref_minx});
       yr<=$signed({2'b00,y_i})-$signed({2'b00,ref_miny});
       features0<={(!x_left&&!y_top),(x_left&&!y_top),(!x_left&&y_top),(x_left&&y_top),
                    is_corner,right_side,left_side,bottom_side,top_side};
     end
     if(edge_valid[0]) begin
       dx_sq<=dx2*dx2;dy_sq<=dy2*dy2;
       norm_u<=xr*$signed({1'b0,ref_h});norm_v<=yr*$signed({1'b0,ref_w});
       features1<=features0;
     end
     if(edge_valid[1]) begin
       distance2<={1'b0,dx_sq}+{1'b0,dy_sq};features2<=features1;
       for(i=0;i<8;i=i+1) begin
         tri_features[i]<=template_box?tri_lines[i]:3'd0;
         tri_core_features[i]<=template_box?(tri_lines[i]&tri_core_mask[i]):3'd0;
       end
       // Require evidence through the middle of each rectangle wall; separated
       // objects at opposite corners must not become one large rectangle.
       side_core_features[1:0]<=features1[1:0]&{2{u>=a*3/8&&u<=a*5/8}};
       side_core_features[3:2]<=features1[3:2]&{2{v>=a*3/8&&v<=a*5/8}};
       // A star outline leaves the central core empty. Crossing pentagram lines
       // introduce interior edges here even when their outer tips match.
       star_core_feature<=u>=a*7/16&&u<=a*9/16&&v>=a*5/16&&v<=a*11/16;
       star_features<=template_box?star_lines:5'd0;
       star_left<=features1[5]||features1[7];
     end
     if(edge_valid[2]) begin
       total<=total+1'b1;
       if(|features2[3:0]) border<=border+1'b1;
       if(features2[4]) corner<=corner+1'b1;
       if(ring_pixel) radial<=radial+1'b1;
       if(distance2<radial_min) radial_min<=distance2;
       if(distance2>radial_max) radial_max<=distance2;
       for(i=0;i<8;i=i+1) begin
         if(|tri_features[i]) tri_fit[i]<=tri_fit[i]+1'b1;
         for(j=0;j<3;j=j+1) if(tri_core_features[i][j]) tri_sides[i*3+j]<=tri_sides[i*3+j]+1'b1;
       end
       if(star_core_feature) star_core<=star_core+1'b1;
       if(|star_features) star_fit<=star_fit+1'b1;
       for(i=0;i<5;i=i+1) if(star_features[i]) begin
         if(star_left) star_segments[i]<=star_segments[i]+1'b1;
         else star_segments[i+5]<=star_segments[i+5]+1'b1;
       end
       for(i=0;i<4;i=i+1) begin
         if(features2[i]) sides[i]<=sides[i]+1'b1;
         if(side_core_features[i]) side_core[i]<=side_core[i]+1'b1;
         if(features2[i+5]) quadrants[i]<=quadrants[i]+1'b1;
       end
     end
     if(contour_pixel) begin
       raw_edges<=raw_edges+1'b1;
       if(x_i<minx) minx<=x_i;if(x_i>maxx) maxx<=x_i;
       if(y_i<miny) miny<=y_i;if(y_i>maxy) maxy<=y_i;
     end
     // VS falls after active data and the three-stage feature pipeline drain.
     if(vs_d&&!vs_i) begin
       bw<=maxx-minx+1'b1;bh<=maxy-miny+1'b1;calc<=1;
     end else if(calc==1) begin
       diameter<=({1'b0,bw}+{1'b0,bh})>>1;calc<=2;
     end else if(calc==2) begin
       result_valid<=1;geometry_ok<=valid_bounds&&stable_bounds;
       shape<=0;
       if(valid_bounds&&stable_bounds&&total>=40) begin
         if(all_sides&&all_side_cores&&all_quadrants&&border*32'd100>=total*32'd80&&corner*32'd100>=total*32'd10)
           shape<=square_aspect?3:2;
         else if(all_sides&&all_quadrants&&circle_aspect&&circle_radius_span&&
                 radial*32'd100>=total*32'd82&&corner*32'd100<=total*32'd8)
           shape<=1;
         else if(star_ok) shape<=5;
         else if(|triangle_ok) shape<=4;
       end
       reference_valid<=valid_bounds;
       ref_minx<=minx;ref_maxx<=maxx;ref_miny<=miny;ref_maxy<=maxy;
       ref_w<=bw;ref_h<=bh;center_x2<={1'b0,minx}+{1'b0,maxx};
       center_y2<={1'b0,miny}+{1'b0,maxy};radius2<=diameter*diameter;ref_area<=bw*bh;
       xmin<=valid_bounds?minx:0;xmax<=valid_bounds?maxx:0;
       ymin<=valid_bounds?miny:0;ymax<=valid_bounds?maxy:0;
       minx<=4095;miny<=4095;maxx<=0;maxy<=0;raw_edges<=0;
       total<=0;border<=0;corner<=0;radial<=0;
       radial_min<=29'h1fffffff;radial_max<=0;star_fit<=0;star_core<=0;
       for(i=0;i<4;i=i+1) begin sides[i]<=0;quadrants[i]<=0;side_core[i]<=0;end
       for(i=0;i<8;i=i+1) tri_fit[i]<=0;
       for(i=0;i<24;i=i+1) tri_sides[i]<=0;
       for(i=0;i<10;i=i+1) star_segments[i]<=0;
       calc<=0;
     end
   end
 end
endmodule
