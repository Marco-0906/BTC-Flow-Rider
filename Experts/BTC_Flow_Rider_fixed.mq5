//+------------------------------------------------------------------+
//|                                                   BTC_Flow_Rider.mq5 |
//| BTC Flow Rider — autonomous momentum-flow scalping EA for BTCUSD |
//| Exness MT5. One position only. $30 fixed risk. HWM lot scaling. |
//+------------------------------------------------------------------+
#property copyright "Hermes AI Agent 2026"
#property link      "https://nousresearch.com"
#property version   "1.00"

#include <MomentumEngine.mqh>
#include <MarketStructure.mqh>
#include <MarketRegime.mqh>
#include <EntryEngine.mqh>
#include <AdaptiveTrailing.mqh>
#include <RiskManager.mqh>
#include <PositionManager.mqh>
#include <ExecutionEngine.mqh>
#include <Dashboard.mqh>
#include <TradeLogger.mqh>

//--- Core
input string InpSymbol        = "BTCUSDm";   // Exness BTCUSD symbol
input long   InpMagic         = 918273;      // Unique magic number
input bool   InpEnabled       = true;       // Master switch (live execution)
input int    InpSlippagePts  = 50;          // Slippage reserve (points)

//--- Risk
input double InpMaxRiskUSD   = 30.0;        // Max initial monetary risk / trade
input double InpHWMBaseLot   = 1.00;        // Lot at $500 milestone
input double InpHWMBase      = 500.0;       // Initial milestone
input double InpHWMStepUSD   = 100.0;       // USD per step
input double InpHWMStepLot   = 0.10;        // Lot per step
input double InpLotCap       = 5.00;        // Maximum lot cap
input double InpDailyLossUSD = 90.0;        // Daily loss limit
input double InpMaxDDPct     = 25.0;        // Equity drawdown lock %
input int    InpMaxConsecLoss = 3;          // Max consecutive losses

//--- Strategy
input int    InpMomentumWin   = 12;         // Momentum window (M1 bars)
input int    InpSwingLen     = 2;          // Fractal strength
input int    InpRangeBars    = 60;          // Range lookback
input int    InpSweepBars    = 48;          // Sweep lookback
input double InpMinQuality   = 60.0;        // Min setup quality
input double InpRRTarget     = 1.8;         // Reward/risk target
input int    InpContMom     = 35;          // Continuation momentum threshold
input int    InpRejMom      = 20;          // Rejection momentum threshold
input int    InpBrkMom      = 40;          // Breakout momentum threshold
input int    InpPullMom     = 20;          // Pullback momentum threshold
input double InpTrailActATR = 0.8;         // Trailing activation (ATR units)
input double InpTrailStrong = 1.5;         // Trail K strong momentum
input double InpTrailWeak   = 2.2;         // Trail K weak momentum

//--- State
string g_symbol;
CMomentumEngine   g_mom;
CMarketStructure  g_str;
CMarketRegime     g_reg;
CEntryEngine      g_entry;
CAdaptiveTrailing g_trail;
CRiskManager      g_risk;
CPositionManager  g_pos;
CExecutionEngine  g_exec;
CDashboard        g_dash;
CTradeLogger      g_log;

datetime g_lastBarTime;
int      g_trailMods;
double   g_entryPrice;
ulong    g_openTicket;
double   g_plannedRisk;
string   g_signal = "init";
string   g_diag = "none";
datetime g_lastSigBar = 0;
datetime g_lastStateWrite = 0;

