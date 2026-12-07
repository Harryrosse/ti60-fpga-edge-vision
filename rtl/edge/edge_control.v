`timescale 1ns/1ps
// Short K1: threshold +8, short K2: threshold -8.
// Long K1: next display mode, long K2: freeze/unfreeze DDR read buffer.
module edge_control #(parameter CLK_HZ=74400000,BAUD=115200,
 parameter DEBOUNCE=CLK_HZ/100,LONG_TICKS=CLK_HZ*3/4)(
 input clk,rst,input [1:0] key_n,input uart_rx,vs_i,
 output reg [10:0] threshold,output reg [2:0] mode,
 output reg median_en,freeze,test_pattern,output wire uart_tx
);
 (* async_reg="true" *) reg [1:0] ks0,ks1;
 (* async_reg="true" *) reg rx0,rx1;
 reg [1:0] stable;
 reg [26:0] debounce[0:1],held[0:1];
 reg [1:0] long_sent;
 reg [10:0] pending_threshold;
 reg [2:0] pending_mode;
 reg pending_median,pending_freeze,pending_test,vs_d;
 localparam BIT_TICKS=CLK_HZ/BAUD;
 reg [15:0] rx_timer;
 reg [3:0] rx_state;
 reg [7:0] rx_byte;
 reg byte_valid;
 // TX echoes a received command, useful for checking cable and baud rate.
 reg [9:0] tx_shift;
 reg [3:0] tx_left;
 reg [15:0] tx_timer;
 assign uart_tx=(tx_left!=0)?tx_shift[0]:1'b1;
 integer i;
 always @(posedge clk) begin
   if(rst) begin
     ks0<=3;ks1<=3;stable<=3;long_sent<=0;
     for(i=0;i<2;i=i+1) begin debounce[i]<=0;held[i]<=0;end
     pending_threshold<=160;pending_mode<=0;pending_median<=1;pending_freeze<=0;pending_test<=0;
     threshold<=160;mode<=0;median_en<=1;freeze<=0;test_pattern<=0;vs_d<=0;
   end else begin
     ks0<=key_n;ks1<=ks0;vs_d<=vs_i;
     for(i=0;i<2;i=i+1) begin
       if(ks1[i]==stable[i]) debounce[i]<=0;
       else if(debounce[i]>=DEBOUNCE-1) begin
         stable[i]<=ks1[i];debounce[i]<=0;
         if(ks1[i]) begin
           if(!long_sent[i]) begin
             if(i==0) pending_threshold<=(pending_threshold<1016)?pending_threshold+8:1023;
             else pending_threshold<=(pending_threshold>16)?pending_threshold-8:8;
           end
           held[i]<=0;long_sent[i]<=0;
         end
       end else debounce[i]<=debounce[i]+1'b1;
       if(!stable[i]&&!long_sent[i]) begin
         if(held[i]>=LONG_TICKS-1) begin
           long_sent[i]<=1;
           if(i==0) pending_mode<=(pending_mode==7)?0:pending_mode+1'b1;
           else pending_freeze<=!pending_freeze;
         end else held[i]<=held[i]+1'b1;
       end
     end
     if(byte_valid) begin
       case(rx_byte)
         8'h2b: pending_threshold<=(pending_threshold<1016)?pending_threshold+8:1023;
         8'h2d: pending_threshold<=(pending_threshold>16)?pending_threshold-8:8;
         8'h30,8'h31,8'h32,8'h33,8'h34,8'h35,8'h36,8'h37: pending_mode<=rx_byte-8'h30;
         8'h6d,8'h4d: pending_median<=!pending_median;
         8'h66,8'h46: pending_freeze<=!pending_freeze;
         8'h74,8'h54: pending_test<=!pending_test;
         8'h72,8'h52: begin pending_threshold<=160;pending_mode<=0;
           pending_median<=1;pending_freeze<=0;pending_test<=0;end
         default: begin end
       endcase
     end
     // Apply controls during vertical blanking, with no partial-frame switch.
     if(vs_d&&!vs_i) begin
       threshold<=pending_threshold;mode<=pending_mode;
       median_en<=pending_median;freeze<=pending_freeze;test_pattern<=pending_test;
     end
   end
 end
 always @(posedge clk) begin
   if(rst) begin rx0<=1;rx1<=1;rx_state<=0;rx_timer<=0;rx_byte<=0;byte_valid<=0;
     tx_shift<=10'h3ff;tx_left<=0;tx_timer<=0;
   end else begin
     rx0<=uart_rx;rx1<=rx0;byte_valid<=0;
     if(rx_state==0) begin
       if(!rx1) begin rx_state<=1;rx_timer<=BIT_TICKS/2-1;end
     end else if(rx_timer!=0) rx_timer<=rx_timer-1'b1;
     else begin
       rx_timer<=BIT_TICKS-1;
       if(rx_state==1) begin if(!rx1) rx_state<=2;else rx_state<=0;end
       else if(rx_state<=9) begin rx_byte[rx_state-2]<=rx1;rx_state<=rx_state+1'b1;end
       else begin byte_valid<=rx1;rx_state<=0;end
     end
     if(tx_left==0) begin
       if(byte_valid) begin tx_shift<={1'b1,rx_byte,1'b0};tx_left<=10;tx_timer<=BIT_TICKS-1;end
     end else if(tx_timer==0) begin
       tx_shift<={1'b1,tx_shift[9:1]};tx_left<=tx_left-1'b1;tx_timer<=BIT_TICKS-1;
     end else tx_timer<=tx_timer-1'b1;
   end
 end
endmodule
