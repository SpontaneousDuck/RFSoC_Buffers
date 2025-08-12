// -------------------------------------------------------------------------------------------------
// Copyright (C) 2023 Advanced Micro Devices, Inc
// SPDX-License-Identifier: MIT
// ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- ---- --
`timescale 1ns / 1ps

module DACRAMstreamer #( parameter DWIDTH = 32, parameter MEM_SIZE_BYTES = 1024) (
//                               {(MEM_SIZE_BYTES)}, ", MEM_WIDTH ", {(DWIDTH)}};
  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A DIN" *)
  (* X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL, READ_WRITE_MODE READ, MEM_SIZE 1024, MEM_WIDTH 32" *)
  output wire [DWIDTH-1:0] portA_wdata, // Data In Bus (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A WE" *)
  output [DWIDTH/8-1:0] portA_we, // Byte Enables (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A EN" *)
  output reg portA_en, // Chip Enable Signal (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A DOUT" *)
  input wire [DWIDTH-1:0] portA_rdata, // Data Out Bus (optional)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A ADDR" *)
  output reg [31:0] portA_addr, /// Address Signal (required)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A CLK" *)
  output wire portA_clk, // Clock Signal (required)

  (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_A RST" *)
  output wire portA_rst, // Reset Signal (required)

  (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 axis_clk CLK" *)
  (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF AXIS, ASSOCIATED_RESET axis_aresetn" *)
  input wire axis_clk,
  (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 axis_aresetn RST" *)
  input  wire              axis_aresetn,
  output reg  [DWIDTH-1:0] axis_tdata,       // luckily rest of AXIS is inferred properly
  input  wire              axis_tready,
  output reg               axis_tvalid,

  // Control Input Parameters
  input                    enable );

    wire [31:0] ramAddressLimit;
  
    assign portA_wdata = 0;
    assign portA_clk       = axis_clk;
    assign portA_rst       = ~axis_aresetn;
    assign portA_we        = 0;
    assign ramAddressLimit = (MEM_SIZE_BYTES / (DWIDTH/8))-1;
  
    always @(posedge axis_clk) begin
        axis_tdata <= portA_rdata;

        if (~axis_aresetn) begin
            axis_tvalid <= 0;
            portA_addr    <= 0;
            portA_en      <= 0;
        end else begin
            if (enable) begin
                if (~portA_en) begin
                    // Initialize when first enabled
                    portA_addr <= 0;
                    portA_en    <= 1'b1;
            end else begin
                // Set data as valid
                axis_tvalid <= 1'b1;

                // Only advance to next address when current data is accepted
                if (axis_tready) begin
                    if (portA_addr == ramAddressLimit) begin
                        portA_addr <= 0;
                    end else begin 
                        portA_addr <= portA_addr + DWIDTH/8;
                    end
                end
            end
        end else begin
            axis_tvalid   <= 0;
            portA_addr    <= 0;
            portA_en      <= 0;
        end
    end
end
endmodule