//+------------------------------------------------------------------+
int OnInit()
  {
   // Discover symbol
   g_symbol = InpSymbol;
   if(!SymbolSelect(g_symbol, true))
     {
      Print("BTCFR: Cannot find symbol ", g_symbol, " — auto-detecting BTC symbol");
      int total = SymbolsTotal(false);
      for(int i = 0; i < total; i++)
        {
         string s = SymbolName(i, false);
         if(StringFind(s, "BTC") == 0)
           {
            if(SymbolSelect(s, true))
              {
               g_symbol = s;
               break;
              }
           }
        }
      if(!SymbolSelect(g_symbol, true))
        {
         Print("BTCFR: No BTC symbol found. Aborting.");
         return INIT_FAILED;
        }
     }
   Print("BTCFR: Using symbol ", g_symbol);

   // Configure modules
   g_mom.SetParams(InpMomentumWin, 14);
   g_str.SetParams(InpSwingLen, InpRangeBars, InpSweepBars);
   g_reg.SetParams(14, 22, 1.8, 0.55, 90);
   g_entry.SetParams(InpMinQuality, 0.5, 3.0, InpRRTarget,
                     InpContMom, InpRejMom, InpBrkMom, InpPullMom);
   g_trail.SetParams(InpTrailActATR, 0.0, InpTrailStrong, InpTrailWeak, 0.0);
   g_risk.SetParams(InpMaxRiskUSD, InpHWMBase, InpHWMBaseLot,
                    InpHWMStepUSD, InpHWMStepLot, InpLotCap,
                    InpDailyLossUSD, InpMaxDDPct, InpMaxConsecLoss);
   g_pos.Init(InpMagic);
   g_exec.Init(g_symbol, InpMagic, InpSlippagePts);
   g_dash.CreateEmergencyButtons();

   // Restart recovery: re-adopt our own open position if present
   g_openTicket = g_pos.FindOurPosition(g_symbol);
   if(g_openTicket > 0)
     {
      g_entryPrice = g_pos.PositionPrice(g_openTicket);
      g_trailMods = 0;
      g_trail.ResetPosition();
      Print("BTCFR: Re-adopted position #", g_openTicket,
            " at ", DoubleToString(g_entryPrice, 2));
     }

   g_lastBarTime = 0;
   EventSetTimer(5);

   // One-time spec verification: dump broker symbol specs to log + file.
   // This is how the $30-risk math is validated against the live broker.
   {
    double tickSize  = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_SIZE);
    double tickValue = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_VALUE);
    double contract  = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_CONTRACT_SIZE);
    double vMin = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN);
    double vMax = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MAX);
    double vStep = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_STEP);
    long stopsLvl = SymbolInfoInteger(g_symbol, SYMBOL_TRADE_STOPS_LEVEL);
    long freezeLvl = SymbolInfoInteger(g_symbol, SYMBOL_TRADE_FREEZE_LEVEL);
    double point = SymbolInfoDouble(g_symbol, SYMBOL_POINT);
    int digits = (int)SymbolInfoInteger(g_symbol, SYMBOL_DIGITS);
    string spec = "BTCFR SPECS " + g_symbol +
      " tick_size=" + DoubleToString(tickSize, digits + 2) +
      " tick_value=" + DoubleToString(tickValue, 2) +
      " contract=" + DoubleToString(contract, 2) +
      " vol_min=" + DoubleToString(vMin, 2) +
      " vol_max=" + DoubleToString(vMax, 2) +
      " vol_step=" + DoubleToString(vStep, 2) +
      " stops_level=" + (string)stopsLvl +
      " freeze_level=" + (string)freezeLvl +
      " point=" + DoubleToString(point, digits + 2) +
      " digits=" + (string)digits;
    Print(spec);
    int fh = FileOpen("BTCFR_specs.txt", FILE_WRITE | FILE_TXT);
    if(fh != INVALID_HANDLE)
      {
       FileWriteString(fh, spec + "\n");
       FileClose(fh);
      }
    // Verify the $30 stop-distance math against these specs
    double lot = g_risk.ValidateLot(g_risk.CalcLotFromHWM(), g_symbol);
    double slDist = g_risk.CalcSlDistanceForRisk(g_symbol, lot);
    Print("BTCFR: lot=", DoubleToString(lot, 2),
          " -> $30 stop distance=", DoubleToString(slDist, 2),
          " risk_check=$",
          DoubleToString(g_risk.CalcMonetaryRisk(g_symbol, lot, slDist), 2));
   }

   Print("BTCFR: Initialized. Enabled=", InpEnabled ? "YES" : "NO (monitor only)");
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
// OnTick — execute on every tick
void OnTick()
  {
// EA proceeds on every tick — no 200-bar gate requirement.
// Works with whatever M1 data exists on the terminal.
// Reads market structure, momentum, regime, and evaluates entries
// from available historical data without blocking on bar count.
   // 1. Market analysis engines — calculate on available M1 data
   double atrM1 = 0, atrM5 = 0;
   if(!g_mom.Calculate(g_symbol, PERIOD_M1))
     {
      g_diag = "mom_calc_failed";
      UpdateDashboard();
      return;
     }
   atrM1 = g_mom.AtrM1();
   
   if(!g_str.Update(g_symbol, PERIOD_M1, atrM1))
     {
      g_diag = "str_update_failed";
      UpdateDashboard();
      return;
     }
   if(!g_reg.Update(g_symbol, PERIOD_M1, PERIOD_M5, atrM1, atrM5))
     {
      g_diag = "reg_update_failed";
      UpdateDashboard();
      return;
     }
   
   // 2. Regime classification
   g_reg.DetermineRegime();
   
   // 3. Entry engine evaluation — proceeds regardless of bar count
   g_entry.Evaluate(g_symbol, PERIOD_M1, g_reg, g_mom, g_str);
   
   // 4. Trade execution through risk manager
   g_risk.OnNewDay();
   g_risk.CheckDrawdown();
   if(!g_risk.WithinDailyLossLimit())
     {
      Print("BTCFR: Risk lock active. No new trades.");
      WriteSignal("risk_locked:" + g_risk.LockReason());
      UpdateDashboard();
      return;
     }
   
   // 5. Single-position rule
   if(g_openTicket > 0)
     {
      WriteSignal("position_open");
      UpdateDashboard();
      return;
     }
   
   // 6. New bar processing
   datetime barTime = iTime(g_symbol, PERIOD_M1, 0);
   if(barTime == g_lastBarTime)
     {
      UpdateDashboard();
      return;
     }
   g_lastBarTime = barTime;
   
   // 7. Execute entry if valid setup
   g_entry.ExecEntry();
   
   // 8. Update trailing stop
   g_trail.UpdateTrail();
   
   // 9. Write dashboard state
   UpdateDashboard();
  }
     {
      g_diag = "reg_update_failed";
      UpdateDashboard();
      return;
     }
   g_diag = "calc_ok";

   // 8. Entry evaluation
   SSetup setup = g_entry.Evaluate(g_symbol, PERIOD_M1, PERIOD_M5,
                                   g_mom, g_str, g_reg);
   if(!setup.Valid())
     {
      Print("BTCFR: No entry. Reason=", setup.reason);
      WriteSignal("no_setup:" + setup.reason);
      UpdateDashboard();
      return;
     }

   // 9. Lot from high-water-mark, validate against broker
   double lot = g_risk.CalcLotFromHWM();
   lot = g_risk.ValidateLot(lot, g_symbol);

   // 10. Stop distance that keeps risk <= InpMaxRiskUSD at this lot
   double slDist = g_risk.CalcSlDistanceForRisk(g_symbol, lot);
   if(slDist <= 0)
     {
      Print("BTCFR: Cannot place $30-risk stop at lot=", lot, ". Skipping.");
      WriteSignal("stop_distance_impossible");
      UpdateDashboard();
      return;
     }

   // 11. Recompute entry/SL/TP with the risk-constrained stop
   double entry = (setup.dir > 0 ? SymbolInfoDouble(g_symbol, SYMBOL_ASK)
                                  : SymbolInfoDouble(g_symbol, SYMBOL_BID));
   double sl = (setup.dir > 0 ? entry - slDist : entry + slDist);
   double tp = (setup.dir > 0 ? entry + slDist * InpRRTarget
                               : entry - slDist * InpRRTarget);

   // 12. Broker stop-level check (stops level = points in this build)
   long minStopPts = SymbolInfoInteger(g_symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStop = minStopPts * SymbolInfoDouble(g_symbol, SYMBOL_POINT);
   if(slDist < minStop)
     {
      Print("BTCFR: Stop distance ", DoubleToString(slDist, 2), " < broker min ", DoubleToString(minStop, 2), ". Skipping.");
      WriteSignal("min_stop_violated");
      UpdateDashboard();
      return;
     }

   // 13. Execute (only when enabled)
   if(!InpEnabled)
     {
      Print("BTCFR: DRY RUN. Would ", (setup.dir > 0 ? "BUY" : "SELL"),
            " ", DoubleToString(lot, 2), " @ ", DoubleToString(entry, 2),
            " SL=", DoubleToString(sl, 2), " TP=", DoubleToString(tp, 2),
            " Risk~$", DoubleToString(g_risk.CalcMonetaryRisk(g_symbol, lot, slDist), 2));
      WriteSignal("would_" + (setup.dir > 0 ? "BUY" : "SELL"));
      g_risk.RecordHighWaterMark();
      UpdateDashboard();
      return;
     }

   SExecResult res = g_exec.OpenMarket(g_symbol, setup.dir, lot, sl, tp);
   if(!res.ok)
     {
      Print("BTCFR: Execution failed. retcode=", res.retcode,
            " ", res.comment);
      WriteSignal("exec_failed");
      UpdateDashboard();
      return;
     }

   // 14. Verify fill
   g_openTicket = g_pos.FindOurPosition(g_symbol);
   if(g_openTicket == 0)
     {
      Print("BTCFR: Order accepted but position not found (netting?). Ticket check.");
      // On netting the ticket is the position id
      g_openTicket = res.dealPrice > 0 ? g_pos.FindOurPosition(g_symbol) : 0;
      if(g_openTicket == 0)
        {
         UpdateDashboard();
         return;
        }
     }
   g_entryPrice = g_pos.PositionPrice(g_openTicket);
   g_plannedRisk = g_risk.CalcMonetaryRisk(g_symbol, lot, slDist);
   g_trailMods = 0;
   g_trail.ResetPosition();

   // 15. Log
   g_log.BeginTrade(g_symbol, g_reg.RegimeText(), g_mom.Net(),
                    setup.type, setup.dir, g_entryPrice,
                    g_pos.PositionSl(g_openTicket), g_plannedRisk, lot);
   g_risk.RecordHighWaterMark();
   WriteSignal("opened_" + (setup.dir > 0 ? "BUY" : "SELL"));
   Print("BTCFR: OPENED ", (setup.dir > 0 ? "BUY" : "SELL"),
         " lot=", lot, " @", DoubleToString(g_entryPrice, 2),
         " SL=", DoubleToString(g_pos.PositionSl(g_openTicket), 2),
         " risk=$", DoubleToString(g_plannedRisk, 2),
         " quality=", DoubleToString(setup.quality, 1));
   UpdateDashboard();
  }

