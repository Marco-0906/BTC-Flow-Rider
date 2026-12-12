import struct
f = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/Bases/Exness-MT5Trial15/history/BTCUSDm/2026.hcc"
data = open(f,'rb').read()
# UTF-16LE text portion from offset 4?
txt = data[:4096].decode('utf-16-le', errors='replace')
print(repr(txt[:1500]))
