data = open("BTCFR_m1_data.csv","rb").read()
print("raw bytes first 2:", data[:2].hex())
print("raw bytes first 100:", data[:100].hex())
# simple test: just show raw char count
print("total bytes:", len(data))
# look for first 5 bytes as chars
print("first 20 raw:", [c for c in data[:20]])
