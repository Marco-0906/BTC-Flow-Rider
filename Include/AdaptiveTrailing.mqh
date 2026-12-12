//+------------------------------------------------------------------+
//|                                                  AdaptiveTrailing.mqh|
//|  Volatility-adaptive trailing stop engine with one-way ratchet.  |
//+------------------------------------------------------------------+
#ifndef ADAPTIVE_TRAILING_MQH
#define ADAPTIVE_TRAILING_MQH

class CAdaptiveTrailing
  {
private:
   double m_activateAtr;    // activation threshold in ATR units of profit
   double m_minLockPct;     // minimum profit lock % once activated
   double m_strongK;        // trail multiplier when momentum strong
   double m_weakK;         // trail multiplier when momentum weakening
   double m_minStop;       // broker minimum stop in price units

   double m_active;         // trailing active for current position
   double m_lastSl;         // last trailing stop price
   int    m_lastTickBar;    // last M1 bar we modified (throttle)

public:
   CAdaptiveTrailing()
     {
      m_activateAtr = 0.8;
      m_minLockPct = 0.0;
      m_strongK = 1.5;
      m_weakK = 2.2;
      m_minStop = 0;
      m_active = 0;
      m_lastSl = 0;
      m_lastTickBar = -1;
     }

   void SetParams(double activateAtr, double minLockPct,
                  double strongK, double weakK, double minStop)
     {
      m_activateAtr = activateAtr;
      m_minLockPct = minLockPct;
      m_strongK = strongK;
      m_weakK = weakK;
      m_minStop = minStop;
     }

   void ResetPosition()
     {
      m_active = 0;
      m_lastSl = 0;
      m_lastTickBar = -1;
     }

   // Compute the desired trailing stop price for an open position.
   // Returns 0 if trailing should not modify the stop this tick.
   double ComputeStop(const string symbol,
                      int dir,               // +1 buy, -1 sell
                      double entryPrice,
                      double currentPrice,
                      double currentSl,
                      double atrM1,
                      double atrM5,
                      double momentumStrength,  // 0..1
                      bool momentumWeakening,
                      int currentBarIndex,
                      double &outSl)
     {
      outSl = 0;
      if(atrM1 <= 0 || atrM5 <= 0)
         return 0;

      long minStopPts = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      if(point <= 0)
         return 0;
      double minStopPrice = minStopPts * point;

      // Activation threshold in price units
      double activateDist = m_activateAtr * atrM1;
      double profitDist = (dir > 0 ? currentPrice - entryPrice : entryPrice - currentPrice);

      if(m_active == 0)
        {
         // Not activated yet: only activate when profit exceeds threshold
         if(profitDist < activateDist)
            return 0;   // too early, protect initial stop
         m_active = 1;
        }

      // Adaptive trail distance based on momentum and volatility expansion
      double volExpansion = (atrM5 / (atrM1 * 1.0 + 0.000001)) > 1.5 ? 1.0 : 0.0;
      double k = m_strongK;
      if(momentumWeakening)
         k = m_weakK;
      double trailDist = k * atrM1 + (volExpansion ? 0.5 * atrM1 : 0.0);

      // Minimum profit lock
      double minLock = m_minLockPct / 100.0 * entryPrice;
      if(dir > 0)
        {
         double base = MathMax(currentPrice - trailDist,
                                entryPrice + minLock);
         // Ratchet: BUY stop can only move UP
         if(base > currentSl)
           {
            // Respect broker stops level
            if(base - currentPrice < minStopPrice)
               base = currentPrice + minStopPrice;
            // Normalize
            base = NormalizeDouble(base, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));
            // Throttle: only modify on new M1 bar or large improvement
            if(currentBarIndex != m_lastTickBar)
              {
               outSl = base;
               m_lastSl = base;
               m_lastTickBar = currentBarIndex;
              }
           }
        }
      else
        {
         double base = MathMin(currentPrice + trailDist,
                                entryPrice - minLock);
         if(base < currentSl || currentSl == 0)
           {
            if(currentPrice - base < minStopPrice)
               base = currentPrice - minStopPrice;
            base = NormalizeDouble(base, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));
            if(currentBarIndex != m_lastTickBar)
              {
               outSl = base;
               m_lastSl = base;
               m_lastTickBar = currentBarIndex;
              }
           }
        }
      return outSl;
     }

   double LastSl()   { return m_lastSl; }
   int    IsActive() { return (int)m_active; }
};

#endif // ADAPTIVE_TRAILING_MQH
