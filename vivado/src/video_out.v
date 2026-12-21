// video_out.v - AXI4-Stream (24-bit colour, from AXI VDMA MM2S) -> 1280x720p60 video timing
//   * frame buffer is OpenCV BGR (byte0=B, byte1=G, byte2=R) -> tdata = {R,G,B}
//   * rgb2dvi (Digilent) expects vid_pData = {R,B,G}, so the output is {t[23:16], t[7:0], t[15:8]}
//   * xpm_fifo_axis moves the stream from the 100 MHz AXI clock to the pixel clock
//   * a fixed 720p timing generator pops one pixel per active clock
//   * frame alignment: the pixel with TUSER=1 (start of frame) is shown at (0,0);
//     when not aligned the output is black and the FIFO is drained up to the next TUSER
`timescale 1 ns / 1 ps
module video_out #(
  parameter H_ACTIVE = 1280, H_FP = 110, H_SYNC = 40, H_BP = 220,
  parameter V_ACTIVE = 720,  V_FP = 5,   V_SYNC = 5,  V_BP = 20,
  parameter HS_POL = 1, VS_POL = 1,
  parameter FIFO_DEPTH = 4096
)(
  input  wire        aclk,
  input  wire        aresetn,
  input  wire [23:0] s_tdata,
  input  wire        s_tvalid,
  output wire        s_tready,
  input  wire        s_tuser,
  input  wire        s_tlast,
  input  wire        pclk,
  input  wire        plocked,
  output reg  [23:0] vid_data,
  output reg         vid_de,
  output reg         vid_hs,
  output reg         vid_vs,
  output wire        prst
);
  localparam H_TOTAL = H_ACTIVE + H_FP + H_SYNC + H_BP;
  localparam V_TOTAL = V_ACTIVE + V_FP + V_SYNC + V_BP;

  // ---- pixel-domain reset: asserted asynchronously, released after 4 pixel clocks ----
  wire arst = ~plocked | ~aresetn;
  (* ASYNC_REG = "TRUE" *) reg [3:0] prst_sync = 4'hF;
  always @(posedge pclk or posedge arst)
    if (arst) prst_sync <= 4'hF;
    else      prst_sync <= {prst_sync[2:0], 1'b0};
  assign prst = prst_sync[3];

  // ---- clock-domain crossing FIFO ----
  wire [23:0] m_tdata;
  wire       m_tvalid, m_tuser, m_tlast;
  wire       m_tready;
  xpm_fifo_axis #(
    .CLOCKING_MODE    ("independent_clock"),
    .FIFO_DEPTH       (FIFO_DEPTH),
    .FIFO_MEMORY_TYPE ("block"),
    .PACKET_FIFO      ("false"),
    .TDATA_WIDTH      (24),
    .TUSER_WIDTH      (1),
    .TID_WIDTH        (1),
    .TDEST_WIDTH      (1),
    .CDC_SYNC_STAGES  (3),
    .RELATED_CLOCKS   (0),
    .ECC_MODE         ("no_ecc"),
    .USE_ADV_FEATURES ("0000")
  ) cdc_fifo (
    .s_aclk         (aclk),
    .m_aclk         (pclk),
    .s_aresetn      (aresetn),
    .s_axis_tvalid  (s_tvalid),
    .s_axis_tready  (s_tready),
    .s_axis_tdata   (s_tdata),
    .s_axis_tstrb   (3'b111),
    .s_axis_tkeep   (3'b111),
    .s_axis_tlast   (s_tlast),
    .s_axis_tid     (1'b0),
    .s_axis_tdest   (1'b0),
    .s_axis_tuser   (s_tuser),
    .m_axis_tvalid  (m_tvalid),
    .m_axis_tready  (m_tready),
    .m_axis_tdata   (m_tdata),
    .m_axis_tstrb   (),
    .m_axis_tkeep   (),
    .m_axis_tlast   (m_tlast),
    .m_axis_tid     (),
    .m_axis_tdest   (),
    .m_axis_tuser   (m_tuser),
    .injectsbiterr_axis (1'b0),
    .injectdbiterr_axis (1'b0),
    .prog_full_axis (), .wr_data_count_axis (), .almost_full_axis (),
    .prog_empty_axis (), .rd_data_count_axis (), .almost_empty_axis (),
    .sbiterr_axis (), .dbiterr_axis ()
  );

  // ---- timing generator ----
  reg [11:0] h = 0;
  reg [10:0] v = 0;
  always @(posedge pclk)
    if (prst) begin h <= 0; v <= 0; end
    else if (h == H_TOTAL - 1) begin
      h <= 0;
      v <= (v == V_TOTAL - 1) ? 11'd0 : v + 1'b1;
    end else h <= h + 1'b1;

  wire active      = (h < H_ACTIVE) && (v < V_ACTIVE);
  wire frame_start = (h == 0) && (v == 0);
  wire hs = (h >= H_ACTIVE + H_FP) && (h < H_ACTIVE + H_FP + H_SYNC);
  wire vs = (v >= V_ACTIVE + V_FP) && (v < V_ACTIVE + V_FP + V_SYNC);

  // ---- frame alignment ----
  reg  synced = 1'b0;
  wire synced_now  = frame_start ? (m_tvalid & m_tuser) : synced;
  wire pop_show    = active & synced_now & m_tvalid & (frame_start | ~m_tuser);
  wire pop_discard = ~synced_now & m_tvalid & ~m_tuser;
  assign m_tready  = ~prst & (pop_show | pop_discard);

  always @(posedge pclk)
    if (prst) synced <= 1'b0;
    else if (frame_start) synced <= m_tvalid & m_tuser;
    else if (active && synced && (!m_tvalid || m_tuser)) synced <= 1'b0;   // underflow or lost frame

  always @(posedge pclk) begin
    vid_de   <= active;
    vid_hs   <= hs ? HS_POL[0] : ~HS_POL[0];
    vid_vs   <= vs ? VS_POL[0] : ~VS_POL[0];
    vid_data <= pop_show ? {m_tdata[23:16], m_tdata[7:0], m_tdata[15:8]} : 24'h000000;   // {R,B,G}
  end
endmodule
