// -------------------------------------------------------------------------------------------------
// Copyright (C) 2023 Advanced Micro Devices, Inc
// SPDX-License-Identifier: MIT
// ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- --
`timescale 1ns / 1ps

module ADCRAMcapture #(parameter DWIDTH = 32, parameter MEM_SIZE_BYTES = 4096, parameter CAPTURE_DELAY = 1) (
  // BRAM Interface
  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A DIN" *)
  (* X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL, READ_WRITE_MODE WRITE, MEM_SIZE 1024, MEM_WIDTH 32" *)
  output reg [DWIDTH-1:0] bram_wdata, // Data In Bus (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A WE" *)
  output reg [DWIDTH/8-1:0] bram_we, // Byte Enables (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A EN" *)
  output reg bram_en, // Chip Enable Signal (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A DOUT" *)
  input wire [DWIDTH-1:0] bram_rdata, // Data Out Bus (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A ADDR" *)
  output reg [31:0] bram_addr, // Address Signal (required)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A CLK" *)
  output wire bram_clk, // Clock Signal (required)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A RST" *)
  output wire bram_rst, // Reset Signal (required)

  // Clock and Reset
  (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 axis_clk CLK" *)
  (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF S_AXIS_I:S_AXIS_Q, ASSOCIATED_RESET axis_aresetn" *)
  input wire axis_clk,
  (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 axis_aresetn RST" *)
  input  wire              axis_aresetn,
  
  // S_AXIS_I 16-bit AXI Stream Interface
  (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_I TDATA" *)
  input  wire [(DWIDTH/2)-1:0] S_AXIS_I_tdata,
  (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_I TREADY" *)
  output wire                  S_AXIS_I_tready,
  (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_I TVALID" *)
  input  wire                  S_AXIS_I_tvalid,
  
  // S_AXIS_Q 16-bit AXI Stream Interface
  (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_Q TDATA" *)
  input  wire [(DWIDTH/2)-1:0] S_AXIS_Q_tdata,
  (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_Q TREADY" *)
  output wire                  S_AXIS_Q_tready,
  (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_Q TVALID" *)
  input  wire                  S_AXIS_Q_tvalid,

  // Trigger
  input  wire trig_cap 
);

  // Constants
  localparam ADDR_INC = DWIDTH/8;
  localparam CAP_SIZE = MEM_SIZE_BYTES;
  localparam TRIGCAP_HI = CAPTURE_DELAY + 1;
  
  // Registers
  (* ASYNC_REG="TRUE" *) reg [TRIGCAP_HI:0] trig_cap_p = 0;
  reg [15:0] i_data_reg, q_data_reg;
  reg i_valid_reg, q_valid_reg;
  wire both_valid;
  
  // Assign static signals
  assign bram_clk = axis_clk;
  assign bram_rst = ~axis_aresetn;
  
  // Ready signals - always ready to accept data
  assign S_AXIS_I_tready = 1'b1;
  assign S_AXIS_Q_tready = 1'b1;
  
  // Edge detection for trigger
  assign trig_cap_posedge = ~trig_cap_p[TRIGCAP_HI] & trig_cap_p[TRIGCAP_HI-1];
  
  // Check if both streams have valid data
  assign both_valid = i_valid_reg & q_valid_reg;
 
  // Synchronize trigger to axis_clk domain and shift register for delay and rising edge detection
  always @(posedge axis_clk) begin
    if (~axis_aresetn) begin
      trig_cap_p <= 0;
    end else begin
      trig_cap_p <= {trig_cap_p[TRIGCAP_HI-1:0], trig_cap};
    end
  end
  
  // Register input data
  always @(posedge axis_clk) begin
    if (~axis_aresetn) begin
      i_data_reg <= 0;
      q_data_reg <= 0;
      i_valid_reg <= 0;
      q_valid_reg <= 0;
    end else begin
      // Register data when valid
      if (S_AXIS_I_tvalid) begin
        i_data_reg <= S_AXIS_I_tdata;
        i_valid_reg <= 1'b1;
      end
      
      if (S_AXIS_Q_tvalid) begin
        q_data_reg <= S_AXIS_Q_tdata;
        q_valid_reg <= 1'b1;
      end
      
      // Clear valid flags when both streams are valid and we write to BRAM
      if (both_valid && bram_en) begin
        i_valid_reg <= 0;
        q_valid_reg <= 0;
      end
    end
  end

  //BRAM Port B address control
  always @(posedge axis_clk) begin
    bram_wdata <= {i_data_reg, q_data_reg};  // pipline registers for in data to bram and passthrough outputs
    if (~axis_aresetn) begin
      bram_addr <= 0;
      bram_we   <= 0;
      bram_en   <= 0;
    end else begin
      if (trig_cap_posedge) begin
        bram_addr <= 0;
        bram_we   <= both_valid ? {DWIDTH/8{1'b1}} : {DWIDTH/8{1'b0}};
        bram_en   <= 1'b1;
      end else begin
        if (bram_en && both_valid) begin
          if (bram_addr < (CAP_SIZE-ADDR_INC)) begin
            bram_addr <= bram_addr + ADDR_INC;
            bram_we   <= {DWIDTH/8{1'b1}};
            bram_en   <= 1'b1;
          end else begin
            bram_we <= {DWIDTH/8{1'b0}};
            bram_en <= 1'b0;
          end
        end
      end
    end
  end
endmodule
