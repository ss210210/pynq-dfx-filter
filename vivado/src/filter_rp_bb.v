// filter_rp_bb.v - black-box definition of the reconfigurable partition (static synthesis only)
(* black_box *)
module filter_rp (
  input  wire        clk,
  input  wire        aresetn,
  // AXI4-Lite control (HLS s_axi_ctrl, 6-bit address)
  input  wire [5:0]  s_axi_awaddr,
  input  wire        s_axi_awvalid,
  output wire        s_axi_awready,
  input  wire [31:0] s_axi_wdata,
  input  wire [3:0]  s_axi_wstrb,
  input  wire        s_axi_wvalid,
  output wire        s_axi_wready,
  output wire [1:0]  s_axi_bresp,
  output wire        s_axi_bvalid,
  input  wire        s_axi_bready,
  input  wire [5:0]  s_axi_araddr,
  input  wire        s_axi_arvalid,
  output wire        s_axi_arready,
  output wire [31:0] s_axi_rdata,
  output wire [1:0]  s_axi_rresp,
  output wire        s_axi_rvalid,
  input  wire        s_axi_rready,
  // AXI4-Stream pixels in (from DMA MM2S)
  input  wire [7:0]  s_axis_tdata,
  input  wire        s_axis_tlast,
  input  wire        s_axis_tvalid,
  output wire        s_axis_tready,
  // AXI4-Stream pixels out (to DMA S2MM)
  output wire [7:0]  m_axis_tdata,
  output wire        m_axis_tlast,
  output wire        m_axis_tvalid,
  input  wire        m_axis_tready
);
endmodule
