# BTC Flow Rider — Installation

## 1. Where the project lives

- **Source tree (this repo):** `/home/crown_257/BTC-Flow-Rider/`
- **Live MT5 tree (portable Exness install):**
  `/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5 EXNESS/`
- The EA is compiled into the MT5 tree's `MQL5\Experts\` and its modules
  into `MQL5\Include\`.

## 2. Compile (from source tree)

```bash
cd /home/crown_257
cp BTC-Flow-Rider/Experts/BTC_Flow_Rider.mq5 \
   ".wine/drive_c/Program Files/MetaTrader 5 EXNESS/MQL5/Experts/"
cp BTC-Flow-Rider/Include/*.mqh \
   ".wine/drive_c/Program Files/MetaTrader 5 EXNESS/MQL5/Include/"
```

```bash
cd "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5 EXNESS"
TERM=xterm-256color WINEPREFIX=/home/crown_257/.wine \
  wine MetaEditor64.exe /compile:"MQL5\Experts\BTC_Flow_Rider.mq5" \
     /log:"compile_btc.log" /quiet
# read the result (UTF-16LE):
iconv -f UTF-16LE -t UTF-8 compile_btc.log
```

Expected: `Result: 0 errors, 0 warnings`. The binary is
`MQL5\Experts\BTC_Flow_Rider.ex5`.

## 3. Attach to a chart

1. Start the Exness terminal (demo account `Exness-MT5Trial15`).
2. Open a **BTCUSDm** chart, set timeframe **M1** (the EA also needs M5
   history — it will be downloaded automatically).
3. Navigate to `Experts → BTC_Flow_Rider`, double-click to attach it.
4. On first attach MT5 asks permission to:
   - *Allow live trading* — **keep OFF** for demo/dry-run (InpEnabled=false).
   - *Allow DLL* — not needed.
   - *Allow Algo Trading* — the terminal itself must have
     **AutoTrading / Algo Trading enabled** in the Tools menu, otherwise
     the EA runs but never sends orders.
5. The EA prints `BTCFR: ...` lines in the Experts/News tab and renders a
   text dashboard on the chart with two clickable buttons:
   - **EMERGENCY STOP** — sets a persistent global lock; no new trades.
   - **RESUME** — clears the lock.

## 4. State files (restart-safe)

| File | Purpose |
|---|---|
| `MQL5\Files\BTCFR_<login>_hwm` | high-water-mark lot-scaling state |
| `MQL5\Files\BTC_Flow_Rider_trades.csv` | trade journal |
| Global var `BTCFR_LOCKED` | dashboard emergency lock |

Reattaching the EA does **not** reset the high-water mark: it is read back
from the HWM file on `OnInit`. To reset scaling intentionally, delete the
`BTCFR_<login>_hwm` file while the terminal is closed.

## 5. Uninstall

Delete `BTC_Flow_Rider.mq5/.ex5` from `MQL5\Experts\`, the ten `*.mqh`
modules from `MQL5\Include\`, and the state files above.
