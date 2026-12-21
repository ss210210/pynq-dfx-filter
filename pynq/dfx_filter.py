"""dfx_filter.py - PYNQ-Z2 driver for the dynamic filter switching project.

Hardware (built by vivado/build_all.bat):
  system.bit / system.hwh      static design + sobel in the reconfigurable partition
  <name>_partial.bit           partial bitstreams for sobel / gauss / sharpen / invert
  full_<name>.bit / .hwh       full bitstreams (backup plan: switch with Overlay())

Register map of every filter (AXI-Lite at 0x43C00000):
  0x00 ap_ctrl (bit0 ap_start, bit1 ap_done, bit2 ap_idle)
  0x10 width   0x18 height   0x20 param

HDMI OUT (static region): AXI VDMA reads a 24-bit colour (OpenCV BGR) 1280x720 frame buffer from DDR,
the PL sends it as 720p60 to the HDMI OUT connector (see HdmiOut).
"""
import os
import time
import numpy as np
from pynq import Overlay, allocate, MMIO

DFX_DIR = '/home/xilinx/dfx/'
FULL_DIR = '/home/xilinx/full/'
FILTERS = ['sobel', 'gauss', 'sharpen', 'invert']
FILTER_BASE = 0x43C00000
FPGA_MGR = '/sys/class/fpga_manager/fpga0/'
FIRMWARE_DIR = '/lib/firmware/'


# ---------------------------------------------------------------- bitstreams
def bit_to_bin(bit_path, bin_name):
    """Convert a Vivado .bit into the byte-swapped .bin that the Zynq fpga_manager expects."""
    raw = open(bit_path, 'rb').read()
    i = 13                                   # fixed header
    while True:
        key = chr(raw[i]); i += 1
        if key == 'e':
            n = int.from_bytes(raw[i:i + 4], 'big'); i += 4
            data = raw[i:i + n]
            break
        n = int.from_bytes(raw[i:i + 2], 'big'); i += 2 + n
    swapped = np.frombuffer(data, dtype='<u4').byteswap().tobytes()
    with open(FIRMWARE_DIR + bin_name, 'wb') as f:
        f.write(swapped)
    return len(data)


def fpga_mgr_load(bin_name, partial=True):
    """Load a .bin from /lib/firmware through the Linux fpga_manager (PCAP)."""
    with open(FPGA_MGR + 'flags', 'w') as f:
        f.write('1' if partial else '0')
    with open(FPGA_MGR + 'firmware', 'w') as f:
        f.write(bin_name)


# ---------------------------------------------------------------- PCAP clock
SLCR_BASE = 0xF8000000
PS_CLK_MHZ = 50.0          # PYNQ-Z2 PS reference clock


def pcap_clock(target_mhz=None):
    """Read (and optionally lower) the PCAP clock used to load bitstreams.

    The PYNQ-Z2 image runs PCAP at 200 MHz; partial loads sometimes end with
    'Error after writing image data to FPGA'. 100 MHz is the safe rate of the
    7-series configuration interface. Returns (old_mhz, new_mhz)."""
    slcr = MMIO(SLCR_BASE, 0x1000)
    reg = slcr.read(0x168)                       # PCAP_CLK_CTRL
    div = (reg >> 8) & 0x3F
    src = (reg >> 4) & 0x3
    pll_off = {0: 0x108, 1: 0x108, 2: 0x100, 3: 0x104}[src]   # IO / IO / ARM / DDR PLL
    pll = PS_CLK_MHZ * ((slcr.read(pll_off) >> 12) & 0x7F)
    old = pll / max(div, 1)
    if target_mhz is None or old <= target_mhz:
        return old, old
    new_div = int(np.ceil(pll / target_mhz))
    slcr.write(0x008, 0xDF0D)                    # SLCR unlock
    slcr.write(0x168, (reg & ~(0x3F << 8)) | (new_div << 8))
    return old, pll / new_div