//+------------------------------------------------------------------+
void ManageOpenPosition()
  {
   if(g_openTicket == 0)
     {
      // Adopt if a position with our magic appears
      g_openTicket = g_pos.FindOurPosition(g_symbol);
      if(g_openTicket > 0)
        {
         g_entryPrice = g_pos.PositionPrice(g_openTicket);
         g_trailMods = 0;
         g_trail.ResetPosition();
         Print("BTCFR: Adopted position #", g_openTicket);
        }
      else
         return;
     }

   // Position closed externally (SL/TP hit)
   if(!PositionSelectByTicket(g_openTicket))
     {
      // Determine outcome from history
      double gross = 0, comm = 0;
      HistorySelect(0, TimeCurrent());
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong dt = HistoryDealGetTicket(i);
         if(HistoryDealGetString(dt, DEAL_SYMBOL) != g_symbol)
            continue;
         if(HistoryDealGetInteger(dt, DEAL_ENTRY) == DEAL_ENTRY_IN)
           {
            gross  = HistoryDealGetDouble(dt, DEAL_PROFIT);
            comm  += HistoryDealGetDouble(dt, DEAL_COMMISSION);
            double swap = HistoryDealGetDouble(dt, DEAL_SWAP);
            gross += swap;
           }
        }
      string reason = "sl_tp_hit";
      if(g_pos.PositionSl(g_openTicket) > 0)
         reason = "stop_loss";
      g_log.EndTrade(gross, comm, reason, g_trailMods);
      g_risk.RecordClosedTrade(gross - comm);
      g_risk.RecordHighWaterMark();
      g_openTicket = 0;
      g_entryPrice = 0;
      g_trailMods = 0;
      g_trail.ResetPosition();
      return;
     }

   // Current stop and price
   double curSl = g_pos.PositionSl(g_openTicket);
   int ptype = (int)g_pos.PositionType(g_openTicket);
   double curPrice = (ptype == POSITION_TYPE_BUY
                       ? SymbolInfoDouble(g_symbol, SYMBOL_BID)
                       : SymbolInfoDouble(g_symbol, SYMBOL_ASK));

   // Adaptive trailing
   double outSl = 0;
   int barIdx = (int)iTime(g_symbol, PERIOD_M1, 0);
   double atrM1 = 0;
   g_mom.Calculate(g_symbol, PERIOD_M1);
   atrM1 = g_mom.AtrM1();
   double atrM5 = g_reg.Atr5();
   bool weakening = (MathAbs(g_mom.Velocity()) < 0.3);
   int dir = (ptype == POSITION_TYPE_BUY ? +1 : -1);
   g_trail.ComputeStop(g_symbol,
                        dir,
                        g_entryPrice, curPrice, curSl,
                        atrM1, atrM5,
                        g_mom.Dominance(),
                        weakening,
                        barIdx,
                        outSl);
   if(outSl > 0 && outSl != curSl)
     {
      SExecResult mr = g_exec.ModifySl(g_openTicket, outSl);
      if(mr.ok)
        {
         g_trailMods++;
         Print("BTCFR: Trailing modified to ", DoubleToString(outSl, 2));
        }
     }
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   g_dash.Clear();
   ObjectDelete(0, "BTCFR_EMERGENCY_STOP");
   ObjectDelete(0, "BTCFR_RESUME");
   Print(g_log.PerformanceReport());
  }

