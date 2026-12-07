`timescale 1ns/1ps
// Integration of the real AXI controller and AW/AR mux. Model a slave whose
// ready is high during calibration, while top-level valid is gated off.
module tb_ddr_startup #(parameter GATE_READY=1,HOLD_UNTIL_CAL=1);
 reg clk=0;always #5 clk=~clk;
 reg rst=1,calibrated=0;
 reg [7:0] video_count=0;
 wire video_vs=(video_count!=0);
 always @(posedge clk) begin
   if(rst) video_count<=0;
   else if(video_count==99) video_count<=0;
   else video_count<=video_count+1'b1;
 end
 wire [31:0] awaddr,araddr,aaddr;
 wire [7:0] awlen,arlen,alen;
 wire awvalid,arvalid,awready,arready,avalid,atype;
 wire [3:0] aid;
 wire slave_ready=1'b1;
 wire mux_ready=slave_ready&&(GATE_READY?calibrated:1'b1);
 wire video_reset=rst||(HOLD_UNTIL_CAL&&!calibrated);
 reg [3:0] remaining=0;
 wire rvalid=(remaining!=0),rlast=(remaining==1);
 integer accepted=0;
 always @(posedge clk) begin
   if(rst) begin remaining<=0;accepted<=0;end
   else begin
     if(remaining!=0) remaining<=remaining-1'b1;
     if(avalid&&slave_ready&&calibrated&&!atype) begin
       if(remaining!=0) $fatal(1,"Unexpected overlapping model read");
       accepted<=accepted+1;remaining<=4;
     end
   end
 end
 axi4_ctrl #(.C_W_WIDTH(8),.C_R_WIDTH(8),.C_ID_LEN(4),.C_BURST_LEN(4),.C_RD_END_ADDR(64)) dut(
   .axi_clk(clk),.axi_reset(video_reset),.freeze_i(1'b0),
   .axi_awaddr(awaddr),.axi_awlen(awlen),.axi_awvalid(awvalid),.axi_awready(awready),.axi_wready(1'b0),
   .axi_bid(4'd0),.axi_bresp(2'd0),.axi_bvalid(1'b0),
   .axi_araddr(araddr),.axi_arlen(arlen),.axi_arvalid(arvalid),.axi_arready(arready),
   .axi_rid(4'd0),.axi_rdata(128'habcd),.axi_rresp(2'd0),.axi_rlast(rlast),.axi_rvalid(rvalid),
   .wframe_pclk(clk),.wframe_vsync(1'b0),.wframe_data_en(1'b0),.wframe_data(8'd0),
   .rframe_pclk(clk),.rframe_vsync(video_vs),.rframe_data_en(1'b0));
 AXI4_AWARMux #(.AID_LEN(4)) mux(
   .aclk_i(clk),.arst_i(video_reset),.awid_i(4'd0),.awaddr_i(awaddr),.awlen_i(awlen),.awvalid_i(awvalid),.awready_o(awready),
   .arid_i(4'd0),.araddr_i(araddr),.arlen_i(arlen),.arvalid_i(arvalid),.arready_o(arready),
   .aid_o(aid),.aaddr_o(aaddr),.alen_o(alen),.atype_o(atype),.avalid_o(avalid),.aready_i(mux_ready));
 initial begin
   repeat(5) @(negedge clk);rst=0;
   repeat(300) @(negedge clk);calibrated=1;
   repeat(500) @(negedge clk);
   if(accepted<2) $fatal(1,"DDR startup request was acknowledged before calibration, then stuck: accepted=%0d pending=%b",accepted,dut.r_rd_pend);
   $display("PASS DDR startup: calibrated valid/ready gating, %0d accepted read bursts over repeated video frames",accepted);
   $finish;
 end
 initial begin #100000;$fatal(1,"Startup timeout");end
endmodule
module W0_FIFO_8(input wr_clk_i,wr_en_i,input [7:0] wdata,input a_rst_i,rd_clk_i,rd_en_i,
 output [127:0] rdata,output prog_empty_o,empty_o);
 assign rdata=0;assign prog_empty_o=1;assign empty_o=1;
endmodule
module R0_FIFO_8(input wr_clk_i,wr_en_i,input [127:0] wdata,input a_rst_i,rd_clk_i,rd_en_i,
 output [7:0] rdata,output prog_full_o,empty_o,almost_empty_o);
 assign rdata=0;assign prog_full_o=0;assign empty_o=1;assign almost_empty_o=1;
endmodule
