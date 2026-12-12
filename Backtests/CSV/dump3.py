data = open("BTCFR_m1_data.csv","rb").read()
# find first newline position after utf-16 header
txt = data.decode("utf-16-le")
# literally: split on newline
parts = txt.split("\n")
print("split on \\n gave", len(parts), "parts")
# what does the first part look like?
for p in parts:
    print("part:", repr(p[:80]) if p else "(empty)")
    break
# look for \r\n
parts2 = txt.split("\r\n")
print("split on \\r\\n gave", len(parts2), "parts")
for p in parts2[:3]:
    print("cr lf part:", repr(p[:80]) if p else "(empty)")
