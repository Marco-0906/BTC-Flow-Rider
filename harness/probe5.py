import struct, datetime
f = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/Bases/Exness-MT5Trial15/history/BTCUSDm/2026.hcc"
data = open(f,'rb').read()
N = len(data)
# scan for 4 consecutive plausible float64 prices 8 bytes apart (o,h,l,c)
hits = []
i = 512
while i + 32 < N:
    vals = struct.unpack_from('<dddd', data, i)
    o,h,l,c = vals
    if (5000 < o < 300000 and h >= max(o,c) and l <= min(o,c) and h-l > 0 and (h-o<5000) and (c-l<5000)):
        ts = struct.unpack_from('<q', data, i-8)[0]
        hits.append((i-8, ts, o, c))
    i += 8
print("hits:", len(hits))
if hits:
    first = hits[0]; last = hits[-1]
    print("first rec @", first[0], "ts=", first[1])
    print("last rec @", last[0], "ts=", last[1])
    if first[1] > 0 and first[1] < 4e9:
        try:
            print("first as unix:", datetime.datetime.fromtimestamp(first[1], datetime.UTC))
            print("last as unix:", datetime.datetime.fromtimestamp(last[1], datetime.UTC))
        except Exception as e:
            print("unix decode fail:", e)
    # check spacing between consecutive hits
    sp = [hits[k+1][0]-hits[k][0] for k in range(min(5,len(hits)-1))]
    print("record spacing:", sp)
