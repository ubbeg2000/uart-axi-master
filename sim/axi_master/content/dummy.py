from atd import WriteATD, ReadATD

atds = []

atd = WriteATD(tid=0x1, addr=0x1000_0000, data=[0xCA, 0xFE, 0xBA, 0xBE])
atds.append(atd)

atd = WriteATD(tid=0x2, addr=0x1000_0080, data=[0xBA, 0xBE, 0xBA, 0xBE, 0xBA, 0xBE, 0xBA, 0xBE, 0xEE, 0xED, 0xFA, 0xCE])
atds.append(atd)

atd = ReadATD(tid=0x3, addr=0x4000_0000)
atds.append(atd)

w_addr_ptr = 0x0
for i in range(len(atds)):
    atd = atds[i]
    w_addr_ptr += len(atd.to_bitstring()) * 4
    atd.next = w_addr_ptr if i + 1 < len(atds) else 0x0000
    for dword in atd.to_bitstring():
        print(dword)

