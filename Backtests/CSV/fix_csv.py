data = open("BTCFR_m1_data.csv","rb").read()
if data[:2] == b'\xff\xfe': data = data[2:]
txt = data.decode("utf-16-le")

# The file has: BOM + header line "utc,open,high,low,close,tick_volume,spread" then all records
# But they're all on one line after the header. We need to split them.
# Pattern: each record starts with a unix timestamp (10-13 digits) followed by 6 comma-separated fields
# After the header, the rest is all records concatenated

# First, strip the header
header = "utc,open,high,low,close,tick_volume,spread"
if txt.startswith(header):
    txt = txt[len(header):]
    
# Now txt starts with the first record data
# Each record: timestamp,open,high,low,close,tick_volume,spread
# But they're all concatenated without newlines. We need to insert newlines before each new timestamp.

import re
# Find all timestamps (sequences of digits at the start of records)
# A timestamp is typically 10-13 digits representing unix epoch seconds
timestamps = re.findall(r'^\d+', txt, re.MULTILINE)
# Actually the timestamps aren't at line starts since it's one line.
# Let's find them by pattern: a number followed by comma and then price-like floats
# Strategy: split on the pattern of a digit sequence followed by 6 commas and more digits

# Let's just manually reconstruct: 
# The first record we know starts at index where first price appears
# From earlier analysis: first record is "1791014040,84544.9400000000,84577.1600000000,84544.9400000000,84577.1600000000,50,10001791014100"
# Wait that had 8 fields. Let me re-analyze.

# From the earlier successful split:
# After splitting on "utc,open" we got 2 parts: the header repeated, then the records
# Let me use that approach

if txt.startswith("utc,open"):
    txt = txt[len("utc,open"):]

# Now txt has records concatenated. Let's split on the pattern where a new record starts.
# Each record has: timestamp(10-13 digits), then 6 comma-separated values
# But the tricky part is the last field of one record bleeds into the next.

# Let me try a different approach: use the fact that we know record size ~64 bytes
# Total bytes: 17087712. Estimated records: 266995
# So each record is about 17087712/266995 ≈ 64 bytes

# Let's try splitting by finding where each new timestamp starts
# We'll look for the pattern: a number (timestamp) followed by comma and a float

import re
# Find all positions where a new record likely starts
# A new record starts with a unix timestamp (10-13 digits) followed by comma
pattern = re.compile(r'(\d{10,13}),')
matches = list(pattern.finditer(txt))
print(f"Found {len(matches)} potential record starts")

# Now split the text at each match position
records = []
prev_end = 0
for i, m in enumerate(matches):
    start = m.start()
    if i == 0:
        # First record starts at position 0 (after header was stripped)
        record_text = txt[start:]
        # Find where this record ends - either at next match or reasonable length
        if i+1 < len(matches):
            record_text = txt[start:matches[i+1].start()]
        else:
            record_text = txt[start:]
    else:
        record_text = txt[start:matches[i].start() if i+1 < len(matches) else len(txt)]
    
    # Validate: should have 7 comma-separated fields
    fields = record_text.split(",")
    if len(fields) >= 7:
        records.append(record_text[:100])  # just show first bit
    prev_end = matches[i].end()

print(f"Successfully extracted {len(records)} records")
if records:
    print("First record snippet:", records[0][:80])
    print("Second record snippet:", records[1][:80])

# Now write proper CSV
with open("BTCFR_m1_data_final.csv", "w", encoding="utf-8") as f:
    f.write("utc,open,high,low,close,tick_volume,spread\n")
    # Write the header + first few records for testing
    # Actually let's write all records properly
    # We need to properly split each record into 7 fields
    # Let's try a different approach: split the entire txt by the pattern
    
print("\n--- Attempting full CSV write ---")
with open("BTCFR_m1_data_final.csv", "w", encoding="utf-8") as f:
    f.write("utc,open,high,low,close,tick_volume,spread\n")
    # Split on pattern that identifies record boundaries
    # Each record: timestamp,open,high,low,close,tick_volume,spread
    # We'll use regex to find all matches of 7-field records
    record_pattern = re.compile(r'(\d{10,13}),([\d.]+),([\d.]+),([\d.]+),([\d.]+),(\d+),(\d+)')
    for m in record_pattern.finditer(txt):
        f.write(m.group(0) + "\n")

print("CSV write complete")
