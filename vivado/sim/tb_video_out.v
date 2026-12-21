`timescale 1ns/1ps
module tb;
  // small frame so the sim is quick; same timing structure as 720p
  localparam W=16, H=6;
  reg aclk=0, pclk=0, aresetn=0, plocked=0;
  always #5 aclk=~aclk;        // 100 MHz
  always #6.734 pclk=~pclk;    // 74.25 MHz
  reg [23:0] tdata; reg tvalid=0, tuser=0, tlast=0; wire tready;
  wire [23:0] vid; wire de, hs, vs, prst;
  video_out #(.H_ACTIVE(W),.H_FP(2),.H_SYNC(2),.H_BP(3),.V_ACTIVE(H),.V_FP(1),.V_SYNC(1),.V_BP(1),.FIFO_DEPTH(256))
    dut(.aclk(aclk),.aresetn(aresetn),.s_tdata(tdata),.s_tvalid(tvalid),.s_tready(tready),.s_tuser(tuser),.s_tlast(tlast),
        .pclk(pclk),.plocked(plocked),.vid_data(vid),.vid_de(de),.vid_hs(hs),.vid_vs(vs),.prst(prst));
  // memory pixel (x,y) in BGR byte order: B=x, G=y, R=0x80|frame -> tdata = {R,G,B}
  integer f=0, x=0, y=0;
  function [23:0] pix(input integer fr, input integer xx, input integer yy); pix = {8'h80|fr[7:0], yy[7:0], xx[7:0]}; endfunction
  always @(posedge aclk) if (aresetn) begin
    if (!tvalid || tready) begin
      tvalid <= 1; tdata <= pix(f,x,y); tuser <= (x==0&&y==0); tlast <= (x==W-1);
      if (x==W-1) begin x<=0; if (y==H-1) begin y<=0; f<=f+1; end else y<=y+1; end else x<=x+1;
    end
  end
  // checker in pixel domain
  integer px=0, py=0, good=0, bad=0, frames=0; reg de_d=0;
  always @(posedge pclk) if (!prst) begin
    if (de) begin
      // expected {R,B,G}
      if (vid !== 24'h0 && frames > 0) begin
        if (vid[15:8] !== px[7:0] || vid[7:0] !== py[7:0] || vid[23] !== 1'b1) begin
          bad = bad + 1; if (bad < 20) $display("BAD t=%0t at (%0d,%0d): vid=%h", $time, px, py, vid);
        end else good = good + 1;
      end
      px = px + 1;
    end
    if (de_d && !de) begin px = 0; py = py + 1; if (py == H) begin py = 0; frames = frames + 1; end end
    de_d <= de;
  end
  initial begin
    #100 aresetn=1; plocked=1;
    #200000;
    $display("frames=%0d good pixels=%0d bad=%0d (expected nonzero good, zero bad)", frames, good, bad);
    $display("sample: R=%h B=%h G=%h", vid[23:16], vid[15:8], vid[7:0]);
    $finish;
  end
endmodule
