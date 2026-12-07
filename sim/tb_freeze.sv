`timescale 1ns/1ps
// Tests only the real DDR buffer ownership scheduler. FIFO shells below keep
// unrelated datapaths idle; this is NOT a simulation of the external DDR chip.
module tb_freeze;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,freeze=0,wi=0,ri=0;
 axi4_ctrl #(.C_W_WIDTH(8),.C_R_WIDTH(8),.C_ID_LEN(4)) dut(
   .axi_clk(clk),.axi_reset(rst),.freeze_i(freeze),.axi_awready(1'b0),.axi_wready(1'b0),
   .axi_bid(4'd0),.axi_bresp(2'd0),.axi_bvalid(1'b0),.axi_arready(1'b0),
   .axi_rid(4'd0),.axi_rdata(128'd0),.axi_rresp(2'd0),.axi_rlast(1'b0),.axi_rvalid(1'b0),
   .wframe_pclk(clk),.wframe_vsync(1'b0),.wframe_data_en(1'b0),.wframe_data(8'd0),
   .rframe_pclk(clk),.rframe_vsync(1'b0),.rframe_data_en(1'b0));
 integer i,old_reader,old_writer,pinned,checks=0;
 initial begin
   force dut.r_wframe_inc=wi;force dut.r_rframe_inc=ri;
   repeat(4) @(negedge clk);rst=0;
   // Display EOF may arrive before the camera's very first completed frame.
   // It must not make the reader claim buffer zero while it is being written.
   ri=1;repeat(3) @(negedge clk);ri=0;
   if(dut.rc_rframe_index!=2 || dut.rc_wframe_index!=0)
     $fatal(1,"Startup reader claimed an incomplete camera buffer");
   for(i=0;i<200;i=i+1) begin
     wi=0;ri=0;
     if(i%20==0) freeze=!freeze;
     repeat(4) @(negedge clk);
     old_reader=dut.rc_rframe_index;old_writer=dut.rc_wframe_index;
     wi=$urandom_range(0,1);ri=$urandom_range(0,1);
     @(posedge clk);#1;
     if(freeze&&dut.rc_rframe_index!=old_reader) $fatal(1,"Frozen reader moved");
     if(dut.rc_wframe_index==dut.rc_rframe_index) $fatal(1,"Writer overwrites displayed buffer i=%d oldr=%d oldw=%d newr=%d neww=%d wi=%b ri=%b freeze=%b last=%d",i,old_reader,old_writer,dut.rc_rframe_index,dut.rc_wframe_index,wi,ri,freeze,dut.r_wframe_index_last);
     if(!wi&&dut.rc_wframe_index!=old_writer) $fatal(1,"Writer moved outside frame completion");
     if(!freeze&&ri&&wi&&dut.rc_rframe_index!=old_writer) $fatal(1,"Simultaneous live ownership handoff");
     checks=checks+1;
     @(negedge clk);wi=0;ri=0;
   end
   $display("PASS DDR freeze scheduler: startup before first camera frame and %0d asynchronous-request/frame-event combinations; reader protected from writer",checks);$finish;
 end
endmodule
module W0_FIFO_8(input wr_clk_i,wr_en_i,input [7:0] wdata,input a_rst_i,rd_clk_i,rd_en_i,
 output [127:0] rdata,output prog_empty_o,empty_o);
 assign rdata=0;assign prog_empty_o=1;assign empty_o=1;
endmodule
module R0_FIFO_8(input wr_clk_i,wr_en_i,input [127:0] wdata,input a_rst_i,rd_clk_i,rd_en_i,
 output [7:0] rdata,output prog_full_o,empty_o,almost_empty_o);
 assign rdata=0;assign prog_full_o=0;assign empty_o=1;assign almost_empty_o=1;
endmodule