# ---------------------------------------------------------------- reference model
def reference(name, img, param=0):
    """Bit-exact software model of the hardware (output shifted by 1 px, 2-px border = 0)."""
    x = img.astype(np.int32)
    h, w = x.shape

    def P(dr, dc):
        return x[1 + dr:h - 1 + dr, 1 + dc:w - 1 + dc]

    if name == 'sobel':
        gx = (P(-1, 1) + 2 * P(0, 1) + P(1, 1)) - (P(-1, -1) + 2 * P(0, -1) + P(1, -1))
        gy = (P(1, -1) + 2 * P(1, 0) + P(1, 1)) - (P(-1, -1) + 2 * P(-1, 0) + P(-1, 1))
        m = np.abs(gx) + np.abs(gy)
        v = np.where(m > param, 255, 0) if param > 0 else np.clip(m, 0, 255)
    elif name == 'gauss':
        s = (P(-1, -1) + 2 * P(-1, 0) + P(-1, 1) + 2 * P(0, -1) + 4 * P(0, 0) + 2 * P(0, 1)
             + P(1, -1) + 2 * P(1, 0) + P(1, 1))
        v = (s + 8) >> 4
    elif name == 'sharpen':
        k = 1 if param <= 0 else min(param, 8)
        c = P(0, 0)
        v = np.clip(c + k * (4 * c - P(-1, 0) - P(1, 0) - P(0, -1) - P(0, 1)), 0, 255)
    elif name == 'invert':
        v = 255 - P(0, 0)
    else:
        raise ValueError(name)
    out = np.zeros((h, w), dtype=np.uint8)
    out[2:, 2:] = v
    return out


def cpu_opencv(name, img, param=0):
    """Typical CPU (OpenCV) implementation, used only for the speed comparison."""
    import cv2
    if name == 'sobel':
        gx = cv2.Sobel(img, cv2.CV_16S, 1, 0)
        gy = cv2.Sobel(img, cv2.CV_16S, 0, 1)
        return cv2.convertScaleAbs(cv2.add(cv2.absdiff(gx, 0), cv2.absdiff(gy, 0)))
    if name == 'gauss':
        return cv2.GaussianBlur(img, (3, 3), 0)
    if name == 'sharpen':
        k = np.array([[0, -1, 0], [-1, 5, -1], [0, -1, 0]], np.float32)
        return cv2.filter2D(img, -1, k)
    return cv2.bitwise_not(img)


# ---------------------------------------------------------------- main driver
class DfxFilter:
    """Static overlay + reconfigurable filter slot."""

    MIN_GAP = 0.2          # seconds between two partial reconfigurations
    PCAP_MHZ = 100         # lower the PCAP clock to this (None = leave as is)
    _last_load = 0.0

    def __init__(self, dfx_dir=DFX_DIR, load_overlay=True):
        self.dir = dfx_dir
        t0 = time.perf_counter()
        self.ol = Overlay(os.path.join(dfx_dir, 'system.bit'), download=load_overlay)
        self.t_overlay = time.perf_counter() - t0
        self._bind()
        self.pcap_mhz = pcap_clock(self.PCAP_MHZ)
        self.current = 'sobel'           # system.bit contains sobel
        self.partial_bytes = {}
        for n in FILTERS:                # convert once, so loading time = pure reconfiguration
            self.partial_bytes[n] = bit_to_bin(os.path.join(dfx_dir, n + '_partial.bit'), n + '_partial.bin')
        self.decouple(False)
        self.show_led()
        self.shape = None

    def _bind(self):
        self.dma = self.ol.axi_dma_0
        self.dec = self.ol.axi_gpio_dec.channel1
        self.btn = self.ol.axi_gpio_io.channel1
        self.led = self.ol.axi_gpio_io.channel2
        self.ctrl = MMIO(FILTER_BASE, 0x10000)

    # -- partial reconfiguration --
    def decouple(self, on):
        self.dec.write(1 if on else 0, 0x1)

    def load(self, name):
        """Swap the filter in the reconfigurable partition. Returns seconds spent."""
        if name not in FILTERS:
            raise ValueError(name)
        self.retries = 0                     # kept for the notebooks (always 0 now)
        # Back-to-back partial loads (< ~25 ms apart) occasionally hang the Zynq PCAP
        # ("Error after writing image data to FPGA"); after that only a reboot helps.
        # Keep at least MIN_GAP seconds between two reconfigurations.
        wait = self._last_load + self.MIN_GAP - time.perf_counter()
        if wait > 0:
            time.sleep(wait)
        t0 = time.perf_counter()
        self.decouple(True)
        try:
            fpga_mgr_load(name + '_partial.bin', partial=True)
        except OSError as e:
            raise RuntimeError('部分重組失敗 (%s)。FPGA 設定介面已卡住，請將板子斷電重開。' % e)
        finally:
            self.decouple(False)
            self._last_load = time.perf_counter()
        dt = self._last_load - t0
        self.current = name
        self.show_led()
        return dt

    def show_led(self):
        self.led.write(1 << FILTERS.index(self.current), 0xF)

    def buttons(self):
        return self.btn.read() & 0xF

    # -- processing --
    def _buffers(self, h, w):
        if self.shape != (h, w):
            if self.shape is not None:
                self.inb.freebuffer(); self.outb.freebuffer()
            self.inb = allocate(shape=(h, w), dtype=np.uint8)
            self.outb = allocate(shape=(h, w), dtype=np.uint8)
            self.shape = (h, w)

    def run(self, img, param=0, timeout=1.0):
        h, w = img.shape
        self._buffers(h, w)
        self.inb[:] = img
        c = self.ctrl
        c.write(0x10, w)
        c.write(0x18, h)
        c.write(0x20, int(param))
        c.write(0x00, 1)                                  # ap_start
        self.dma.recvchannel.transfer(self.outb)
        self.dma.sendchannel.transfer(self.inb)
        self.dma.sendchannel.wait()
        self.dma.recvchannel.wait()
        self.outb.invalidate()
        return np.array(self.outb)

    def run_color(self, img, param=0):
        """Colour image (H, W, 3): the 8-bit filter runs once per channel (B, G, R)."""
        return np.dstack([self.run(np.ascontiguousarray(img[:, :, c]), param) for c in range(img.shape[2])])

    def close(self):
        if self.shape is not None:
            self.inb.freebuffer(); self.outb.freebuffer()
            self.shape = None


