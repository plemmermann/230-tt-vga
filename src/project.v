/*
 * Copyright (c) 2026 PAUL B. LEMMERMANN
 * SPDX-License-Identifier: Apache-2.0
 */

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
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
  //assign uo_out = ui_in;
 
  // END PULL

  wire fast_mode;
  assign fast_mode = ui_in[0];

  assign uio_out = 8'b0;
  assign uio_oe  = 8'b0;

  wire [3:0] dir; // up, down, left, right
  assign dir = {ui_in[6], ui_in[5], ui_in[7], ui_in[4]};
  hvsync_generator U1(clk, ~rst_n, hsync, vsync, pix_x, pix_y, video_active);
  //vga_draw U2(clk, ~rst_n, pix_x, pix_y, dir, fast_mode, video_active, R, G, B);
  assign R = (video_active && pix_x[0]) ? 2'b11 : 2'b00;
  assign G = (video_active && pix_y[0]) ? 2'b11 : 2'b00;
  assign B = 2'b00;
  
  // List all unused inputs to prevent warnings
  //wire _unused = &{ena, clk, rst_n, 1'b0};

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
	vsync <= ~((ypos >= 490) && (xpos < 492));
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

  slow_pulse U2(clk, reset, fast_mode, 4_300_000, 2_150_000, ena);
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
  assign G = 2'b00;
  assign B = 2'b00;

  assign video_active = (xpos < 640) && (ypos < 480);

endmodule

module slow_pulse(
  input clk, 
  input reset,
  input fast_mode,
  input [24:0] terminal_cnt_slow,
  input [24:0] terminal_cnt_fast,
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
