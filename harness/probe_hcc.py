import struct
f = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/Bases/Exness-MT5Trial15/history/BTCUSDm/2026.hcc"
data = open(f,'rb').read()
print("filesize:", len(data))
print("magic:", data[:16].hex())
for off in range(16, 64, 4):
    v = struct.unpack_from('<i', data, off)[0]
    print(f"int32@{off}: {v}")
