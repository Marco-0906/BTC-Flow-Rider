import struct, datetime
f = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/Bases/Exness-MT5Trial15/history/BTCUSDm/2026.hcc"
data = open(f,'rb').read()
N = len(data); REC = 60
def plausible(ts,o,h,l,c,tv,sp):
    if not (9e8 < ts < 1.3e9): return False
    if not (1.0 < o < 5e5): return False
    if not (h >= max(o,c) and l <= min(o,c)): return False
    if tv < 0 or tv > 1e9: return False
    if sp < 0 or sp > 100000: return False
    return True
best=(0,0)
for S in range(502, min(502+400, N-REC*10)):
    ok=0
    for i in range(S, min(S+REC*300, N-REC+1), REC):
        ts,o,h,l,c = struct.unpack_from('<qdddd', data, i)
        tv = struct.unpack_from('<q', data, i+48)[0]
        sp,rv = struct.unpack_from('<ii', data, i+56)
        if plausible(ts,o,h,l,c,tv,sp): ok+=1
    if ok>best[0]: best=(ok,S)
print("best offset:", best[1], "plausible/300:", best[0])
S=best[1]
for i in range(S, S+REC*6, REC):
    ts,o,h,l,c = struct.unpack_from('<qdddd', data, i)
    tv = struct.unpack_from('<q', data, i+48)[0]
    sp,rv = struct.unpack_from('<ii', data, i+56)
    print(f"{datetime.datetime.utcfromtimestamp(ts)} O={o:.2f} H={h:.2f} L={l:.2f} C={c:.2f} tv={tv} sp={sp} rv={rv}")
