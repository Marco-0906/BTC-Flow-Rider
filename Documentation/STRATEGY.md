# BTC Flow Rider — Strategy

## Philosophy

The strategy identifies **which side currently dominates** the market and only
trades when that dominance is measurable. It is a momentum-flow scalp on M1
with M5 context. It is deliberately **not** an RSI/MACD crossovers bot.

Conditions are translated into deterministic, testable rules in the entry
engine. The EA rejects most candles; it only enters when the setup quality
score passes a threshold.

## Engines

### Momentum Flow (M1)
- Candle body vs ATR(14, M1) displacement
- Price velocity across a window (ATR-normalized)
- Consecutive directional candles
- Upper/lower wick rejection on the last closed candle
- Broker tick-volume confirmation (treated as activity data, not order flow)
- Two-window swing structure (HH/HL vs LH/LL)
- Normalized **buying pressure** and **selling pressure** (0..1) plus a
  net momentum (-1..+1)

### Micro Structure
- Fractal swing highs/lows over closed candles
- Short-term range high/low (configurable lookback)
- Range breakout / failed breakout detection
- Liquidity sweeps (wick beyond a prior swing, close back inside)
- Pullback zones (38.2%–61.8% retrace of the last impulse)

### Market Regime
- M5 ADX + slope (ATR-normalized) → bull-trend / bear-trend / range
- M5 ATR vs its own average → high-vol / low-vol
- M1 bar-interval sanity → abnormal/unstable
- Unstable or high-vol regimes suppress trading.

## Entry types (configurable, independently testable)

| Type | Trigger |
|---|---|
| **Continuation** | strong M1 dominance aligned with M5 bias + velocity + structure |
| **Rejection** | wick rejection at a micro level with momentum in the rejection direction |
| **Breakout** | close beyond a short-term range boundary with strong momentum |
| **Pullback** | retrace into a pullback zone after displacement, momentum resumes |

Hard rejection gates (any of them vetoes the trade):
- excessive spread
- excessively extended price
- contradictory momentum / structure mismatch below quality threshold
- reward potential below the target R:R
- no valid stop distance (too close / too far / broker min-stop violation)
- unsuitable market regime

## Adaptive trailing
- Activates only after floating profit exceeds a configurable ATR multiple
- Trail distance scales with ATR, M5 context, momentum strength and
  volatility expansion
- **One-way ratchet**: BUY stop only moves up, SELL stop only moves down;
  never toward the initial risk
- Profit-lock floor once activated
- Modified on new M1 ticks, throttled, respecting broker stop/freeze levels

## Position management
- **One BTCUSD position at a time, ever.** No grid, no martingale, no
  averaging, no pyramiding, no opposite-direction hedge.
- Unique magic number establishes ownership.
- On **netting** accounts the EA refuses to act while any foreign position
  (manual or another EA) exists on the symbol.
- On **hedging** accounts the EA manages only its own ticket.

## Risk engine
See `RISK_MANAGEMENT.md`.