# ---------------------------------------------------------------- HDMI output
class HdmiOut:
    """1280x720 colour frame buffers shown on HDMI OUT through AXI VDMA (park mode, 2 buffers).
    Pixel format is OpenCV BGR, so cv2 images and cv2.putText colours work directly.

    frame = hdmi.back()       # numpy view (720, 1280, 3) BGR to draw into
    hdmi.flip()               # show it at the next frame boundary
    """
    W, H, C = 1280, 720, 3
    CR, SR, PARK, VSIZE, HSIZE, STRIDE, ADDR0 = 0x00, 0x04, 0x28, 0x50, 0x54, 0x58, 0x5C

    def __init__(self, ol, name='axi_vdma_0'):
        self.base = ol.ip_dict[name]['phys_addr']
        self.fb = [allocate(shape=(self.H, self.W, self.C), dtype=np.uint8) for _ in range(2)]
        for b in self.fb:
            b[:] = 0
            b.flush()
        self.start()

    def start(self):
        """(Re)program the VDMA; call again after a full bitstream reload."""
        self.v = MMIO(self.base, 0x100)
        v = self.v
        v.write(self.CR, 0x4)                        # soft reset
        for _ in range(1000):
            if not v.read(self.CR) & 0x4:
                break
        v.write(self.CR, 0x1)                        # run, park mode
        for i, b in enumerate(self.fb):
            v.write(self.ADDR0 + 4 * i, b.physical_address)
        v.write(self.PARK, 0)
        v.write(self.STRIDE, self.W * self.C)         # bytes per line = 3840
        v.write(self.HSIZE, self.W * self.C)
        v.write(self.VSIZE, self.H)                  # writing VSIZE starts the transfers
        self.front = 0

    def status(self):
        """VDMA status register: bit0 halted, bits4-6 internal / slave / decode error."""
        return self.v.read(self.SR)

    def back(self):
        return self.fb[1 - self.front]

    def flip(self):
        b = 1 - self.front
        self.fb[b].flush()
        self.v.write(self.PARK, b)
        self.front = b

    def show(self, img):
        """Show one image (BGR colour or gray) centred on the screen."""
        f = self.back()
        f[:] = 0
        h, w = img.shape[:2]
        y, x = (self.H - h) // 2, (self.W - w) // 2
        f[y:y + h, x:x + w] = img if img.ndim == 3 else img[:, :, None]
        self.flip()

    def close(self):
        try:
            self.v.write(self.CR, 0)
        except Exception:
            pass
        for b in self.fb:
            b.freebuffer()


class FullSwitch:
    """Backup plan: one full bitstream per filter, switched with Overlay()."""

    def __init__(self, full_dir=FULL_DIR, first='sobel'):
        self.dir = full_dir
        self.f = None
        self.load(first)

    def load(self, name):
        t0 = time.perf_counter()
        if self.f is not None:
            self.f.close()
        self.f = DfxFilter.__new__(DfxFilter)
        self.f.ol = Overlay(os.path.join(self.dir, 'full_%s.bit' % name))
        self.f._bind()
        self.f.current = name
        self.f.shape = None
        self.f.decouple(False)
        self.f.show_led()
        dt = time.perf_counter() - t0
        self.current = name
        return dt

    def run(self, img, param=0):
        return self.f.run(img, param)
