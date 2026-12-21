// behavioural stand-in for xpm_fifo_axis (simulation only)
module xpm_fifo_axis #(parameter CLOCKING_MODE="", FIFO_DEPTH=4096, FIFO_MEMORY_TYPE="", PACKET_FIFO="",
  TDATA_WIDTH=8, TUSER_WIDTH=1, TID_WIDTH=1, TDEST_WIDTH=1, CDC_SYNC_STAGES=3, RELATED_CLOCKS=0,
  ECC_MODE="", USE_ADV_FEATURES="")(
  input s_aclk, m_aclk, s_aresetn, s_axis_tvalid, output s_axis_tready, input [TDATA_WIDTH-1:0] s_axis_tdata,
  input [TDATA_WIDTH/8-1:0] s_axis_tstrb, s_axis_tkeep, input s_axis_tlast, s_axis_tid, s_axis_tdest,
  input [TUSER_WIDTH-1:0] s_axis_tuser, output m_axis_tvalid, input m_axis_tready,
  output [TDATA_WIDTH-1:0] m_axis_tdata, output m_axis_tstrb, m_axis_tkeep, output m_axis_tlast,
  output m_axis_tid, m_axis_tdest, output [TUSER_WIDTH-1:0] m_axis_tuser,
  input injectsbiterr_axis, injectdbiterr_axis,
  output prog_full_axis, wr_data_count_axis, almost_full_axis, prog_empty_axis, rd_data_count_axis,
  almost_empty_axis, sbiterr_axis, dbiterr_axis);
  reg [TDATA_WIDTH+1:0] mem [0:FIFO_DEPTH-1];
  integer wp=0, rp=0;
  wire [31:0] cnt = wp - rp;
  assign s_axis_tready = s_aresetn && cnt < FIFO_DEPTH;
  always @(posedge s_aclk) if (s_axis_tvalid && s_axis_tready) begin mem[wp%FIFO_DEPTH] <= {s_axis_tuser[0], s_axis_tlast, s_axis_tdata}; wp <= wp+1; end
  assign m_axis_tvalid = cnt != 0;
  assign {m_axis_tuser, m_axis_tlast, m_axis_tdata} = mem[rp%FIFO_DEPTH];
  always @(posedge m_aclk) if (m_axis_tvalid && m_axis_tready) rp <= rp+1;
endmodule
