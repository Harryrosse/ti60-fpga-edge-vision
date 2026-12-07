`timescale 1ns/1ps
module tb_sensor_i2c;
 reg clk=0;always #5 clk=~clk;
 reg rst_n=0;wire scl,sda_o,sda_oe,done;wire [7:0] index;
 wire [31:0] config_data=(index==0)?32'h60010301:32'h60010001;
 tri1 sda;reg slave_pull=0;
 assign sda=sda_oe?sda_o:1'bz;
 assign sda=slave_pull?1'b0:1'bz;
 i2c_timing_ctrl_reg16_dat8_wronly #(.CLK_FREQ(1000000),.I2C_FREQ(10000),.STARTUP_CYCLES(200),.RESET_CYCLES(1000)) dut(
   clk,rst_n,scl,sda,sda_o,sda_oe,8'd2,index,config_data,done);
 integer cycle=0;always @(posedge clk) cycle=cycle+1;
 integer bits=0,bytes=0,attempts=0,nack_byte=3,scenario,guard;
 integer starts[0:15],stops[0:15];reg [31:0] messages[0:15];
 reg active=0,absent=0;reg [7:0] shift=0;reg [31:0] message=0;
 // Sample after combinational OE/SCL delta cycles have settled.
 always @(negedge sda) begin #1; if(rst_n&&scl) begin
   active=1;bits=0;bytes=0;shift=0;message=0;starts[attempts]=cycle;
 end end
 always @(posedge scl) if(rst_n&&active&&bytes<4) begin
   if(bits<8) begin shift={shift[6:0],sda};bits=bits+1;end
   else begin message={message[23:0],shift};bits=0;bytes=bytes+1;end
 end
 always @(negedge scl) begin
   slave_pull=rst_n&&active&&bits==8&&!absent&&!(attempts==0&&bytes==nack_byte);
 end
 always @(posedge sda) begin #1; if(rst_n&&scl&&active) begin
   if(bytes!=4) $fatal(1,"I2C malformed transaction: %0d bytes",bytes);
   messages[attempts]=message;stops[attempts]=cycle;attempts=attempts+1;active=0;
 end end
 task reset_case;
   begin
     rst_n=0;slave_pull=0;active=0;attempts=0;
     repeat(5) @(negedge clk);rst_n=1;
   end
 endtask
 initial begin
   for(scenario=0;scenario<4;scenario=scenario+1) begin
     nack_byte=scenario;absent=0;reset_case;
     guard=0;
     while(!done&&guard<20000) begin @(negedge clk);guard=guard+1;end
     if(!done||attempts!=3) $fatal(1,"I2C NACK byte %0d was not retried: attempts=%0d index=%0d",scenario,attempts,index);
     if(messages[0]!==32'h60010301||messages[1]!==32'h60010301||messages[2]!==32'h60010001)
       $fatal(1,"I2C retry changed register/data or advanced early");
     if(starts[2]-stops[1]<1000) $fatal(1,"Missing reset settling interval");
   end
   absent=1;reset_case;
   repeat(12000) @(negedge clk);
   if(done||index!=0||attempts<2) $fatal(1,"Absent sensor falsely configured");
   $display("PASS sensor I2C: external bus model, retry on all four NACK positions, 0x0103 reset settling, absent sensor never reports done");
   $finish;
 end
 initial begin #2000000;$fatal(1,"I2C test timeout");end
endmodule
