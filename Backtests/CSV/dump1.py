import datetime, sys
data = open("BTCFR_m1_data.csv","rb").read()
# strip BOM first two bytes if present
if data[:2] == b'\xff\xfe': data = data[2:]
text = data.decode("utf-16-le")
lines = text.split("\n")
print("lines in split:", len(lines))
# keep only real content lines
good = [l for l in lines if l.strip() and not l.startswith("utc,open")]
print("good lines:", len(good))
if good:
    hdr = good[0]
    print("header:", hdr[:60])
    # data line 1
    parts = good[1].split(",")
    print("data[1] parts:", len(parts))
    print("data[1] first 3:", parts[:3])
    if len(parts) >= 2:
        t0 = int(parts[0])
        t1 = int(good[-1].split(",")[0])
        print("range ts:", t0, "-", t1)
        print("from:", datetime.datetime.fromtimestamp(t0, datetime.UTC))
        print("last close:", good[-1].split(",")[4])