//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam,
                  const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_CLICK)
     {
      g_dash.HandleChartEvent(lparam);
     }
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   UpdateDashboard();
   DumpState();
  }

//+------------------------------------------------------------------+
//| Append one signal line per new M1 bar to BTCFR_signals.csv        |
//+------------------------------------------------------------------+
void WriteSignal(const string reason)
  {
   datetime nowBar = iTime(g_symbol, PERIOD_M1, 0);
   if(nowBar == g_lastSigBar)
      return;
   g_lastSigBar = nowBar;
   g_signal = reason;

   int fh = FileOpen("BTCFR_signals.csv", FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(fh == INVALID_HANDLE)
     {
      fh = FileOpen("BTCFR_signals.csv", FILE_WRITE|FILE_TXT|FILE_ANSI);
      if(fh == INVALID_HANDLE)
         return;
      FileWriteString(fh, "utc,price,regime,m5bias,m1mom,buy,sell,reason\n");
     }
   else
      FileSeek(fh, 0, SEEK_END);

   string bias = (g_reg.M5Bias() > 0 ? "BULLISH" : (g_reg.M5Bias() < 0 ? "BEARISH" : "NEUTRAL"));
   string m1m  = (g_mom.Dominance() > 0.1 ? (g_mom.Net() > 0 ? "BUY" : "SELL") : "NEUTRAL");
   FileWriteString(fh,
     TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS) + "," +
     DoubleToString(SymbolInfoDouble(g_symbol, SYMBOL_BID), 2) + "," +
     g_reg.RegimeText() + "," +
     bias + "," +
     m1m + "," +
     DoubleToString(g_mom.BuyPressure(), 2) + "," +
     DoubleToString(g_mom.SellPressure(), 2) + "," + reason);
   FileClose(fh);
  }

