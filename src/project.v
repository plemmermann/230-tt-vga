/*
 * Copyright (c) 2026 PAUL B. LEMMERMANN
 * SPDX-License-Identifier: Apache-2.0
 */

/* All code is hand written, except for the module declaration and code
* otherwise marked as such. Claude did help with debugging some handwritten
* code */
`default_nettype none

module tt_um_vga_plemmermann (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

// START PULL from Tiny Tapeout VGA Playground
  wire hsync;
  wire vsync;
  wire [1:0] R;
  wire [1:0] G;
  wire [1:0] B;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
  //assign uo_out = ui_in;
 
  // END PULL

  wire video_active;

  wire fast_mode;
  assign fast_mode = ui_in[0];
  wire on_corner;

  assign uio_out = 8'b0; //unused pins are zeroed
  assign uio_oe  = 8'b0;

  wire [3:0] dir; // up, down, left, right
  assign dir = {ui_in[6], ui_in[5], ui_in[7], ui_in[4]};

  hvsync_generator U1(clk, ~rst_n, hsync, vsync, pix_x, pix_y, video_active);

  // --- AI-generated (Claude): initials overlay ---------------------------
  // vga_draw now drives box_R/G/B; initials are drawn on top of the box.
  wire [1:0] box_R, box_G, box_B;
  wire text_pixel;

  // module instantiation
  vga_draw U2(clk, ~rst_n, pix_x, pix_y, dir, fast_mode, video_active, box_R, box_G, box_B, on_corner);
  initials_rom U3(pix_x, pix_y, text_pixel);

  // Priority: blanking > initials (white) > box
  /* L-MAN: if the video isn't active, blank the pixel. If the video 
  * is active, display the name in white text first (if on a pixel which
  * writes the name, otherwise, display the box. pbl */
  assign R = (!video_active) ? 2'b00 : ((text_pixel) ? 2'b11 : box_R);
  assign G = (!video_active) ? 2'b00 : ((text_pixel) ? 2'b11 : box_G);
  assign B = (!video_active) ? 2'b00 : ((text_pixel | on_corner) ? 2'b11 : box_B); // If the logo is on the corner, turn the background blue!
  // --- end AI-generated ----------------------------------------------------

  // List all unused inputs to prevent warnings
  wire _unused = &{ena, clk, rst_n, 1'b0};

endmodule

// Inspired by the same module from VGA Playground, not copied.
module hvsync_generator(
	input wire clk,
	input wire reset,
	output reg hsync,
	output reg vsync,
	output reg [9:0] xpos, // which pixel the "electron gun" is scanning in x,y directions
	output reg [9:0] ypos, // ^
	output wire video_active // outputs high when there should be visible output
);

  // http://microvga.com/vga-timing/640x480@60Hz
  always @(posedge clk or posedge reset) begin
    if (reset) begin
      xpos <= 0;
      ypos <= 0;
      hsync <= 1'b1; // hsync and vsync are active low, so they need to be default at 1.
      vsync <= 1'b1;
    end
    else begin
	hsync <= ~((xpos >= 656) && (xpos < 752)); // timings to get VGA to run correctly
	vsync <= ~((ypos >= 490) && (ypos < 492));
	if (xpos == 799) begin //when it reaches the end of the horizontal VGA area
		xpos <= 0;
		if (ypos == 524) //when ypos reaches the end of the VGA vertical area
			ypos <= 0;
		else
			ypos <= ypos + 1;
	end
	else 
		xpos <= xpos + 1;
    end
  end 

  assign video_active = (xpos < 640) && (ypos < 480); // video is active if it's inside the visible screen region

endmodule

module vga_draw(
  input clk,
  input reset, 
  input [9:0] xpos, // xpos, ypos, which is the pixel that the "electron gun" is scanning
  input [9:0] ypos, // ^
  input [3:0] dir, // up, down, left, right
  input fast_mode, // fast_mode is the video input that moves the image at a faster speed
  input video_active, 
  output wire [1:0] R, // two bit color output
  output wire [1:0] G, 
  output wire [1:0] B,
  output on_corner
);

  wire up, down, left, right;
  assign up = dir[3];
  assign down = dir[2];
  assign left = dir[1];
  assign right = dir[0];

  wire ena;

  reg [9:0] x, y;
  reg [1:0] xvel, yvel;

  // Edge detection
  wire left_edge, top_edge, right_edge, bottom_edge;
  assign left_edge = (x == 0);
  assign top_edge = (y == 0);
  assign right_edge = (x == 576);
  assign bottom_edge = (y == 416);
  assign on_corner = (x == 0 && y == 0) | (x == 0 && y == 416) | (x == 576 && y == 0) | (x == 576 && y == 416); // If it's on any of the corners, just or them together.

  // Defining constants later used in the code
  parameter pos = 2'b10; 
  parameter neg = 2'b01; 
  parameter zero = 2'b00; 

  slow_pulse U2(clk, reset, fast_mode, 150_000, 50_000, ena); // Arbitrary timings that seem to work well

  always @(posedge clk or posedge reset) begin
      if (reset) begin
        x <= 320; // start somewhere in the middle of the screen
        y <= 240;
        xvel <= pos; // move rightwards by default
        yvel <= neg; // move downward by default (so, move "SE")
      end

      else if (ena) begin // ena is driven by a slower pulse so it doesn't go mach speed across the screen
        if (xvel == pos && x < 576) x <= x + 1; // move right until the image hits the right edge (image is 64x64. so we want to adjust for that
        if (xvel == neg && x > 0)   x <= x - 1; // move left until you hit the left edge
        if (yvel == neg && y < 416) y <= y + 1; // See above comments
        if (yvel == pos && y > 0)   y <= y - 1;
      end
      else begin
        if (left_edge) xvel <= pos; // if you hit the left edge, move right!
        else if (right_edge) xvel <= neg; // if you hit the right edge, move left!
        else if (left && (left ^ right)) xvel <= ((xvel == pos) ? zero : neg); // if only left is being pushed and xvel is positive, stop horizontal movement, otherwise, go negative
        else if (right && (left ^ right)) xvel <= ((xvel == neg) ? zero : pos); // ^, but with right
        else if (left && right) xvel <= zero; // if both left and right are pushed, set xvelocity to be zero!

        if (top_edge) yvel <= neg; // See above logic, but with vertical velocity
        else if (bottom_edge) yvel <= pos;
        else if (up && (up ^ down)) yvel <= ((yvel == neg) ? zero: pos);
        else if (down && (up ^ down)) yvel <= ((yvel == pos) ? zero: neg);
        else if (up && down) yvel <= zero;

      end
  end

  wire pixel;
  wire drawing_box = (xpos >= x) && (xpos < (x+64)) && (ypos >= y) && (ypos < (y+64)); // this goes high if we are drawing the 64x64 image.
  dvd_icon_rom DVD(xpos - x, ypos - y, drawing_box, pixel); // pull the image from the DVD rom.

  assign R = (video_active && drawing_box && pixel) ? 2'b11 : 2'b00; // if video is active, we are drawing the box, and dvd_icon_rom is drawing the DVD icon, pull red high!
  assign G = R; // Set R=G=B, drawing white
  assign B = R;

endmodule

module slow_pulse(
  input clk, 
  input reset,
  input fast_mode,
  input [24:0] terminal_cnt_slow, // There's a number it pulses at for slow mode
  input [24:0] terminal_cnt_fast, // There's a number to pulse at for fast mode
  output reg pulse //                ^ Slow must be a higher number than fast for it to work logically
);

  reg [24:0] q;

  always @(posedge clk or posedge reset) begin
    if (reset) begin
      q <= 0;
      pulse <= 0;
    end
    else if ((q == terminal_cnt_slow && ~fast_mode)|| (q == terminal_cnt_fast && fast_mode)) begin // count to the slow count if in slow mode, count to fast count if in fast mode
      q <= 0; 
      pulse <= 1;
    end
    else begin
      q <= q + 1;
      pulse <= 0;
    end
  end
endmodule

// --- AI-generated (Claude): initials ROM --------------------------------
// Draws "PBL" in the top-left corner. 8x8 font scaled x4 -> 32x32 px per
// letter, 128x32 px region. Power-of-2 scaling means indexing is just bit
// slicing of pix_x/pix_y (no comparators, subtractors or multipliers). 
//
// Comments after each nontrivial line are L-MAN's understanding of the code
// (with 'pbl' appended after the comment)
module initials_rom(
  input  wire [9:0] xpos,
  input  wire [9:0] ypos,
  output wire       pixel
);

  wire       in_region = (xpos[9:7] == 3'b0) && (ypos[9:5] == 5'b0); // x<128, y<32
  wire [4:0] col = xpos[6:2];  // essentially multiplying the number by 4, ignoring the first MSBs and truncating the LSBs less than 4 pbl
  wire [2:0] row = ypos[4:2];  // doing the same thing pbl

  reg [31:0] bits;             //  P    B    L   (blank)
  always @(*) begin
    case (row) //The rom describing my initials
      3'd0: bits = 32'h78_78_40_00; // .####... .####... .#...... ........
      3'd1: bits = 32'h44_44_40_00; // .#...#.. .#...#.. .#...... ........
      3'd2: bits = 32'h44_44_40_00; // .#...#.. .#...#.. .#...... ........
      3'd3: bits = 32'h78_78_40_00; // .####... .####... .#...... ........
      3'd4: bits = 32'h40_44_40_00; // .#...... .#...#.. .#...... ........
      3'd5: bits = 32'h40_44_40_00; // .#...... .#...#.. .#...... ........
      3'd6: bits = 32'h40_78_7C_00; // .#...... .####... .#####.. ........

      default: bits = 32'h00_00_00_00; //otherwise, don't display anything! pbl
    endcase
  end

  assign pixel = in_region && bits[31 - col]; // if it's in the region and a valid pixel, display it!. [31 - col] ensures it displays from left to right. pbl

endmodule
// --- end AI-generated ----------------------------------------------------

module dvd_icon_rom( // Fully handwritten, with inspiration of the AI generated code above.
	input wire [9:0] xpos,
	input wire [9:0] ypos,
	input wire active,
	output wire pixel
);
	wire [7:0] col = xpos[7:0];
	wire [7:0] row = ypos[7:0];

        reg [63:0] bits;

	always @(*) begin
		case (row) // DVD ROM Hex generated by Claude
	      6'd6:  bits = 64'h3FE0_0380_01DF_F000;
	      6'd7:  bits = 64'h3FFC_0380_01DF_FE00;
	      6'd8:  bits = 64'h3FFE_0380_01DF_FF00;
	      6'd9:  bits = 64'h3FFF_83C0_03DF_FFC0;
	      6'd10: bits = 64'h3C1F_C3C0_03DE_0FE0;
	      6'd11: bits = 64'h3C07_E3E0_07DE_03F0;
	      6'd12: bits = 64'h3C03_E3E0_07DE_01F0;
	      6'd13: bits = 64'h3C01_F1E0_079E_00F8;
	      6'd14: bits = 64'h3C00_F1F0_0F9E_0078;
	      6'd15: bits = 64'h3C00_F9F0_0F9E_007C;
	      6'd16: bits = 64'h3C00_78F0_0F1E_003C;
	      6'd17: bits = 64'h3C00_78F8_1F1E_003C;
	      6'd18: bits = 64'h3C00_78F8_1F1E_003C;
	      6'd19: bits = 64'h3C00_7878_1E1E_003C;
	      6'd20: bits = 64'h3C00_787C_3E1E_003C;
	      6'd21: bits = 64'h3C00_783C_3C1E_003C;
	      6'd22: bits = 64'h3C00_783C_3C1E_003C;
	      6'd23: bits = 64'h3C00_783E_7C1E_003C;
	      6'd24: bits = 64'h3C00_F81E_781E_007C;
	      6'd25: bits = 64'h3C00_F01E_781E_0078;
	      6'd26: bits = 64'h3C01_F01F_F81E_00F8;
	      6'd27: bits = 64'h3C03_E00F_F01E_01F0;
	      6'd28: bits = 64'h3C07_E00F_F01E_03F0;
	      6'd29: bits = 64'h3C1F_C00F_F01E_0FE0;
	      6'd30: bits = 64'h3FFF_8007_E01F_FFC0;
	      6'd31: bits = 64'h3FFE_0007_E01F_FF00;
	      6'd32: bits = 64'h3FFC_0007_E01F_FE00;
	      6'd33: bits = 64'h3FE0_0003_C01F_F000;
	      6'd40: bits = 64'h0000_03FF_FFC0_0000;
	      6'd41: bits = 64'h0001_FFFF_FFFF_8000;
	      6'd42: bits = 64'h003F_FFFF_FFFF_FC00;
	      6'd43: bits = 64'h01FF_FFFF_FFFF_FF80;
	      6'd44: bits = 64'h07FF_FFFF_FFFF_FFE0;
	      6'd45: bits = 64'h0FFF_FFFF_FFFF_FFF0;
	      6'd46: bits = 64'h1FFF_FFE0_07FF_FFF8;
	      6'd47: bits = 64'h3FFF_FF80_01FF_FFFC;
	      6'd48: bits = 64'h3FFF_FF80_01FF_FFFC;
	      6'd49: bits = 64'h1FFF_FFE0_07FF_FFF8;
	      6'd50: bits = 64'h0FFF_FFFF_FFFF_FFF0;
	      6'd51: bits = 64'h07FF_FFFF_FFFF_FFE0;
	      6'd52: bits = 64'h01FF_FFFF_FFFF_FF80;
	      6'd53: bits = 64'h003F_FFFF_FFFF_FC00;
	      6'd54: bits = 64'h0001_FFFF_FFFF_8000;
	      6'd55: bits = 64'h0000_03FF_FFC0_0000;
	      default: bits = 64'h0;
		endcase
	end
	  assign pixel = active && bits[63 - col]; // display it the proper way, like above.
endmodule
