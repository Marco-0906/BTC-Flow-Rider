import struct
f = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/Bases/Exness-MT5Trial15/history/BTCUSDm/2026.hcc"
data = open(f,'rb').read()
print("file size:", len(data), "= 502 header +", len(data)-502)
# hexdump around end of header 0x1F6
for off in [0x1F0, 0x1F6, 0x200, 0x220]:
    print(f"{off:04X}:", ' '.join(f"{b:02X}" for b in data[off:off+48]))
# Try: 60-byte records start at 502+? find via monotonic 60s step on int64 at offsets 502..502+400, step 60
for base in range(502, 502+500, 2):
    ok = 0
    prev = None
    for k in range(40):
        i = base + k*60
        if i+60 > len(data): break
        ts = struct.unpack_from('<q', data, i)[0]
        o,h,l,c = struct.unpack_from('<dddd', data, i+8)
        if 1.0 < o < 5e5 and h>=max(o,c) and l<=min(o,c):
            if prev is not None and ts - prev == 60: ok+=1
            elif prev is None: ok+=1
            prev = ts
        else:
            break
    if ok > 20:
        print(f"CANDIDATE base={base} monotonic60s runs={ok}")
