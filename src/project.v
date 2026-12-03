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
  // END PULL
  
  // List all unused inputs to prevent warnings
  //wire _unused = &{ena, clk, rst_n, 1'b0};

endmodule

// Inspired by the same module from VGA Playground, not copied.
module hvsync_generator(
	input wire clk,
	input wire reset,
	output reg hsync,
	output reg vsync,
	output reg [0:9] xpos,
	output reg [0:8] ypos,
  output reg video_active
);

  // http://microvga.com/vga-timing/640x480@60Hz
  always @(posedge clk or posedge reset) begin
    if (reset) begin
      xpos <= 0;
      ypos <= 0;
    end
    if (xpos == 799) begin
      xpos <= 0;
      ypos <= ypos + 1;
    end
    if (ypos == 524) begin
      ypos <= 0;
    end
  end 

  assign video_active = (xpos < 640) && (ypos < 480);
  assign hsync = ~((xpos >= 656) && (xpos <= 752));
  assign vsync = ~((ypos >= 490) && (xpos =< 492));


endmodule
