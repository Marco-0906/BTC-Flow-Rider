//+------------------------------------------------------------------+
//|                                                  MarketStructure.mqh|
//|  Micro structure detection: swings, range, sweeps, pullback zones |
//+------------------------------------------------------------------+
#ifndef MARKET_STRUCTURE_MQH
#define MARKET_STRUCTURE_MQH

class CMarketStructure
  {
private:
   int   m_swingLen;      // fractal strength
   int   m_rangeBars;     // lookback for range high/low
   int   m_sweepBars;     // lookback for liquidity sweep
   double m_rangeHigh;
   double m_rangeLow;
   double m_swingHigh;    // most recent M1 swing high
   double m_swingLow;     // most recent M1 swing low
   double m_prevSwingHigh;
   double m_prevSwingLow;
   int   m_sweep;         // +1 swept low, -1 swept high, 0 none
   double m_pullHigh;     // upper pullback zone (retracement of last impulse)
   double m_pullLow;      // lower pullback zone

public:
   CMarketStructure()
     {
      m_swingLen = 2;
      m_rangeBars = 60;
      m_sweepBars = 48;
      m_rangeHigh = m_rangeLow = 0;
      m_swingHigh = m_swingLow = 0;
      m_prevSwingHigh = m_prevSwingLow = 0;
      m_sweep = 0;
      m_pullHigh = m_pullLow = 0;
     }

   void SetParams(int swingLen, int rangeBars, int sweepBars)
     {
      m_swingLen = MathMax(1, swingLen);
      m_rangeBars = MathMax(10, rangeBars);
      m_sweepBars = MathMax(10, sweepBars);
     }

   // Fractal swing detection over closed candles.
   bool Update(const string symbol, const ENUM_TIMEFRAMES tf, double atrM1)
     {
      int need = m_rangeBars + m_swingLen + 2;
      if(Bars(symbol, tf) < need)
         return false;

      double high[], low[];
      ArraySetAsSeries(high, true);
      ArraySetAsSeries(low,  true);
      if(CopyHigh(symbol, tf, 0, need, high) < need)
         return false;
      if(CopyLow (symbol, tf, 0, need, low)  < need)
         return false;

      m_rangeHigh = 0; m_rangeLow = 0;
      for(int i = 0; i < m_rangeBars; i++)
        {
         m_rangeHigh = MathMax(m_rangeHigh, high[i]);
         m_rangeLow  = MathMin(m_rangeLow,  low[i]);
        }

      // Collect the two most recent swing highs and lows
      int swings = 0;
      double sh[], slv[];
      int maxSwings = 6;
      ArrayResize(sh,  maxSwings);
      ArrayResize(slv, maxSwings);
      for(int i = m_swingLen; i < need - m_swingLen && swings < maxSwings; i++)
        {
         bool isHigh = true, isLow = true;
         for(int k = 1; k <= m_swingLen; k++)
           {
            if(high[i] < high[i+k] || high[i] < high[i-k]) isHigh = false;
            if(low[i]  > low[i+k]  || low[i]  > low[i-k])  isLow  = false;
           }
         if(isHigh)
           {
            if(swings < maxSwings) sh[swings] = high[i];
            swings++;
           }
         if(isLow)
           {
            if(swings < maxSwings) slv[swings] = low[i];
            swings++;
           }
        }
      // newest first
      m_swingHigh = (swings > 0 ? sh[swings-1] : 0);
      m_prevSwingHigh = (swings > 1 ? sh[swings-2] : 0);
      m_swingLow  = (swings > 0 ? slv[swings-1] : 0);
      m_prevSwingLow = (swings > 1 ? slv[swings-2] : 0);

      // --- Liquidity sweep: a wick beyond the previous swing level, close back inside ---
      m_sweep = 0;
      if(atrM1 > 0 && m_prevSwingLow > 0)
        {
         // check last 6 closed candles
         int n = MathMin(6, m_sweepBars);
         for(int i = 1; i <= n; i++)
           {
            if(low[i] < m_prevSwingLow && closeBackInside(symbol, tf, i))
              {
               m_sweep = +1;   // swept the low, likely a spring (bullish)
               break;
              }
           }
         for(int i = 1; i <= n; i++)
           {
            if(high[i] > m_prevSwingHigh && closeBackInsideHigh(symbol, tf, i))
              {
               m_sweep = -1;   // swept the high, likely a trap (bearish)
               break;
              }
           }
        }

      // --- Pullback zone: retrace 382%..618% of the most recent impulse move ---
      double impulse = m_swingHigh - m_swingLow;
      if(impulse > 0)
        {
         if(m_swingHigh >= m_prevSwingHigh || m_prevSwingHigh == 0)
           {
            // up impulse: pullback zone = retrace of the up move
            m_pullLow  = m_swingHigh - impulse * 0.618;
            m_pullHigh = m_swingHigh - impulse * 0.382;
           }
         else
           {
            // down impulse: pullback zone = retrace of the down move
            m_pullHigh = m_swingLow + impulse * 0.618;
            m_pullLow  = m_swingLow + impulse * 0.382;
           }
        }
      return true;
     }

  private:
   bool closeBackInside(const string symbol, const ENUM_TIMEFRAMES tf, int idx)
     {
      double c[];
      ArraySetAsSeries(c, true);
      if(CopyClose(symbol, tf, idx, 1, c) < 1)
         return false;
      return c[0] > m_prevSwingLow;
     }
   bool closeBackInsideHigh(const string symbol, const ENUM_TIMEFRAMES tf, int idx)
     {
      double c[];
      ArraySetAsSeries(c, true);
      if(CopyClose(symbol, tf, idx, 1, c) < 1)
         return false;
      return c[0] < m_prevSwingHigh;
     }

public:
   double RangeHigh()    { return m_rangeHigh; }
   double RangeLow()     { return m_rangeLow; }
   double SwingHigh()    { return m_swingHigh; }
   double PrevSwingHigh(){ return m_prevSwingHigh; }
   double SwingLow()     { return m_swingLow; }
   double PrevSwingLow() { return m_prevSwingLow; }
   int    Sweep()        { return m_sweep; }
   double PullZoneHigh() { return m_pullHigh; }
   double PullZoneLow()  { return m_pullLow; }

   // Nearest micro resistance/support below/above given price
   bool NearestResistance(const string symbol, const ENUM_TIMEFRAMES tf,
                          double price, int lookback, double &level) const
     {
      level = 0;
      int need = lookback + 2;
      if(Bars(symbol, tf) < need)
         return false;
      double high[], close[];
      ArraySetAsSeries(high, true);
      ArraySetAsSeries(close, true);
      if(CopyHigh(symbol, tf, 0, need, high) < need)
         return false;
      if(CopyClose(symbol, tf, 0, need, close) < need)
         return false;
      level = 0;
      for(int i = 1; i < lookback; i++)
        {
         if(high[i] > price && high[i] > level)
            level = high[i];
        }
      return level > price;
     }
   bool NearestSupport(const string symbol, const ENUM_TIMEFRAMES tf,
                       double price, int lookback, double &level) const
     {
      level = 0;
      int need = lookback + 2;
      if(Bars(symbol, tf) < need)
         return false;
      double low[];
      ArraySetAsSeries(low, true);
      if(CopyLow(symbol, tf, 0, need, low) < need)
         return false;
      level = 0;
      for(int i = 1; i < lookback; i++)
        {
         if(low[i] < price && low[i] > level)
            level = low[i];
        }
      return level > 0;
     }
};

#endif // MARKET_STRUCTURE_MQH
