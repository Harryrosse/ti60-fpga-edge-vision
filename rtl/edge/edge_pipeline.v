`timescale 1ns/1ps
module edge_pipeline #(parameter WIDTH=1280,HEIGHT=720,SMOOTH_SWITCH=1,
 parameter CANNY_WIDTH=640,CANNY_HEIGHT=480,CANNY_X0=320,CANNY_Y0=120)(
 input clk,rst,vs_i,hs_i,de_i,input [23:0] rgb_i,
 input [10:0] threshold,input [2:0] mode,
 input median_en,freeze,test_pattern,ddr_ok,cam_config,
 output reg vs_o,hs_o,de_o,output reg [23:0] rgb_o,
 output canny_ready,canny_busy
);
 wire [2:0] display_from,display_to;
 wire [3:0] transition_weight;
 wire transition_active;
 // Retain the Canny processing path until its old view has faded away.
 wire analysis_canny=(mode==3)||(display_from==3)||(display_to==3);
 reg [11:0] tx,ty;reg last_de;
 always @(posedge clk) begin
   if(rst||!vs_i) begin tx<=0;ty<=0;last_de<=0;end
   else begin
     last_de<=de_i;
     if(de_i) tx<=tx+1'b1;
     else begin tx<=0;if(last_de) ty<=ty+1'b1;end
   end
 end
 wire [23:0] test_rgb=(tx>=480&&tx<800&&ty>=220&&ty<500)?24'h101010:24'he8e8e8;
 wire [23:0] source_rgb=test_pattern?test_rgb:rgb_i;
 wire [15:0] r={8'd0,source_rgb[23:16]},g={8'd0,source_rgb[15:8]},b={8'd0,source_rgb[7:0]};
 // Rounded BT.601 integer luminance: (77R+150G+29B+128)>>8.
 wire [15:0] ysum=(r<<6)+(r<<3)+(r<<2)+r+(g<<7)+(g<<4)+(g<<2)+(g<<1)+(b<<4)+(b<<3)+(b<<2)+b+16'd128;
 reg [31:0] gray_data;reg gv,gh,gd;
 always @(posedge clk) begin
   if(rst) begin gray_data<=0;gv<=0;gh<=0;gd<=0;end
   else begin gray_data<={source_rgb,ysum[15:8]};gv<=vs_i;gh<=hs_i;gd<=de_i;end
 end
 wire mv,mh,md,mok;wire [11:0] mx,my;
 wire [31:0] m00,m01,m02,m10,m11,m12,m20,m21,m22;
 edge_window #(.WIDTH(WIDTH),.BITS(32)) median_window(
   clk,rst,gv,gh,gd,gray_data,mv,mh,md,mok,mx,my,m00,m01,m02,m10,m11,m12,m20,m21,m22);
 wire fv,fh,fd;wire [31:0] filtered;
 edge_median median9(clk,rst,median_en,mv,mh,md,mok,m00,m01,m02,m10,m11,m12,m20,m21,m22,fv,fh,fd,filtered);
 wire av,ah,ad,aok;wire [11:0] ax,ay;
 wire [31:0] a00,a01,a02,a10,a11,a12,a20,a21,a22;
 edge_window #(.WIDTH(WIDTH),.BITS(32)) gaussian_window(
   clk,rst,fv,fh,fd,filtered,av,ah,ad,aok,ax,ay,a00,a01,a02,a10,a11,a12,a20,a21,a22);
 wire [11:0] gauss_sum={4'b0,a00[7:0]}+{3'b0,a01[7:0],1'b0}+{4'b0,a02[7:0]}+
   {3'b0,a10[7:0],1'b0}+{2'b0,a11[7:0],2'b0}+{3'b0,a12[7:0],1'b0}+
   {4'b0,a20[7:0]}+{3'b0,a21[7:0],1'b0}+{4'b0,a22[7:0]}+12'd8;
 reg [31:0] gaussian;reg bv,bh,bd;
 always @(posedge clk) begin
   if(rst) begin gaussian<=0;bv<=0;bh<=0;bd<=0;end
   else begin
     gaussian<=aok?{a11[31:8],analysis_canny?gauss_sum[11:4]:a11[7:0]}:32'd0;
     bv<=av;bh<=ah;bd<=ad;
   end
 end
 wire sv,sh,sd,sok;wire [11:0] sx,sy;
 wire [31:0] s00,s01,s02,s10,s11,s12,s20,s21,s22;
 edge_window #(.WIDTH(WIDTH),.BITS(32)) sobel_window(
   clk,rst,bv,bh,bd,gaussian,sv,sh,sd,sok,sx,sy,s00,s01,s02,s10,s11,s12,s20,s21,s22);
 wire ev,eh,ed;wire [44:0] gradient;
 edge_sobel sobel(clk,rst,sv,sh,sd,sok,s00,s01,s02,s10,s11,s12,s20,s21,s22,ev,eh,ed,gradient);
 wire nv,nh,nd,nok;wire [11:0] nx,ny;
 wire [44:0] n00,n01,n02,n10,n11,n12,n20,n21,n22;
 edge_window #(.WIDTH(WIDTH),.BITS(45)) nms_window(
   clk,rst,ev,eh,ed,gradient,nv,nh,nd,nok,nx,ny,n00,n01,n02,n10,n11,n12,n20,n21,n22);
 reg [10:0] neighbor0,neighbor1;
 always @* begin
   case(n11[12:11])
    0:begin neighbor0=n10[10:0];neighbor1=n12[10:0];end
    1:begin neighbor0=n00[10:0];neighbor1=n22[10:0];end
    2:begin neighbor0=n01[10:0];neighbor1=n21[10:0];end
    3:begin neighbor0=n02[10:0];neighbor1=n20[10:0];end
   endcase
 end
 wire interior=nok&&(nx>=8)&&(ny>=8)&&(nx<WIDTH-2)&&(ny<HEIGHT-2);
 wire [10:0] nms=(interior&&n11[10:0]>=neighbor0&&n11[10:0]>neighbor1)?n11[10:0]:11'd0;
 wire sobel_edge=interior&&(n11[10:0]>=threshold);
 wire canny_edge;wire [15:0] canny_frames,canny_passes;
 edge_canny_link #(.WIDTH(CANNY_WIDTH),.HEIGHT(CANNY_HEIGHT),.X0(CANNY_X0),.Y0(CANNY_Y0)) canny(
   .clk(clk),.rst(rst),.enable(analysis_canny),.vs_i(nv),.de_i(nd),.x_i(nx),.y_i(ny),
   .magnitude(nms),.threshold_hi(threshold),.read_x(nx),.read_y(ny),
   .edge_o(canny_edge),.busy(canny_busy),.ready(canny_ready),.frames(canny_frames),.passes(canny_passes));
 // Two cycles match the Canny output RAM read latency in every display mode.
 reg [31:0] color0,color1;reg [11:0] x0,x1,y0,y1;
 reg [1:0] pv,ph,pd,pe;
 always @(posedge clk) begin
   if(rst) begin color0<=0;color1<=0;x0<=0;x1<=0;y0<=0;y1<=0;pv<=0;ph<=0;pd<=0;pe<=0;end
   else begin
     color0<=nok?n11[44:13]:32'd0;color1<=color0;x0<=nx;x1<=x0;y0<=ny;y1<=y0;
     pv<={pv[0],nv};ph<={ph[0],nh};pd<={pd[0],nd};pe<={pe[0],sobel_edge};
   end
 end
 edge_mode_transition #(.ENABLE(SMOOTH_SWITCH)) mode_transition(
   .clk(clk),.rst(rst),.vs_i(pv[1]),.requested(mode),.canny_ready(canny_ready),
   .from_mode(display_from),.to_mode(display_to),.weight(transition_weight),.active(transition_active));
 wire [2:0] shape,candidate_shape;wire [11:0] xmin,xmax,ymin,ymax;
 wire [11:0] candidate_xmin,candidate_xmax,candidate_ymin,candidate_ymax;
 wire candidate_update,candidate_geometry;
 // A different source/filter/threshold invalidates previous contour evidence.
 // These controls are committed during vertical blanking by edge_control.
 wire [13:0] shape_config={threshold,median_en,test_pattern,analysis_canny};
 reg [13:0] shape_config_d;
 always @(posedge clk) shape_config_d<=shape_config;
 wire shape_reset=rst||(shape_config!=shape_config_d);
 edge_shape #(.X0(CANNY_X0),.Y0(CANNY_Y0),.WIDTH(CANNY_WIDTH),.HEIGHT(CANNY_HEIGHT)) detector(
   .clk(clk),.rst(shape_reset),.vs_i(pv[1]),.de_i(pd[1]),.x_i(x1),.y_i(y1),
   .gray(color1[7:0]),.edge_i(pe[1]),.shape(candidate_shape),
   .xmin(candidate_xmin),.xmax(candidate_xmax),.ymin(candidate_ymin),.ymax(candidate_ymax),
   .result_valid(candidate_update),.geometry_ok(candidate_geometry));
 edge_shape_track tracker(
   .clk(clk),.rst(shape_reset),.update_i(candidate_update),.geometry_ok(candidate_geometry),
   .shape_i(candidate_shape),.xmin_i(candidate_xmin),.xmax_i(candidate_xmax),
   .ymin_i(candidate_ymin),.ymax_i(candidate_ymax),.shape(shape),
   .xmin(xmin),.xmax(xmax),.ymin(ymin),.ymax(ymax));
 wire hud_fg,hud_bg;
 edge_hud hud(x1,y1,mode,threshold,median_en,freeze,test_pattern,canny_ready,canny_busy,ddr_ok,cam_config,shape,hud_fg,hud_bg);
 wire caption_fg,caption_bg;
 edge_shape_caption caption(x1,y1,(display_from==7||display_to==7),shape,caption_fg,caption_bg);
 wire box=(shape!=0)&&(((x1==xmin-4||x1==xmax+4)&&y1>=ymin-4&&y1<=ymax+4)||
                            ((y1==ymin-4||y1==ymax+4)&&x1>=xmin-4&&x1<=xmax+4));
 wire roi_box=(((x1==CANNY_X0||x1==CANNY_X0+CANNY_WIDTH-1)&&y1>=CANNY_Y0&&y1<CANNY_Y0+CANNY_HEIGHT)||
                            ((y1==CANNY_Y0||y1==CANNY_Y0+CANNY_HEIGHT-1)&&x1>=CANNY_X0&&x1<CANNY_X0+CANNY_WIDTH));
 wire [15:0] raw_luma=16'd77*color1[31:24]+16'd150*color1[23:16]+16'd29*color1[15:8]+16'd128;
 // Improve overlay contrast without changing the edge mask or its width.
 // Keep about 75% of each background channel; no spatial filtering is used.
 wire [7:0] overlay_r=color1[31:24]-{2'b00,color1[31:26]};
 wire [7:0] overlay_g=color1[23:16]-{2'b00,color1[23:18]};
 wire [7:0] overlay_b=color1[15:8]-{2'b00,color1[15:10]};
 function [23:0] view_pixel;
   input [2:0] view_mode;
   input [23:0] source_color,overlay_color;
   input [7:0] luma,median_gray;
   input edge_pixel,canny_pixel,left_half,split_line,shape_box,roi_border,caption_foreground,caption_background;
   begin
     case(view_mode)
       0:view_pixel=left_half?{3{luma}}:{24{edge_pixel}};
       1:view_pixel={24{edge_pixel}};
       2:view_pixel=edge_pixel?24'hff0000:overlay_color;
       3:view_pixel={24{canny_pixel}};
       4:view_pixel=source_color;
       5:view_pixel={3{luma}};
       6:view_pixel={3{median_gray}};
       default:view_pixel=source_color;
     endcase
     if(view_mode==0&&split_line) view_pixel=24'h00ffff;
     if(shape_box&&(view_mode==2||view_mode==4||view_mode==7)) view_pixel=24'h20ff20;
     if(roi_border&&(view_mode==3||view_mode==7)) view_pixel=24'h2080ff;
     if(caption_background&&view_mode==7) view_pixel=caption_foreground?24'hffff60:24'h101828;
   end
 endfunction
 function [7:0] blend_channel;
   input [7:0] old_channel,new_channel;
   input [3:0] amount;
   reg [3:0] inverse;
   reg [11:0] sum;
   begin
     inverse=8-amount;
     sum=old_channel*inverse+new_channel*amount+12'd4;
     blend_channel=sum[10:3];
   end
 endfunction
 wire [23:0] old_view=view_pixel(display_from,color1[31:8],{overlay_r,overlay_g,overlay_b},raw_luma[15:8],color1[7:0],
    pe[1],canny_edge,(x1<WIDTH/2),(x1==WIDTH/2||x1==WIDTH/2-1),box,roi_box,caption_fg,caption_bg);
 wire [23:0] new_view=view_pixel(display_to,color1[31:8],{overlay_r,overlay_g,overlay_b},raw_luma[15:8],color1[7:0],
    pe[1],canny_edge,(x1<WIDTH/2),(x1==WIDTH/2||x1==WIDTH/2-1),box,roi_box,caption_fg,caption_bg);
 wire [23:0] blended={blend_channel(old_view[23:16],new_view[23:16],transition_weight),
                      blend_channel(old_view[15:8],new_view[15:8],transition_weight),
                      blend_channel(old_view[7:0],new_view[7:0],transition_weight)};
 // The same pixel coordinates are blended, without spatial blur. Keep HUD
 // text at full contrast throughout the transition.
 wire [23:0] display=hud_bg?(hud_fg?24'hffff60:24'h101828):blended;
 always @(posedge clk) begin
   if(rst) begin vs_o<=0;hs_o<=0;de_o<=0;rgb_o<=0;end
   else begin vs_o<=pv[1];hs_o<=ph[1];de_o<=pd[1];rgb_o<=pd[1]?display:24'd0;end
 end
endmodule
