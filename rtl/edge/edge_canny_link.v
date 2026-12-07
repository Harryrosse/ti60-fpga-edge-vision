`timescale 1ns/1ps
// Exact 8-connected hysteresis for an ROI. Packed BRAM state: 00=background,
// 01=weak, 10=strong/reached. Repeated bidirectional monotonic scans converge;
// no arbitrary pass limit truncates a winding weak chain. Output is double
// buffered and published only at VSYNC. Capture is skipped while linking.
module edge_canny_link #(
 parameter WIDTH=640,HEIGHT=480,X0=320,Y0=120,
 parameter PIXELS=WIDTH*HEIGHT, WORDS=PIXELS/16
)(
 input clk,rst,enable,vs_i,de_i,input [11:0] x_i,y_i,
 input [10:0] magnitude,input [10:0] threshold_hi,
 input [11:0] read_x,read_y,
 output reg edge_o,output reg busy,ready,output reg [15:0] frames,
 output reg [15:0] passes
);
 reg [31:0] state_ram[0:WORDS-1];
 reg [15:0] out0[0:WORDS-1],out1[0:WORDS-1];
 reg [31:0] rd_data,wr_data; reg [19:0] rd_addr,wr_addr;
 reg wr_en;
 always @(posedge clk) begin
   rd_data<=state_ram[rd_addr];
   if(wr_en) state_ram[wr_addr]<=wr_data;
 end
 localparam IDLE=0,CAPTURE=1,START=2,CUR_WAIT=3,CUR_USE=4,
   NB_ADDR=5,NB_WAIT=6,NB_USE=7,ADVANCE=8,
   COPY_ADDR=9,COPY_WAIT=10,COPY_USE=11,PUBLISH=12;
 reg [3:0] state;
 reg vs_d,backwards,changed,any_neighbor,front,build;
 reg [19:0] idx,cap_idx,copy_addr;
 reg [11:0] sx,sy;
 reg [3:0] neighbor;
 reg [31:0] packed_word,cur_word;
 reg [3:0] cur_lane,nb_lane;
 reg neighbor_valid;
 reg signed [13:0] nx,ny;
 reg [19:0] nb_idx;
 reg [15:0] converted;
 reg [10:0] capture_threshold;
 reg skip_word;
 // Neighbors of one candidate often share a packed word. Reuse that word
 // only within this candidate; invalidate it before visiting another pixel.
 reg [31:0] neighbor_cache_data;
 reg [19:0] neighbor_cache_addr;
 reg neighbor_cache_valid;
 reg capture_has_strong,capture_has_weak;
 integer j;
 wire in_roi=de_i&&(x_i>=X0)&&(x_i<X0+WIDTH)&&(y_i>=Y0)&&(y_i<Y0+HEIGHT);
 wire [1:0] classification=(magnitude>=capture_threshold)?2'b10:
                          (magnitude>=(capture_threshold>>1))?2'b01:2'b00;
 wire [1:0] current_class=(rd_data>>(2*cur_lane));
 // Only 01 pixels can change. Skip an aligned group of sixteen when no
 // weak pixel exists in the whole BRAM word; this preserves exact linking.
 wire word_has_weak=|(rd_data & ~(rd_data>>1) & 32'h55555555);
 wire neighbor_in_current_word=((nb_idx>>4)==(idx>>4));
 wire neighbor_is_cached=neighbor_cache_valid&&((nb_idx>>4)==neighbor_cache_addr);
 wire cached_neighbor_reached=neighbor_in_current_word?
     cur_word[2*nb_idx[3:0]+1]:neighbor_cache_data[2*nb_idx[3:0]+1];
 wire [19:0] scan_step=skip_word?20'd16:20'd1;
 wire [19:0] next_index=backwards?(idx-scan_step):(idx+scan_step);
 wire [19:0] restart_index=backwards?20'd0:(PIXELS-1);
 always @* begin
   nx=$signed({2'b0,sx});ny=$signed({2'b0,sy});
   case(neighbor)
     0: begin nx=nx-1;ny=ny-1; end
     1: ny=ny-1;
     2: begin nx=nx+1;ny=ny-1; end
     3: nx=nx-1;
     4: nx=nx+1;
     5: begin nx=nx-1;ny=ny+1; end
     6: ny=ny+1;
     7: begin nx=nx+1;ny=ny+1; end
     default: begin end
   endcase
   neighbor_valid=(nx>=0)&&(nx<WIDTH)&&(ny>=0)&&(ny<HEIGHT);
   nb_idx=ny*WIDTH+nx;
   for(j=0;j<16;j=j+1) converted[j]=rd_data[2*j+1];
 end
 // Independent display read ports on output memories. No output frame is
 // overwritten until it has ceased to be the displayed front buffer.
 reg [15:0] display0,display1;
 reg [3:0] display_lane;
 reg display_roi;
 wire read_roi=(read_x>=X0)&&(read_x<X0+WIDTH)&&(read_y>=Y0)&&(read_y<Y0+HEIGHT);
 wire [19:0] display_idx=(read_y-Y0)*WIDTH+(read_x-X0);
 wire [19:0] display_addr=read_roi?(display_idx>>4):20'd0;
 always @(posedge clk) begin
   display0<=out0[display_addr];display1<=out1[display_addr];
   display_lane<=display_idx[3:0];display_roi<=read_roi;
   edge_o<=ready&&display_roi&&(front?display1[display_lane]:display0[display_lane]);
   if(state==COPY_USE) begin
     if(build) out1[copy_addr]<=converted; else out0[copy_addr]<=converted;
   end
 end
 always @(posedge clk) begin
   if(rst) begin
     state<=IDLE;vs_d<=0;busy<=0;ready<=0;frames<=0;passes<=0;
     front<=0;build<=1;idx<=0;cap_idx<=0;copy_addr<=0;rd_addr<=0;
     wr_addr<=0;wr_data<=0;wr_en<=0;packed_word<=0;cur_word<=0;
     sx<=0;sy<=0;cur_lane<=0;nb_lane<=0;neighbor<=0;
     backwards<=0;changed<=0;any_neighbor<=0;
     capture_threshold<=160;
     skip_word<=0;
     neighbor_cache_data<=0;neighbor_cache_addr<=0;neighbor_cache_valid<=0;
     capture_has_strong<=0;capture_has_weak<=0;
   end else begin
     vs_d<=vs_i;wr_en<=0;
     // A display-mode switch must not resume a half-captured image later.
     // Published output is invalidated until a whole new Canny frame exists.
     if(!enable) begin
       state<=IDLE;busy<=0;ready<=0;cap_idx<=0;packed_word<=0;
     end else begin
     case(state)
       IDLE: if(enable&&vs_d&&!vs_i) begin
         cap_idx<=0;packed_word<=0;busy<=1;state<=CAPTURE;
         capture_has_strong<=0;capture_has_weak<=0;
         capture_threshold<=threshold_hi;
       end
       CAPTURE: if(vs_d&&!vs_i) begin
         // Incomplete frame (e.g. interrupted input): restart at VSYNC.
         cap_idx<=0;packed_word<=0;capture_threshold<=threshold_hi;
         capture_has_strong<=0;capture_has_weak<=0;
       end else if(in_roi) begin
         capture_has_strong<=capture_has_strong||(classification==2'b10);
         capture_has_weak<=capture_has_weak||(classification==2'b01);
         packed_word<={classification,packed_word[31:2]};
         if(cap_idx[3:0]==15) begin
           wr_en<=1;wr_addr<=cap_idx>>4;wr_data<={classification,packed_word[31:2]};
         end
         if(cap_idx==PIXELS-1) begin
           // With no seed, every weak pixel is rejected. With no weak
           // pixels, the strong-bit map is already final. Include this
           // last captured pixel before deciding to skip the link scans.
           state<=(!(capture_has_strong||classification==2'b10)||
                   !(capture_has_weak||classification==2'b01))?COPY_ADDR:START;
           copy_addr<=0;idx<=0;sx<=0;sy<=0;backwards<=0;changed<=0;passes<=0;
         end else cap_idx<=cap_idx+1'b1;
       end
       START: begin rd_addr<=idx>>4;cur_lane<=idx[3:0];skip_word<=0;state<=CUR_WAIT;end
       CUR_WAIT: state<=CUR_USE;
       CUR_USE: begin
         cur_word<=rd_data;
         neighbor_cache_valid<=0;
         if(WIDTH%16==0 && !word_has_weak &&
            ((!backwards&&cur_lane==0)||(backwards&&cur_lane==15))) begin
           skip_word<=1;state<=ADVANCE;
         end else if(current_class==2'b01) begin neighbor<=0;any_neighbor<=0;state<=NB_ADDR;end
         else state<=ADVANCE;
       end
       NB_ADDR: begin
         if(!neighbor_valid) begin
           if(neighbor==7) state<=ADVANCE;
           else neighbor<=neighbor+1'b1;
         end else if(neighbor_in_current_word||neighbor_is_cached) begin
           if(cached_neighbor_reached) begin
             wr_en<=1;wr_addr<=idx>>4;
             wr_data<=(cur_word & ~(32'd3<<(2*cur_lane))) | (32'd2<<(2*cur_lane));
             changed<=1;state<=ADVANCE;
           end else if(neighbor==7) state<=ADVANCE;
           else neighbor<=neighbor+1'b1;
         end else begin rd_addr<=nb_idx>>4;nb_lane<=nb_idx[3:0];state<=NB_WAIT;end
       end
       NB_WAIT: state<=NB_USE;
       NB_USE: begin
         neighbor_cache_data<=rd_data;neighbor_cache_addr<=rd_addr;neighbor_cache_valid<=1;
         if(rd_data[2*nb_lane+1]) begin
           wr_en<=1;wr_addr<=idx>>4;
           wr_data<=(cur_word & ~(32'd3<<(2*cur_lane))) | (32'd2<<(2*cur_lane));
           changed<=1;state<=ADVANCE;
         end else if(neighbor==7) state<=ADVANCE;
         else begin neighbor<=neighbor+1'b1;state<=NB_ADDR;end
       end
       ADVANCE: begin
         if((!backwards&&idx==(skip_word?PIXELS-16:PIXELS-1))||
            (backwards&&idx==(skip_word?15:0))) begin
           passes<=passes+1'b1;
           if(changed) begin
             // Issue the next read on ADVANCE, giving the synchronous RAM
             // its full latency without spending another cycle in START.
             changed<=0;backwards<=!backwards;state<=CUR_WAIT;
             idx<=backwards?0:PIXELS-1;
             rd_addr<=restart_index>>4;cur_lane<=restart_index[3:0];skip_word<=0;
             sx<=backwards?0:WIDTH-1;sy<=backwards?0:HEIGHT-1;
           end else begin copy_addr<=0;state<=COPY_ADDR;end
         end else begin
           if(backwards) begin
             idx<=idx-(skip_word?20'd16:20'd1);
             if(sx==(skip_word?15:0)) begin sx<=WIDTH-1;sy<=sy-1'b1;end
             else sx<=sx-(skip_word?12'd16:12'd1);
           end else begin
             idx<=idx+(skip_word?20'd16:20'd1);
             if(sx==(skip_word?WIDTH-16:WIDTH-1)) begin sx<=0;sy<=sy+1'b1;end
             else sx<=sx+(skip_word?12'd16:12'd1);
           end
           rd_addr<=next_index>>4;cur_lane<=next_index[3:0];skip_word<=0;
           state<=CUR_WAIT;
         end
       end
       // Prime the synchronous read, then stream one complete word per cycle.
       // During COPY_USE the display RAM writes rd_data for copy_addr while
       // state_ram fetches the following word. No read-during-write collision:
       // capture/link writes have drained before the first copied word.
       COPY_ADDR: begin rd_addr<=0;copy_addr<=0;state<=COPY_WAIT;end
       COPY_WAIT: begin rd_addr<=(WORDS>1)?20'd1:20'd0;state<=COPY_USE;end
       COPY_USE: begin
         if(copy_addr==WORDS-1) state<=PUBLISH;
         else begin
           copy_addr<=copy_addr+1'b1;
           if(copy_addr<WORDS-2) rd_addr<=copy_addr+20'd2;
         end
       end
       PUBLISH: if(vs_d&&!vs_i) begin
         front<=build;build<=front;ready<=1;busy<=1;frames<=frames+1'b1;
         // The publication boundary also starts the next complete capture.
         // No extra empty frame is spent waiting in IDLE.
         cap_idx<=0;packed_word<=0;capture_threshold<=threshold_hi;state<=CAPTURE;
         capture_has_strong<=0;capture_has_weak<=0;
       end
       default: state<=IDLE;
     endcase
     end
   end
 end
endmodule
