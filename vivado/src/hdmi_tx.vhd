-- hdmi_tx.vhd - fixes the rgb2dvi generics (external 5x serial clock, active-high reset)
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity hdmi_tx is
   Port (
      PixelClk    : in  std_logic;
      SerialClk   : in  std_logic;
      aRst        : in  std_logic;
      vid_pData   : in  std_logic_vector(23 downto 0);
      vid_pVDE    : in  std_logic;
      vid_pHSync  : in  std_logic;
      vid_pVSync  : in  std_logic;
      TMDS_Clk_p  : out std_logic;
      TMDS_Clk_n  : out std_logic;
      TMDS_Data_p : out std_logic_vector(2 downto 0);
      TMDS_Data_n : out std_logic_vector(2 downto 0));
end hdmi_tx;

architecture rtl of hdmi_tx is
begin
   u_rgb2dvi: entity work.rgb2dvi
      generic map (
         kGenerateSerialClk => false,
         kClkPrimitive      => "MMCM",
         kClkRange          => 2,
         kRstActiveHigh     => true)
      port map (
         TMDS_Clk_p  => TMDS_Clk_p,
         TMDS_Clk_n  => TMDS_Clk_n,
         TMDS_Data_p => TMDS_Data_p,
         TMDS_Data_n => TMDS_Data_n,
         aRst        => aRst,
         aRst_n      => '1',
         vid_pData   => vid_pData,
         vid_pVDE    => vid_pVDE,
         vid_pHSync  => vid_pHSync,
         vid_pVSync  => vid_pVSync,
         PixelClk    => PixelClk,
         SerialClk   => SerialClk);
end rtl;