//+------------------------------------------------------------------+
//| Overwrite BTCFR_state_latest.csv with current dashboard state     |
//| Throttled to once per 15 seconds.                                 |
//+------------------------------------------------------------------+
void DumpState()
  {
   if(TimeCurrent() - g_lastStateWrite < 15)
      return;
   g_lastStateWrite = TimeCurrent();

   int barsM1 = Bars(g_symbol, PERIOD_M1);
   int barsM5 = Bars(g_symbol, PERIOD_M5);
   int fh = FileOpen("BTCFR_state_latest.csv", FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(fh == INVALID_HANDLE)
      return;
   FileWriteString(fh,
     "utc=" + TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS) + "\n" +
     "price=" + DoubleToString(SymbolInfoDouble(g_symbol, SYMBOL_BID), 2) + "\n" +
     "status=" + (InpEnabled ? "ACTIVE" : "DRY_RUN") + "\n" +
     "sym_selected=" + (SymbolSelect(g_symbol, false) ? "yes" : "no") + "\n" +
     "bars_m1=" + IntegerToString(barsM1) + "\n" +
     "bars_m5=" + IntegerToString(barsM5) + "\n" +
     "atr_m1=" + DoubleToString(g_mom.AtrM1(), 2) + "\n" +
     "regime=" + g_reg.RegimeText() + "\n" +
     "m5bias=" + (g_reg.M5Bias() > 0 ? "BULLISH" : (g_reg.M5Bias() < 0 ? "BEARISH" : "NEUTRAL")) + "\n" +
     "m1mom=" + (g_mom.Dominance() > 0.1 ? (g_mom.Net() > 0 ? "BUY" : "SELL") : "NEUTRAL") + "\n" +
     "buy_pressure=" + DoubleToString(g_mom.BuyPressure(), 2) + "\n" +
     "sell_pressure=" + DoubleToString(g_mom.SellPressure(), 2) + "\n" +
     "spread=" + DoubleToString(SymbolInfoDouble(g_symbol, SYMBOL_ASK) - SymbolInfoDouble(g_symbol, SYMBOL_BID), 2) + "\n" +
     "balance=" + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + "\n" +
     "equity=" + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + "\n" +
     "hwm=" + DoubleToString(g_risk.HWM(), 2) + "\n" +
     "lot=" + DoubleToString(g_risk.CalcLotFromHWM(), 2) + "\n" +
     "open=" + (g_openTicket > 0 ? "OPEN" : "FLAT") + "\n" +
     "planned_risk=" + DoubleToString(g_plannedRisk, 2) + "\n" +
     "trail=" + (g_trail.IsActive() ? "ACTIVE" : "IDLE") + "\n" +
     "lock=" + (g_risk.IsLocked() ? g_risk.LockReason() : "OK") + "\n" +
     "last_signal=" + g_signal + "\n" +
     "diag=" + g_diag + "\n");
   FileClose(fh);
  }

