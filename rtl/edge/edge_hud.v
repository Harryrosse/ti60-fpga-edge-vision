`timescale 1ns/1ps
module edge_hud(
 input [11:0] x,y,input [2:0] mode,input [10:0] threshold,
 input median_en,freeze,test_pattern,canny_ready,canny_busy,ddr_ok,cam_config,
 input [2:0] shape,output reg foreground,background
);
 reg [7:0] ch;
 reg [34:0] glyph;
 reg [63:0] label;
 reg [11:0] rem1000,rem100;
 reg [3:0] thousands,hundreds,tens,ones;
 wire [5:0] col=x/12;
 wire [2:0] px=(x%12)/2;
 wire [3:0] py=(y%18)/2;
 always @* begin
   thousands=(threshold>=1000)?1:0;
   rem1000=threshold-thousands*1000;
   hundreds=rem1000/100;rem100=rem1000-hundreds*100;
   tens=rem100/10;ones=rem100-tens*10;
   case(mode)
    0:label="SPLIT   ";1:label="SOBEL   ";2:label="OVERLAY ";3:label="CANNY   ";
    4:label="RGB     ";5:label="GRAY    ";6:label="MEDIAN  ";default:label="SHAPE   ";
   endcase
   ch=" ";background=(x<600)&&(y<36);foreground=0;
   if(y<18) begin
     case(col)
       0:ch="M";1:ch="O";2:ch="D";3:ch="E";
       5,6,7,8,9,10,11,12:ch=label[(12-col)*8+:8];
       14:ch="T";15:ch="H";16:ch="R";
       18:ch="0"+thousands;19:ch="0"+hundreds;20:ch="0"+tens;21:ch="0"+ones;
       23:ch="M";24:ch=median_en?"1":"0";
       26:ch="F";27:ch=freeze?"1":"0";
       29:ch="T";30:ch=test_pattern?"1":"0";
       default:ch=" ";
     endcase
   end else begin
     case(shape)
       1:label="CIRCLE  ";2:label="RECT    ";3:label="SQUARE  ";
       4:label="TRIANGLE";5:label="STAR    ";default:label="UNKNOWN ";
     endcase
     case(col)
       0:ch="S";1:ch="H";2:ch="A";3:ch="P";4:ch="E";
       6,7,8,9,10,11,12,13:ch=label[(13-col)*8+:8];
       15:ch="C";16:ch="R";17:ch=canny_ready?"1":"0";
       19:ch="B";20:ch=canny_busy?"1":"0";
       22:ch="D";23:ch="D";24:ch="R";25:ch=ddr_ok?"1":"0";
       27:ch="I";28:ch="2";29:ch="C";30:ch=cam_config?"1":"0";
       default:ch=" ";
     endcase
   end
   case(ch)
     "0":glyph=35'b01110_10001_10011_10101_11001_10001_01110;
     "1":glyph=35'b00100_01100_00100_00100_00100_00100_01110;
     "2":glyph=35'b01110_10001_00001_00010_00100_01000_11111;
     "3":glyph=35'b11110_00001_00001_01110_00001_00001_11110;
     "4":glyph=35'b00010_00110_01010_10010_11111_00010_00010;
     "5":glyph=35'b11111_10000_10000_11110_00001_00001_11110;
     "6":glyph=35'b01110_10000_10000_11110_10001_10001_01110;
     "7":glyph=35'b11111_00001_00010_00100_01000_01000_01000;
     "8":glyph=35'b01110_10001_10001_01110_10001_10001_01110;
     "9":glyph=35'b01110_10001_10001_01111_00001_00001_01110;
     "A":glyph=35'b01110_10001_10001_11111_10001_10001_10001;
     "B":glyph=35'b11110_10001_10001_11110_10001_10001_11110;
     "C":glyph=35'b01111_10000_10000_10000_10000_10000_01111;
     "D":glyph=35'b11110_10001_10001_10001_10001_10001_11110;
     "E":glyph=35'b11111_10000_10000_11110_10000_10000_11111;
     "F":glyph=35'b11111_10000_10000_11110_10000_10000_10000;
     "G":glyph=35'b01111_10000_10000_10111_10001_10001_01111;
     "H":glyph=35'b10001_10001_10001_11111_10001_10001_10001;
     "I":glyph=35'b01110_00100_00100_00100_00100_00100_01110;
     "K":glyph=35'b10001_10010_10100_11000_10100_10010_10001;
     "L":glyph=35'b10000_10000_10000_10000_10000_10000_11111;
     "M":glyph=35'b10001_11011_10101_10101_10001_10001_10001;
     "N":glyph=35'b10001_11001_10101_10011_10001_10001_10001;
     "O":glyph=35'b01110_10001_10001_10001_10001_10001_01110;
     "P":glyph=35'b11110_10001_10001_11110_10000_10000_10000;
     "Q":glyph=35'b01110_10001_10001_10001_10101_10010_01101;
     "R":glyph=35'b11110_10001_10001_11110_10100_10010_10001;
     "S":glyph=35'b01111_10000_10000_01110_00001_00001_11110;
     "T":glyph=35'b11111_00100_00100_00100_00100_00100_00100;
     "U":glyph=35'b10001_10001_10001_10001_10001_10001_01110;
     "V":glyph=35'b10001_10001_10001_10001_10001_01010_00100;
     "W":glyph=35'b10001_10001_10001_10101_10101_10101_01010;
     "Y":glyph=35'b10001_10001_01010_00100_00100_00100_00100;
     default:glyph=0;
   endcase
   if(background&&px<5&&py<7) foreground=glyph[34-py*5-px];
 end
endmodule
