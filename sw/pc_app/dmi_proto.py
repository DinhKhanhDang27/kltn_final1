"""Mã hóa DTM/DMI và hằng số System Bus Access dùng chung cho công cụ PC (jtag_tool.py) và DV (dv/sysdbg/jtag_scan.py).

Nguồn: RISC-V External Debug Support 0.13.2 (docs/references/specs/riscv-debug-spec-0.13.2.pdf) §6.1.4 dtmcs,
§6.1.5 dmi, §3.12.2 dmcontrol, §3.12.18 sbcs; bản đồ thanh ghi của cầu dmi_axi theo D109 (BLK-DMIAXI-001).
Viết độc lập với RTL; không import cocotb.
"""

# Lệnh IR của sysdbg_dtm
IR_BYPASS, IR_IDCODE, IR_DTMCS, IR_DMI = 0x1F, 0x01, 0x10, 0x11
# op của DMI khi ghi / trạng thái khi đọc
OP_NOP, OP_READ, OP_WRITE = 0, 1, 2
ST_OK, ST_FAILED, ST_BUSY = 0, 2, 3

DTMCS_DMIRESET = 1 << 16
DTMCS_DMIHARDRESET = 1 << 17

# Địa chỉ DMI của dmi_axi (D109)
DMCONTROL, DMSTATUS, SBCS, SBADDRESS0, SBDATA0 = 0x10, 0x11, 0x38, 0x39, 0x3C
DMCONTROL_DMACTIVE, DMCONTROL_NDMRESET = 1 << 0, 1 << 1
SBCS_BUSYERROR, SBCS_BUSY, SBCS_READONADDR = 1 << 22, 1 << 21, 1 << 20
SBCS_ACCESS32 = 2 << 17
SBCS_AUTOINC, SBCS_READONDATA = 1 << 16, 1 << 15
SBCS_ERROR_SHIFT = 12
SBERR_NAMES = {0: "không lỗi", 1: "timeout", 2: "địa chỉ không có slave (DECERR)", 3: "địa chỉ lệch",
               4: "cỡ truy cập không hỗ trợ", 7: "lỗi khác (SLVERR hoặc reset hệ thống)"}


def dmi_len(abits):
    return abits + 34


def dmi_pack(abits, addr, data, op):
    return (addr << 34) | ((data & 0xFFFFFFFF) << 2) | op


def dmi_unpack(abits, value):
    return (value >> 34) & ((1 << abits) - 1), (value >> 2) & 0xFFFFFFFF, value & 3


def dtmcs_unpack(value):
    return {"version": value & 0xF, "abits": (value >> 4) & 0x3F, "dmistat": (value >> 10) & 3,
            "idle": (value >> 12) & 7, "dmireset": (value >> 16) & 1, "dmihardreset": (value >> 17) & 1,
            "upper": value >> 18, "bit15": (value >> 15) & 1}


def sberror(sbcs):
    return (sbcs >> SBCS_ERROR_SHIFT) & 7
