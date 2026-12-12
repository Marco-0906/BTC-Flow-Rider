# BTC Flow Rider — Exness MT5 Autonomous BTCUSD EA

BTC Flow Rider is a modular MQL5 Expert Advisor for momentum-flow scalping of
Exness **BTCUSD CFD** on the M1 entry timeframe, with M5 market context.

> **Status: development / demo-ready.** Live execution is disabled by default
> (`InpEnabled = false`). Real-money trading stays off until explicitly
> enabled by the account owner.

---

## 1. What it does

The EA translates a discretionary momentum-flow workflow into deterministic,
testable logic:

- **Momentum Flow Engine** (M1) — normalized buying/selling pressure from
  candle displacement vs ATR, velocity, consecutive candles, wick rejection
  and broker tick-volume.
- **Micro Structure Engine** — swing highs/lows, short-term range, liquidity
  sweeps and pullback zones.
- **Market Regime Classifier** — bull-trend / bear-trend / range / high-vol /
  low-vol / abnormal, from M5 ADX + slope + ATR, plus M1 data-sanity checks.
- **Entry Engine** — four independently-testable entry types
  (continuation, rejection, breakout, pullback) with a 0–100 setup-quality
  score and hard rejection gates (spread, extension, reward, structure).
- **Adaptive Trailing** — volatility- and momentum-adaptive stop that only
  ratchets in the profit direction.
- **High-Water-Mark lot scaling** with a **fixed $30 initial monetary risk**
  per trade and one-position-at-a-time.

## 2. Project layout

```
BTC-Flow-Rider/
    Experts/
        BTC_Flow_Rider.mq5      # main EA
    Include/
        MomentumEngine.mqh
        MarketStructure.mqh
        MarketRegime.mqh
        EntryEngine.mqh
        AdaptiveTrailing.mqh
        RiskManager.mqh
        PositionManager.mqh
        ExecutionEngine.mqh
        Dashboard.mqh
        TradeLogger.mqh
    Config/
        BTC_Flow_Rider_Demo.set
        BTC_Flow_Rider_Live.set
    Backtests/
        Reports/
        CSV/
    Logs/
    Documentation/
        INSTALLATION.md
        STRATEGY.md
        RISK_MANAGEMENT.md
        TEST_RESULTS.md
        LIVE_DEPLOYMENT.md
    README.md
```

At compile time the `Experts/` and `Include/` trees are copied into the
portable MT5 data directory:
`<MT5 data>\MQL5\` and `<MT5 data>\MQL5\Include\`.

## 3. Build

The Exness terminal is a portable Wine install on this machine. Compile with
the bundled MetaEditor:

```bash
WINEPREFIX=/home/crown_257/.wine wine \
  "/home/crown_257/.wine/drive_c/Program Files/MetaTrader 5 EXNESS/MetaEditor64.exe" \
  /compile:"MQL5\Experts\BTC_Flow_Rider.mq5" /log:"compile_btc.log" /quiet
```

`compile_btc.log` is UTF-16LE; read it with `iconv -f UTF-16LE`.

The compiled `BTC_Flow_Rider.ex5` lands next to the source in
`MQL5\Experts\`.

> **Note:** this Exness MQL5 build is old and **does not** include
> `CopyATR`/`CopyADX`, the `MqlFile` class, `ObjectInteger`, or
> `SYMBOL_TICK_*`. The source is written against the older, universally
> available APIs (`iATR`/`iADX` + `CopyBuffer`, `FileOpen`/`FileRead`,
> `ObjectFind`, `SYMBOL_TRADE_TICK_*`) so it compiles cleanly here.

## 4. Default inputs

| Input | Default | Meaning |
|---|---|---|
| `InpSymbol` | `BTCUSDm` | Exness BTCUSD symbol |
| `InpMagic` | `918273` | unique ownership tag |
| `InpEnabled` | `false` | live execution master switch |
| `InpMaxRiskUSD` | `30` | max initial monetary risk / trade |
| `InpHWMBaseLot` | `1.00` | lot at the $500 milestone |
| `InpHWMStepUSD` | `100` | USD per lot step |
| `InpHWMStepLot` | `0.10` | lot added per $100 milestone |
| `InpLotCap` | `5.00` | hard lot ceiling |
| `InpDailyLossUSD` | `90` | daily realized-loss lock |
| `InpMaxDDPct` | `25` | equity drawdown lock |
| `InpMaxConsecLoss` | `3` | consecutive-loss lock |

## 5. Safety guarantees

- **One position only.** The EA never opens a second BTCUSD position while
  one is open, and never trades both directions at once.
- **Netting guard.** On a netting account, if any *foreign* (manual or
  other-EA) position exists on the symbol the EA refuses to trade.
- **$30 fixed risk.** Stop distance is derived from the lot so planned
  initial loss ≈ $30 or less. If the broker's minimum-stop makes that
  impossible, the trade is skipped — never silently widened.
- **No averaging, no grid, no martingale, no pyramiding.**
- **Drawdown / daily-loss / consecutive-loss locks** stop new entries; they
  never raise exposure to recover.

See `RISK_MANAGEMENT.md` for the full rule set and `LIVE_DEPLOYMENT.md`
before enabling real money.

## 6. Files the EA writes

- `MQL5\Files\BTC_Flow_Rider_trades.csv` — per-trade journal.
- `MQL5\Files\BTCFR_<login>_hwm` — persistent high-water-mark state
  (survives terminal restarts; manual reset = delete this file).
- `MQL5\Files\BTCFR_LOCKED` (global variable) — dashboard emergency lock.
