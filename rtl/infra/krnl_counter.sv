/******************************************************************************
 * Copyright (C) 2024, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Joshua Monson <joshmonson@microsoft.com>
 * @author	Dario Korolija <dario.korolija@amd.com>
 *****************************************************************************/

module krnl_counter  #(
  int unsigned C_WIDTH,
  logic [C_WIDTH-1:0] C_INIT = '0
)
(
  input  logic               aclk,
  input  logic               clken,
  input  logic               aresetn,
  input  logic               load,
  input  logic               incr,
  input  logic               decr,
  input  logic [C_WIDTH-1:0] load_value,
  output logic [C_WIDTH-1:0] count,
  output logic               is_zero
);
`default_nettype none

  localparam [C_WIDTH-1:0] LP_ZERO = {C_WIDTH{1'b0}};
  localparam [C_WIDTH-1:0] LP_ONE = {{C_WIDTH-1{1'b0}},1'b1};
  localparam [C_WIDTH-1:0] LP_MAX = {C_WIDTH{1'b1}};

  logic [C_WIDTH-1:0] count_r = C_INIT;
  logic   is_zero_r = (C_INIT == LP_ZERO);

  assign count = count_r;

  always_ff @(posedge aclk) begin
    if (~aresetn) begin
      count_r <= C_INIT;
    end
    else if (clken) begin
      if (load) begin
        count_r <= load_value;
      end
      else if (incr & ~decr) begin
        count_r <= count_r + 1'b1;
      end
      else if (~incr & decr) begin
        count_r <= count_r - 1'b1;
      end
      else
        count_r <= count_r;
    end
  end

  assign is_zero = is_zero_r;

   always_ff @(posedge aclk) begin
    if (~aresetn) begin
      is_zero_r <= (C_INIT == LP_ZERO);
    end
    else if (clken) begin
      if (load) begin
        is_zero_r <= (load_value == LP_ZERO);
      end
      else begin
        is_zero_r <= incr ^ decr ? (decr && (count_r == LP_ONE)) || (incr && (count_r == LP_MAX)) : is_zero_r;
      end
    end
    else begin
      is_zero_r <= is_zero_r;
    end
  end


`default_nettype wire
endmodule : krnl_counter
