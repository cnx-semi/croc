// Copyright (c) 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Presents the routed chip netlist (croc_chip, flat, with its IO pads) to
// tb_croc_soc, which expects the pre-layout SoC module. All traffic goes through
// the pads. A GPIO pad is driven from outside only while the chip does not drive it.
module \croc_soc$croc_chip.i_croc_soc (
  input  wire        clk_i, rst_ni, ref_clk_i, testmode_i,
  output wire        status_o,
  input  wire        jtag_tck_i, jtag_tdi_i, jtag_tms_i, jtag_trst_ni,
  output wire        jtag_tdo_o,
  input  wire        uart_rx_i,
  output wire        uart_tx_o,
  input  wire [31:0] gpio_i,
  output wire [31:0] gpio_o, gpio_out_en_o
);
  wire [31:0] pad;
  assign gpio_o = pad;
  assign gpio_out_en_o[0] = i_chip.soc_gpio_out_en_o_0_;
  assign gpio_out_en_o[1] = i_chip.soc_gpio_out_en_o_1_;
  assign gpio_out_en_o[2] = i_chip.soc_gpio_out_en_o_2_;
  assign gpio_out_en_o[3] = i_chip.soc_gpio_out_en_o_3_;
  assign gpio_out_en_o[4] = i_chip.soc_gpio_out_en_o_4_;
  assign gpio_out_en_o[5] = i_chip.soc_gpio_out_en_o_5_;
  assign gpio_out_en_o[6] = i_chip.soc_gpio_out_en_o_6_;
  assign gpio_out_en_o[7] = i_chip.soc_gpio_out_en_o_7_;
  assign gpio_out_en_o[8] = i_chip.soc_gpio_out_en_o_8_;
  assign gpio_out_en_o[9] = i_chip.soc_gpio_out_en_o_9_;
  assign gpio_out_en_o[10] = i_chip.soc_gpio_out_en_o_10_;
  assign gpio_out_en_o[11] = i_chip.soc_gpio_out_en_o_11_;
  assign gpio_out_en_o[12] = i_chip.soc_gpio_out_en_o_12_;
  assign gpio_out_en_o[13] = i_chip.soc_gpio_out_en_o_13_;
  assign gpio_out_en_o[14] = i_chip.soc_gpio_out_en_o_14_;
  assign gpio_out_en_o[15] = i_chip.soc_gpio_out_en_o_15_;
  assign gpio_out_en_o[16] = i_chip.soc_gpio_out_en_o_16_;
  assign gpio_out_en_o[17] = i_chip.soc_gpio_out_en_o_17_;
  assign gpio_out_en_o[18] = i_chip.soc_gpio_out_en_o_18_;
  assign gpio_out_en_o[19] = i_chip.soc_gpio_out_en_o_19_;
  assign gpio_out_en_o[20] = i_chip.soc_gpio_out_en_o_20_;
  assign gpio_out_en_o[21] = i_chip.soc_gpio_out_en_o_21_;
  assign gpio_out_en_o[22] = i_chip.soc_gpio_out_en_o_22_;
  assign gpio_out_en_o[23] = i_chip.soc_gpio_out_en_o_23_;
  assign gpio_out_en_o[24] = i_chip.soc_gpio_out_en_o_24_;
  assign gpio_out_en_o[25] = i_chip.soc_gpio_out_en_o_25_;
  assign gpio_out_en_o[26] = i_chip.soc_gpio_out_en_o_26_;
  assign gpio_out_en_o[27] = i_chip.soc_gpio_out_en_o_27_;
  assign gpio_out_en_o[28] = i_chip.soc_gpio_out_en_o_28_;
  assign gpio_out_en_o[29] = i_chip.soc_gpio_out_en_o_29_;
  assign gpio_out_en_o[30] = i_chip.soc_gpio_out_en_o_30_;
  assign gpio_out_en_o[31] = i_chip.soc_gpio_out_en_o_31_;
  assign pad[0] = gpio_out_en_o[0] ? 1'bz : gpio_i[0];
  assign pad[1] = gpio_out_en_o[1] ? 1'bz : gpio_i[1];
  assign pad[2] = gpio_out_en_o[2] ? 1'bz : gpio_i[2];
  assign pad[3] = gpio_out_en_o[3] ? 1'bz : gpio_i[3];
  assign pad[4] = gpio_out_en_o[4] ? 1'bz : gpio_i[4];
  assign pad[5] = gpio_out_en_o[5] ? 1'bz : gpio_i[5];
  assign pad[6] = gpio_out_en_o[6] ? 1'bz : gpio_i[6];
  assign pad[7] = gpio_out_en_o[7] ? 1'bz : gpio_i[7];
  assign pad[8] = gpio_out_en_o[8] ? 1'bz : gpio_i[8];
  assign pad[9] = gpio_out_en_o[9] ? 1'bz : gpio_i[9];
  assign pad[10] = gpio_out_en_o[10] ? 1'bz : gpio_i[10];
  assign pad[11] = gpio_out_en_o[11] ? 1'bz : gpio_i[11];
  assign pad[12] = gpio_out_en_o[12] ? 1'bz : gpio_i[12];
  assign pad[13] = gpio_out_en_o[13] ? 1'bz : gpio_i[13];
  assign pad[14] = gpio_out_en_o[14] ? 1'bz : gpio_i[14];
  assign pad[15] = gpio_out_en_o[15] ? 1'bz : gpio_i[15];
  assign pad[16] = gpio_out_en_o[16] ? 1'bz : gpio_i[16];
  assign pad[17] = gpio_out_en_o[17] ? 1'bz : gpio_i[17];
  assign pad[18] = gpio_out_en_o[18] ? 1'bz : gpio_i[18];
  assign pad[19] = gpio_out_en_o[19] ? 1'bz : gpio_i[19];
  assign pad[20] = gpio_out_en_o[20] ? 1'bz : gpio_i[20];
  assign pad[21] = gpio_out_en_o[21] ? 1'bz : gpio_i[21];
  assign pad[22] = gpio_out_en_o[22] ? 1'bz : gpio_i[22];
  assign pad[23] = gpio_out_en_o[23] ? 1'bz : gpio_i[23];
  assign pad[24] = gpio_out_en_o[24] ? 1'bz : gpio_i[24];
  assign pad[25] = gpio_out_en_o[25] ? 1'bz : gpio_i[25];
  assign pad[26] = gpio_out_en_o[26] ? 1'bz : gpio_i[26];
  assign pad[27] = gpio_out_en_o[27] ? 1'bz : gpio_i[27];
  assign pad[28] = gpio_out_en_o[28] ? 1'bz : gpio_i[28];
  assign pad[29] = gpio_out_en_o[29] ? 1'bz : gpio_i[29];
  assign pad[30] = gpio_out_en_o[30] ? 1'bz : gpio_i[30];
  assign pad[31] = gpio_out_en_o[31] ? 1'bz : gpio_i[31];

  croc_chip i_chip (
    .clk_i, .rst_ni, .ref_clk_i, .testmode_i, .status_o,
    .jtag_tck_i, .jtag_tdi_i, .jtag_tdo_o, .jtag_tms_i, .jtag_trst_ni,
    .uart_rx_i, .uart_tx_o,
    .unused0_o ( ), .unused1_o ( ), .unused2_o ( ), .unused3_o ( ),
    .gpio0_io ( pad[0] ),
    .gpio1_io ( pad[1] ),
    .gpio2_io ( pad[2] ),
    .gpio3_io ( pad[3] ),
    .gpio4_io ( pad[4] ),
    .gpio5_io ( pad[5] ),
    .gpio6_io ( pad[6] ),
    .gpio7_io ( pad[7] ),
    .gpio8_io ( pad[8] ),
    .gpio9_io ( pad[9] ),
    .gpio10_io ( pad[10] ),
    .gpio11_io ( pad[11] ),
    .gpio12_io ( pad[12] ),
    .gpio13_io ( pad[13] ),
    .gpio14_io ( pad[14] ),
    .gpio15_io ( pad[15] ),
    .gpio16_io ( pad[16] ),
    .gpio17_io ( pad[17] ),
    .gpio18_io ( pad[18] ),
    .gpio19_io ( pad[19] ),
    .gpio20_io ( pad[20] ),
    .gpio21_io ( pad[21] ),
    .gpio22_io ( pad[22] ),
    .gpio23_io ( pad[23] ),
    .gpio24_io ( pad[24] ),
    .gpio25_io ( pad[25] ),
    .gpio26_io ( pad[26] ),
    .gpio27_io ( pad[27] ),
    .gpio28_io ( pad[28] ),
    .gpio29_io ( pad[29] ),
    .gpio30_io ( pad[30] ),
    .gpio31_io ( pad[31] )
  );
endmodule
