`timescale 1ns/1ps
// Exercise the actual English HUD and Chinese glyph ROM for all result codes.
module tb_shape_labels;
 reg [11:0] x=0,y=0;
 reg [2:0] shape=0;
 wire hf,hb,cf,cb;
 edge_hud hud(x,y,3'd7,11'd160,1'b1,1'b0,1'b0,1'b0,1'b0,1'b1,1'b1,shape,hf,hb);
 edge_shape_caption caption(.x(x),.y(y),.enable(1'b1),.shape(shape),.foreground(cf),.background(cb));
 integer fileout,s,px,py,count;
 reg [23:0] rgb;
 initial begin
   fileout=$fopen("sim/preview_shape_labels.ppm","wb");
   $fwrite(fileout,"P6\n640 480\n255\n");
   for(s=0;s<6;s=s+1) begin
     shape=s;count=0;
     for(py=0;py<80;py=py+1) begin
       for(px=0;px<640;px=px+1) begin
         x=px;y=py;#1;
         if((^{hf,hb,cf,cb})===1'bx) $fatal(1,"Unknown label output: code %0d",s);
         if(cf) count=count+1;
         rgb=(hf||cf)?24'hffff60:(hb||cb)?24'h14243c:24'h202830;
         $fwrite(fileout,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
       end
     end
     if(count<100) $fatal(1,"Missing Chinese caption code %0d: %0d pixels",s,count);
   end
   $fclose(fileout);
   $display("PASS shape_labels: UNKNOWN and five class codes render Chinese captions and English HUD without unknown pixels; preview_shape_labels.ppm");
   $finish;
 end
endmodule
