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

  wire color_mode;
  assign color_mode = ui_in[1];

  assign uio_out = 8'b0;
  assign uio_oe  = 8'b0;

  wire [3:0] dir; // up, down, left, right
  assign dir = {ui_in[6], ui_in[5], ui_in[7], ui_in[4]};

  hvsync_generator U1(clk, 1'b0, hsync, vsync, pix_x, pix_y, video_active);

  // --- AI-generated (Claude): initials overlay ---------------------------
  // vga_draw now drives box_R/G/B; initials are drawn on top of the box.
  wire [1:0] box_R, box_G, box_B;
  wire text_pixel;

  vga_draw U2(clk, ~rst_n, pix_x, pix_y, dir, color_mode, fast_mode, video_active, box_R, box_G, box_B);
  initials_rom U3(pix_x, pix_y, text_pixel);

  // Priority: blanking > initials (white) > box
  /* L-MAN: if the video isn't active, blank the pixel. If the video 
  * is active, display the name in white text first, otherwise, display 
  * the box. */
  assign R = (!video_active) ? 2'b00 : ((text_pixel) ? 2'b11 : box_R);
  assign G = (!video_active) ? 2'b00 : ((text_pixel) ? 2'b11 : box_G);
  assign B = (!video_active) ? 2'b00 : ((text_pixel) ? 2'b11 : box_B);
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
	output reg [9:0] xpos,
	output reg [9:0] ypos,
	output wire video_active
);

  // http://microvga.com/vga-timing/640x480@60Hz
  always @(posedge clk or posedge reset) begin
    if (reset) begin
      xpos <= 0;
      ypos <= 0;
      hsync <= 1'b1;
      vsync <= 1'b1;
    end
    else begin
	hsync <= ~((xpos >= 656) && (xpos < 752));
	vsync <= ~((ypos >= 490) && (ypos < 492));
	if (xpos == 799) begin
		xpos <= 0;
		if (ypos == 524)
			ypos <= 0;
		else
			ypos <= ypos + 1;
	end
	else 
		xpos <= xpos + 1;
    end
  end 

  assign video_active = (xpos < 640) && (ypos < 480);

endmodule

module vga_draw(
  input clk,
  input reset, 
  input [9:0] xpos,
  input [9:0] ypos,
  input [3:0] dir, // up, down, left, right
  input color_mode,
  input fast_mode,
  input video_active,
  output wire [1:0] R,
  output wire [1:0] G, 
  output wire [1:0] B
);

  wire up, down, left, right;
  assign up = dir[3];
  assign down = dir[2];
  assign left = dir[1];
  assign right = dir[0];

  wire ena;

  reg [9:0] x, y;
  reg [1:0] xvel, yvel;

  parameter pos = 2'b10; 
  parameter neg = 2'b01; 
  parameter zero = 2'b00; 

  slow_pulse U2(clk, reset, fast_mode, 600_000, 50_000, ena);
  always @(*) begin
    xvel = zero;
    yvel = zero;

    if (up && !down)
        yvel = pos;
    else if (down && !up)
        yvel = neg;

    if (left && !right)
        xvel = neg;
    else if (right && !left)
        xvel = pos;

    end

  always @(posedge clk or posedge reset) begin
      if (reset) begin
        x <= 320;
        y <= 240;
      end
      else if (ena) begin
        if (xvel == pos && x < 576) begin
          x <= x + 1;
        end
        if (xvel == neg && x > 0) begin
          x <= x - 1;
        end
        if (yvel == neg && y < 416) begin
          y <= y + 1;
        end
        if (yvel == pos && y > 0) begin
          y <= y - 1;
        end
      end
  end

  wire drawing_box = (xpos >= x) && (xpos < (x+64)) && (ypos >= y) && (ypos < (y+64));

  assign R = (video_active && drawing_box) ? 2'b11 : 2'b00;

  assign G = R & (color_mode ? 2'b00 : 2'b11);
  assign B = R & (color_mode ? 2'b00 : 2'b11);

endmodule

module slow_pulse(
  input clk, 
  input reset,
  input fast_mode,
  input [24:0] terminal_cnt_slow, // There's a number it pulses at for slow mode
  input [24:0] terminal_cnt_fast, // There's a number to pulse at for fast mode
  output reg pulse
);

  reg [24:0] q;

  always @(posedge clk or posedge reset) begin
    if (reset) begin
      q <= 0;
      pulse <= 0;
    end
    else if ((q == terminal_cnt_slow && ~fast_mode)|| (q == terminal_cnt_fast && fast_mode)) begin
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
module initials_rom(
  input  wire [9:0] xpos,
  input  wire [9:0] ypos,
  output wire       pixel
);

  wire       in_region = (xpos[9:7] == 3'b0) && (ypos[9:5] == 5'b0); // x<128, y<32
  wire [4:0] col = xpos[6:2];  // essentially multiplying the number by 4, ignoring the first MSBs and truncating the LSBs less than 4
  wire [2:0] row = ypos[4:2];  // doing the same thing

  reg [31:0] bits;             //  P    B    L   (blank)
  always @(*) begin
    case (row) //The rom describing my initials
      3'd0: bits = 32'h78_78_40_00;
      3'd1: bits = 32'h44_44_40_00;
      3'd2: bits = 32'h44_44_40_00;
      3'd3: bits = 32'h78_78_40_00;
      3'd4: bits = 32'h40_44_40_00;
      3'd5: bits = 32'h40_44_40_00;
      3'd6: bits = 32'h40_78_7C_00;
      default: bits = 32'h00_00_00_00; //otherwise, don't display anything!
    endcase
  end

  // ~col == 31-col, so the bitmap reads left-to-right as written above
  assign pixel = in_region && bits[~col]; // if it's in the region and a valid pixel, display it!, and also flip the direction of the letters.

endmodule
// --- end AI-generated ----------------------------------------------------