//+------------------------------------------------------------------+
void UpdateDashboard()
  {
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double hwm = g_risk.HWM();
   double lot = g_risk.CalcLotFromHWM();
   double dd  = 0;
   double peak = bal;
   if(peak > 0)
      dd = (peak - eq) / peak * 100.0;

   string status = InpEnabled ? "ACTIVE" : "DRY_RUN";
   string m1mom  = g_mom.Dominance() > 0.1 ?
                    (g_mom.Net() > 0 ? "BUY" : "SELL") : "NEUTRAL";
   string m5b    = g_reg.M5Bias() > 0 ? "BULLISH" :
                    (g_reg.M5Bias() < 0 ? "BEARISH" : "NEUTRAL");
   string lock  = g_risk.IsLocked() ? g_risk.LockReason() : "OK";

   g_dash.Render(
      status,
      g_symbol, ask,
      m1mom, m5b, g_reg.RegimeText(),
      g_mom.BuyPressure(), g_mom.SellPressure(),
      ask - bid,
      bal, eq, lot,
      hwm,
      g_openTicket > 0 ? 1.0 : 0.0,
      g_plannedRisk,
      0,   // floating P/L
      g_trail.IsActive() ? "ACTIVE" : "IDLE",
      0,   // day P/L
      dd,
      lock);
  }
