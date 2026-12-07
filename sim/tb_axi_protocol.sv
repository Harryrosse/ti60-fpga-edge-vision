`timescale 1ns/1ps
// Exercise the real bus state machines with stalled addresses and late
// read responses at a video-frame flush. FIFO shells isolate AXI behavior;
// this does not simulate DDR PHY calibration or the external memory chip.
module tb_axi_protocol;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,awready=0,wready=0,arready=0,rvalid=0,rlast=0;
 reg [127:0] rdata=0;
 reg reader_vs=1;
 wire [31:0] awaddr,araddr;wire awvalid,wvalid,wlast,arvalid;
 axi4_ctrl #(.C_W_WIDTH(8),.C_R_WIDTH(8),.C_ID_LEN(4),.C_BURST_LEN(4),.C_RD_END_ADDR(64)) dut(
   .axi_clk(clk),.axi_reset(rst),.freeze_i(1'b0),
   .axi_awaddr(awaddr),.axi_awvalid(awvalid),.axi_awready(awready),
   .axi_wvalid(wvalid),.axi_wlast(wlast),.axi_wready(wready),
   .axi_bid(4'd0),.axi_bresp(2'd0),.axi_bvalid(1'b0),
   .axi_araddr(araddr),.axi_arvalid(arvalid),.axi_arready(arready),
   .axi_rid(4'd0),.axi_rdata(rdata),.axi_rresp(2'd0),.axi_rlast(rlast),.axi_rvalid(rvalid),
   .wframe_pclk(clk),.wframe_vsync(1'b0),.wframe_data_en(1'b0),.wframe_data(8'd0),
   .rframe_pclk(clk),.rframe_vsync(reader_vs),.rframe_data_en(1'b0));
 integer cycles,i,beats,checks=0;
 reg [31:0] held_addr;
 reg checking_drain=0;
 reg checking_new=0;
 integer fresh_beats=0;
 always @(posedge clk) begin
   #1;
   if(checking_drain&&dut.rfifo_wenb) $fatal(1,"Old-frame AXI data entered the next-frame FIFO");
   if(checking_new&&dut.rfifo_wenb) begin
     if(dut.rfifo_wdata!==128'habcd) $fatal(1,"Fresh read payload changed");
     fresh_beats=fresh_beats+1;
   end
 end
 task reset_all;
   begin
     rst=1;reader_vs=1;awready=0;wready=0;arready=0;rvalid=0;rlast=0;checking_drain=0;
     dut.Gen_FIFO_W8.u_W0_FIFO_8.has_data=0;
     repeat(5) @(negedge clk);rst=0;
     repeat(100) @(negedge clk);
   end
 endtask
 task wait_ar;
   begin
     cycles=0;
     while(!arvalid&&cycles<200) begin @(negedge clk);cycles=cycles+1;end
     if(!arvalid) $fatal(1,"No read-address request");
   end
 endtask
 task accept_ar;
   begin arready=1;@(negedge clk);arready=0;end
 endtask
 task flush_frame;
   begin
     reader_vs=0;repeat(4) @(negedge clk);reader_vs=1;
     repeat(70) @(negedge clk);
   end
 endtask
 task response(input [127:0] value,input last);
   begin rvalid=1;rdata=value;rlast=last;@(negedge clk);rvalid=0;rlast=0;end
 endtask
 initial begin
   // W is allowed to finish before a stalled AW channel is accepted.
   // Its address and valid must remain stable until the AW handshake.
   reset_all();
   dut.Gen_FIFO_W8.u_W0_FIFO_8.has_data=1;wready=1;
   cycles=0;
   while(!awvalid&&cycles<20) begin @(negedge clk);cycles=cycles+1;end
   if(!awvalid) $fatal(1,"No write-address request");
   held_addr=awaddr;beats=0;
   while(beats<4) begin
     if(wvalid&&wready) beats=beats+1;
     if(awaddr!==held_addr||!awvalid) $fatal(1,"AW changed while stalled during W");
     @(negedge clk);
   end
   dut.Gen_FIFO_W8.u_W0_FIFO_8.has_data=0;
   repeat(6) begin
     if(awaddr!==held_addr||!awvalid) $fatal(1,"AW address/valid changed before handshake after W completed");
     @(negedge clk);
   end
   awready=1;@(negedge clk);awready=0;
   repeat(3) @(negedge clk);
   if(awvalid||dut.rc_w_ptr!=64) $fatal(1,"Write completion did not advance exactly one burst");
   checks=checks+1;

   // A response can straddle the video FIFO flush and arrive much later.
   // No new request may start before the old transaction is drained.
   reset_all();wait_ar();accept_ar();
   response(128'h1111,0);response(128'h2222,0);
   checking_drain=1;flush_frame();
   if(arvalid) $fatal(1,"A new AR was issued before the old response was drained");
   response(128'h3333,0);response(128'h4444,1);
   repeat(3) @(negedge clk);checking_drain=0;
   wait_ar();
   if(araddr!==32'h00800000) $fatal(1,"New frame did not restart at byte zero: %h",araddr);
   checking_new=1;
   accept_ar();
   response(128'habcd,0);response(128'habcd,0);response(128'habcd,0);response(128'habcd,1);
   repeat(3) @(negedge clk);
   checking_new=0;
   if(fresh_beats!=4) $fatal(1,"Fresh response lost or duplicated beats: %d",fresh_beats);
   checks=checks+1;

   // Even an unaccepted address must survive a local frame flush.
   reset_all();wait_ar();held_addr=araddr;
   reader_vs=0;
   for(i=0;i<75;i=i+1) begin
     if(i==4) reader_vs=1;
     if(!arvalid||araddr!==held_addr) $fatal(1,"Stalled AR was cancelled or changed by local frame flush");
     @(negedge clk);
   end
   checking_drain=1;accept_ar();
   response(128'h5555,0);response(128'h6666,0);response(128'h7777,0);response(128'h8888,1);
   repeat(3) @(negedge clk);checking_drain=0;
   wait_ar();
   if(araddr!==32'h00800000) $fatal(1,"Late old AR advanced the new frame's byte pointer: %h",araddr);
   checks=checks+1;
   $display("PASS AXI protocol: %0d cases, stalled AW after W, late old-frame responses drained, AR stable through frame flush, new frame starts at byte zero",checks);
   $finish;
 end
 initial begin #100000;$fatal(1,"AXI protocol timeout");end
endmodule
module W0_FIFO_8(input wr_clk_i,wr_en_i,input [7:0] wdata,input a_rst_i,rd_clk_i,rd_en_i,
 output [127:0] rdata,output prog_empty_o,empty_o);
 reg has_data=0;
 assign rdata=128'h1234;assign prog_empty_o=!has_data;assign empty_o=!has_data;
endmodule
module R0_FIFO_8(input wr_clk_i,wr_en_i,input [127:0] wdata,input a_rst_i,rd_clk_i,rd_en_i,
 output [7:0] rdata,output prog_full_o,empty_o,almost_empty_o);
 assign rdata=0;assign prog_full_o=0;assign empty_o=1;assign almost_empty_o=1;
endmodule
