#!/usr/bin/env python3
"""Monitor BTC Flow Rider EA state and signals in real-time."""
import csv
import os
import time
import sys

STATE_FILE = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/MQL5/Files/BTCFR_state_latest.csv"
SIGNALS_FILE = "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5/MQL5/Files/BTCFR_signals.csv"
LOG_FILE = "/home/crown_257/BTC-Flow-Rider/monitor_log.txt"

def read_csv_first_row(path):
    try:
        with open(path, "rb") as f:
            raw = f.read()
        if raw[:2] == b"\xff\xfe":
            raw = raw[2:]
        text = raw.decode("utf-16-le")
        lines = [l for l in text.split("\n") if l.strip()]
        if lines:
            return lines[0]  # first row
    except Exception as e:
        return None
    return None

def parse_state(csv_line):
    state = {}
    for part in csv_line.split("\n"):
        if "=" in part:
            k, v = part.split("=", 1)
            state[k.strip()] = v.strip()
    return state

def safe_float(v):
    try:
        return float(v)
    except:
        return None

def main():
    print(f"=== BTC Flow Rider Monitor ===")
    print(f"State file: {STATE_FILE}")
    print(f"Signals file: {SIGNALS_FILE}")
    print(f"Logging to: {LOG_FILE}")
    print("Press Ctrl+C to stop\n")
    
    last_signal_count = 0
    with open(LOG_FILE, "w") as log:
        log.write(f"BTC Flow Rider Monitor started at {time.strftime('%Y-%m-%d %H:%M:%S')}\n")
    
    try:
        while True:
            state_line = read_csv_first_row(STATE_FILE)
            if state_line:
                state = parse_state(state_line)
                with open(LOG_FILE, "a") as log:
                    timestamp = time.strftime('%H:%M:%S')
                    regime = state.get('regime', '-')
                    m1mom = state.get('m1mom', '-')
                    buy_p = state.get('buy_pressure', '-')
                    sell_p = state.get('sell_pressure', '-')
                    last_signal = state.get('last_signal', '-')
                    # Convert to comparable values
                    buy_p_val = safe_float(buy_p)
                    sell_p_val = safe_float(sell_p)
                    entry = f"[{timestamp}] regime={regime} m1mom={m1mom} buyP={buy_p_val if buy_p_val is not None else 'N/A':>6} sellP={sell_p_val if sell_p_val is not None else 'N/A':>6} lastSignal={last_signal}"
                    log.write(entry + "\n")
                    print(entry, end="\r")
            
            try:
                with open(SIGNALS_FILE, "r") as sf:
                    lines = sf.read().strip().split("\n")
                    new_count = len([l for l in lines if l.strip()])
                    if new_count != last_signal_count:
                        with open(LOG_FILE, "a") as log:
                            timestamp = time.strftime('%H:%M:%S')
                            log.write(f"[{timestamp}] New signals detected: {new_count - last_signal_count}\n")
                            print(f"New signals: {new_count - last_signal_count}")
                        last_signal_count = new_count
            except Exception:
                pass
            
            time.sleep(30)
    except KeyboardInterrupt:
        print("\nMonitor stopped by user")
        with open(LOG_FILE, "a") as log:
            log.write(f"Monitor stopped at {time.strftime('%Y-%m-%d %H:%M:%S')}\n")

if __name__ == "__main__":
    main()
