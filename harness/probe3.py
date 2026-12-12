import struct
f = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/Bases/Exness-MT5Trial15/history/BTCUSDm/2026.hcc"
data = open(f,'rb').read()
print("header_size magic:", struct.unpack_from('<I', data, 0)[0])
# copyright string at 0x04
def u16(off, n=128):
    end = off
    while end < off+n*2 and end+1 < len(data):
        if data[end]==0 and data[end+1]==0: break
        end += 2
    return data[off:end].decode('utf-16-le', errors='replace')
print("copyright:", u16(0x04, 64))
print("type @0x84:", u16(0x84, 32))
print("symbol @0xA4:", u16(0xA4, 32))
# hex dump 0xD0..0x160
for off in range(0xD0, 0x160, 16):
    print(f"{off:04X}:", ' '.join(f"{b:02X}" for b in data[off:off+16]))
