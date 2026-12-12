//+------------------------------------------------------------------+
//|                                                    RiskManager.mqh|
//|  High-water-mark lot scaling + $30 fixed-risk + daily loss locks |
//+------------------------------------------------------------------+
#ifndef RISK_MANAGER_MQH
#define RISK_MANAGER_MQH

class CRiskManager
  {
private:
   double m_maxRiskUSD;
   double m_baseMilestone;
   double m_baseLot;
   double m_stepUSD;
   double m_stepLot;
   double m_lotCap;
   double m_dailyLossLimit;
   double m_maxDDPct;
   double m_equityPeak;
   double m_dayStartBalance;
   datetime m_dayDate;
   int      m_consecLosses;
   int      m_maxConsecLosses;
   bool     m_locked;
   string   m_lockReason;

   string StateFile()
     {
      return "BTCFR_" + (string)AccountInfoInteger(ACCOUNT_LOGIN) + "_hwm";
     }

   double ReadHWM()
     {
      double hwm = 0;
      int fh = FileOpen(StateFile(), FILE_READ | FILE_BIN);
      if(fh != INVALID_HANDLE)
        {
         double readVal = 0;
         if(FileRead(fh, readVal))
            hwm = readVal;
         FileClose(fh);
        }
      // fall back to current balance on first run
      return AccountInfoDouble(ACCOUNT_BALANCE);
     }

   void WriteHWM(double hwm)
     {
      int fh = FileOpen(StateFile(), FILE_WRITE | FILE_BIN);
      if(fh != INVALID_HANDLE)
        {
         FileWrite(fh, hwm);
         FileClose(fh);
        }
     }

public:
   CRiskManager()
     {
      m_maxRiskUSD = 30.0;
      m_baseMilestone = 500.0;
      m_baseLot = 1.0;
      m_stepUSD = 100.0;
      m_stepLot = 0.1;
      m_lotCap = 5.0;
      m_dailyLossLimit = 90.0;
      m_maxDDPct = 25.0;
      m_equityPeak = 0;
      m_dayStartBalance = 0;
      m_dayDate = 0;
      m_consecLosses = 0;
      m_maxConsecLosses = 3;
      m_locked = false;
      m_lockReason = "";
     }

   void SetParams(double maxRisk, double baseMilestone, double baseLot,
                  double stepUSD, double stepLot, double lotCap,
                  double dailyLoss, double maxDD, int maxConsec)
     {
      m_maxRiskUSD = maxRisk;
      m_baseMilestone = baseMilestone;
      m_baseLot = baseLot;
      m_stepUSD = stepUSD;
      m_stepLot = stepLot;
      m_lotCap = lotCap;
      m_dailyLossLimit = dailyLoss;
      m_maxDDPct = maxDD;
      m_maxConsecLosses = maxConsec;
     }

   double HighWaterMark()
     {
      return ReadHWM();
     }
   void RecordHighWaterMark()
     {
      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      if(bal > m_baseMilestone)
        {
         double hwm = ReadHWM();
         if(bal > hwm)
           {
            WriteHWM(bal);
            Print("BTCFR: High-water-mark updated to ", DoubleToString(bal, 2));
           }
        }
     }

   double HWM()
     {
      return ReadHWM();
     }

   // --- High-water-mark lot scaling ---
   // $500 = 1.0, +$100 => +0.10, capped at m_lotCap.
   // Lot NEVER decreases; it only ratchets up with new balance milestones.
   double CalcLotFromHWM()
     {
      double hwm = ReadHWM();
      double lot = m_baseLot;
      if(hwm > m_baseMilestone)
        {
         double steps = MathFloor((hwm - m_baseMilestone) / m_stepUSD);
         lot = m_baseLot + steps * m_stepLot;
        }
      if(lot > m_lotCap)
         lot = m_lotCap;
      return lot;
     }

   // Validate lot against broker limits
   double ValidateLot(double lot, const string symbol)
     {
      double minL = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double maxL = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
      double stepL = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      if(stepL <= 0)
         stepL = 0.01;
      lot = MathFloor(lot / stepL) * stepL;
      if(lot < minL) lot = minL;
      if(lot > maxL) lot = maxL;
      return lot;
     }

   // --- Monetary risk check ---
   // For a given lot and stop distance, compute the USD risk.
   double CalcMonetaryRisk(const string symbol, double lot, double slDist)
     {
      double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
      if(tickSize <= 0 || tickValue <= 0)
         return 0;
      return (slDist / tickSize) * tickValue * lot;
     }

   // Return the stop distance (price units) that risks exactly m_maxRiskUSD
   // at the given lot size. 0 if impossible.
   double CalcSlDistanceForRisk(const string symbol, double lot)
     {
      double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
      if(tickSize <= 0 || tickValue <= 0 || lot <= 0)
         return 0;
      double dist = m_maxRiskUSD / (lot * tickValue) * tickSize;
      // Respect broker minimum stop (stops level = points in this build)
      long minStopPts = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minStop = minStopPts * SymbolInfoDouble(symbol, SYMBOL_POINT);
      if(minStop > 0 && dist < minStop)
         return 0;   // impossible: cannot place a $30-risk stop within min stop
      return dist;
     }

   // --- Daily loss lock ---
   void OnNewDay()
     {
      datetime today = TimeCurrent();
      today = (today / 86400) * 86400;
      if(today != m_dayDate)
        {
         m_dayDate = today;
         m_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
         m_locked = false;
         m_lockReason = "";
         m_consecLosses = 0;
         Print("BTCFR: New trading day. Balance=", m_dayStartBalance);
        }
     }

   void RecordClosedTrade(double netPnl)
     {
      if(netPnl < 0)
        {
         m_consecLosses++;
         if(m_consecLosses >= m_maxConsecLosses)
           {
            m_locked = true;
            m_lockReason = "max_consec_losses";
           }
        }
      else if(netPnl > 0)
         m_consecLosses = 0;
     }

   bool IsLocked()
     {
      return m_locked;
     }
   string LockReason()
     {
      return m_lockReason;
     }
   void Unlock()
     {
      m_locked = false;
      m_lockReason = "";
      m_consecLosses = 0;
     }

   // --- Equity drawdown lock ---
   void CheckDrawdown()
     {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      if(equity > m_equityPeak)
         m_equityPeak = equity;
      if(m_equityPeak > 0)
        {
         double dd = (m_equityPeak - equity) / m_equityPeak * 100.0;
         if(dd > m_maxDDPct)
           {
            m_locked = true;
            m_lockReason = "max_drawdown";
            Print("BTCFR: Drawdown lock. DD=", dd, "% > ", m_maxDDPct, "%");
           }
        }
     }

   // --- Daily loss check ---
   bool WithinDailyLossLimit()
     {
      OnNewDay();
      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      double dayPnl = eq - m_dayStartBalance;
      if(m_locked)
         return false;
      if(dayPnl < -m_dailyLossLimit)
        {
         m_locked = true;
         m_lockReason = "daily_loss_limit";
         Print("BTCFR: Daily loss lock. PnL=", dayPnl);
         return false;
        }
      return true;
     }

   double MaxConsecLosses()  { return (double)m_maxConsecLosses; }
   double DailyLossLimit()   { return m_dailyLossLimit; }
   double MaxDDPct()         { return m_maxDDPct; }
   double MaxRiskUSD()       { return m_maxRiskUSD; }
   int    ConsecLosses()     { return m_consecLosses; }
};

#endif // RISK_MANAGER_MQH
