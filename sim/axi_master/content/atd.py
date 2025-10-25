import math

FIELD_SPECS = [
    ("atd_type", 4), #4
    ("atd_id", 9), #13
    ("tid", 8), #21
    ("tunq", 1), #22
    ("trt", 1), #23
    ("tsize", 3), #26
    ("strb", 8), #34
    ("wpat", 3), #37
    ("brk", 1), #  38
    ("dlen", 8), #46
    ("next", 14), #60
    ("rsvd", 4), #64
    ("addr", 64), #128
]

ATD_TYPE_GENERIC = 0x0

ATD_TRX_TYPE_READ = 0
ATD_TRX_TYPE_WRITE = 1

ATR_TYPE_WRITE_RESULT = 0x0
ATR_TYPE_READ_RESULT = 0x1

class ATD:
    def __init__(self, 
        atd_type = 0,
        atd_id = 0,
        tid = 0,
        tunq = 0,
        trt = 0,
        tsize = 0,
        strb = 0,
        wpat = 0,
        brk = 0,
        dlen = 0,
        next = 0,
        rsvd = 0,
        addr = 0,
        data = []
    ):
        self.atd_type = atd_type
        self.atd_id = atd_id
        self.tid = tid
        self.tunq = tunq
        self.trt = trt
        self.tsize = tsize
        self.strb = strb
        self.wpat = wpat
        self.brk = brk
        self.dlen = dlen
        self.next = next
        self.rsvd = rsvd
        self.addr = addr
        self.data = data

    def to_bitstring(self):
        parts = []
        for name, width in FIELD_SPECS:
            val = getattr(self, name)
            parts = [f"{val:0{width}b}"] + parts
        
        if self.dlen:
            data_int = int.from_bytes(self.data, byteorder="big")
            parts = [f"{data_int:0{self.dlen*8}b}"] + parts

        # split parts into per 32 bits
        grouped_parts = []
        bit_accum = ""
        for part in parts:
            bit_accum += part
            while len(bit_accum) >= 32:
                grouped_parts.append(bit_accum[:32])
                bit_accum = bit_accum[32:]
        if bit_accum:
            grouped_parts.append(bit_accum) 

        # turn each 32 bit into hex
        for i in range(len(grouped_parts)):
            bits = grouped_parts[i]
            hex_len = (len(bits) + 3) // 4
            hex_str = f"{int(bits, 2):0{hex_len}X}"
            grouped_parts[i] = hex_str

        grouped_parts.reverse()

        return grouped_parts
    
class WriteATD(ATD):
    def __init__(self,
        atd_id = 0,
        tid = 0,
        tunq = 0,
        tsize = 1,
        strb = 0,
        wpat = 0,
        brk = 0,
        next = 0,
        rsvd = 0,
        addr = 0,
        data = []
    ):
        super().__init__(
            atd_type = ATD_TYPE_GENERIC,
            atd_id = atd_id,
            tid = tid,
            tunq = tunq,
            trt = ATD_TRX_TYPE_WRITE,
            tsize = tsize,
            strb = strb,
            wpat = wpat,
            brk = brk,
            dlen = int(math.ceil(len(data) / (tsize * 8))),
            next = next,
            rsvd = rsvd,
            addr = addr,
            data = data
        )

class ReadATD(ATD):
    def __init__(self,
        atd_id = 0,
        tid = 0,
        tunq = 0,
        tsize = 1,
        brk = 0,
        dlen = 0,
        next = 0,
        rsvd = 0,
        addr = 0
    ):
        super().__init__(
            atd_type = ATD_TYPE_GENERIC,
            atd_id = atd_id,
            tid = tid,
            tunq = tunq,
            trt = ATD_TRX_TYPE_READ,
            tsize = tsize,
            strb = 0,
            wpat = 0,
            brk = brk,
            dlen = dlen,
            next = next,
            rsvd = rsvd,
            addr = addr,
            data = []
        )

def package_atds(atds):
    bitstrings = []
    offset = 0
    for i in range(len(atds)):
        atd = atds[i]
        offset += len(atd.to_bitstring()) * 4
        atd.next = offset if i + 1 < len(atds) else 0x0000
        atd.brk = 1 if i + 1 == len(atds) else atd.brk
        bitstrings += atd.to_bitstring()
    return bitstrings