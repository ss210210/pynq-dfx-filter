  // ---------------- reconfigurable partition + decoupling ----------------
  // decouple = 1 : all handshakes between static and RP are forced idle and
  //                the RP is held in reset (set it before loading a partial bitstream)
  wire dec        = decouple[0];
  wire rp_aresetn = rstn_100[0] & ~dec;

  wire        rp_awready, rp_wready, rp_bvalid, rp_arready, rp_rvalid;
  wire [1:0]  rp_bresp, rp_rresp;
  wire [31:0] rp_rdata;
  wire        rp_s_tready, rp_m_tvalid, rp_m_tlast;
  wire [7:0]  rp_m_tdata;

  filter_rp filter_rp_i (
    .clk           (clk_100),
    .aresetn       (rp_aresetn),
    .s_axi_awaddr  (M_AXI_FILTER_awaddr[5:0]),
    .s_axi_awvalid (M_AXI_FILTER_awvalid & ~dec),
    .s_axi_awready (rp_awready),
    .s_axi_wdata   (M_AXI_FILTER_wdata),
    .s_axi_wstrb   (M_AXI_FILTER_wstrb),
    .s_axi_wvalid  (M_AXI_FILTER_wvalid & ~dec),
    .s_axi_wready  (rp_wready),
    .s_axi_bresp   (rp_bresp),
    .s_axi_bvalid  (rp_bvalid),
    .s_axi_bready  (M_AXI_FILTER_bready & ~dec),
    .s_axi_araddr  (M_AXI_FILTER_araddr[5:0]),
    .s_axi_arvalid (M_AXI_FILTER_arvalid & ~dec),
    .s_axi_arready (rp_arready),
    .s_axi_rdata   (rp_rdata),
    .s_axi_rresp   (rp_rresp),
    .s_axi_rvalid  (rp_rvalid),
    .s_axi_rready  (M_AXI_FILTER_rready & ~dec),
    .s_axis_tdata  (M_AXIS_TO_RP_tdata),
    .s_axis_tlast  (M_AXIS_TO_RP_tlast),
    .s_axis_tvalid (M_AXIS_TO_RP_tvalid & ~dec),
    .s_axis_tready (rp_s_tready),
    .m_axis_tdata  (rp_m_tdata),
    .m_axis_tlast  (rp_m_tlast),
    .m_axis_tvalid (rp_m_tvalid),
    .m_axis_tready (S_AXIS_FROM_RP_tready & ~dec)
  );

  assign M_AXI_FILTER_awready = rp_awready & ~dec;
  assign M_AXI_FILTER_wready  = rp_wready  & ~dec;
  assign M_AXI_FILTER_bresp   = rp_bresp;
  assign M_AXI_FILTER_bvalid  = rp_bvalid  & ~dec;
  assign M_AXI_FILTER_arready = rp_arready & ~dec;
  assign M_AXI_FILTER_rdata   = rp_rdata;
  assign M_AXI_FILTER_rresp   = rp_rresp;
  assign M_AXI_FILTER_rvalid  = rp_rvalid  & ~dec;

  assign M_AXIS_TO_RP_tready   = rp_s_tready & ~dec;
  assign S_AXIS_FROM_RP_tdata  = rp_m_tdata;
  assign S_AXIS_FROM_RP_tlast  = rp_m_tlast;
  assign S_AXIS_FROM_RP_tvalid = rp_m_tvalid & ~dec;
