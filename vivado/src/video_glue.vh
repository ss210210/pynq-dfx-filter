  // ---------------- HDMI output (static region) ----------------
  // AXI VDMA (frame buffer in DDR, 24-bit BGR colour) -> video_out (720p timing) -> rgb2dvi (TMDS)
  wire [23:0] hdmi_vid;
  wire        hdmi_de, hdmi_hs, hdmi_vs, hdmi_prst;

  video_out video_out_i (
    .aclk     (clk_100),
    .aresetn  (rstn_100[0]),
    .s_tdata  (M_AXIS_VIDEO_tdata),
    .s_tvalid (M_AXIS_VIDEO_tvalid),
    .s_tready (M_AXIS_VIDEO_tready),
    .s_tuser  (M_AXIS_VIDEO_tuser[0]),
    .s_tlast  (M_AXIS_VIDEO_tlast),
    .pclk     (pix_clk),
    .plocked  (pix_locked),
    .vid_data (hdmi_vid),
    .vid_de   (hdmi_de),
    .vid_hs   (hdmi_hs),
    .vid_vs   (hdmi_vs),
    .prst     (hdmi_prst)
  );

  hdmi_tx hdmi_tx_i (
    .PixelClk    (pix_clk),
    .SerialClk   (ser_clk),
    .aRst        (hdmi_prst),
    .vid_pData   (hdmi_vid),
    .vid_pVDE    (hdmi_de),
    .vid_pHSync  (hdmi_hs),
    .vid_pVSync  (hdmi_vs),
    .TMDS_Clk_p  (hdmi_tx_clk_p),
    .TMDS_Clk_n  (hdmi_tx_clk_n),
    .TMDS_Data_p (hdmi_tx_d_p),
    .TMDS_Data_n (hdmi_tx_d_n)
  );
