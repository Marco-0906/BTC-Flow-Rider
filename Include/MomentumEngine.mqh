//+------------------------------------------------------------------+
//|                                                  MomentumEngine.mqh|
//|  M1 momentum-flow analysis engine for BTC Flow Rider             |
//|  Produces normalized buying/selling pressure scores (0..1) and   |
//|  a net momentum indicator (-1 .. +1).                           |
//+------------------------------------------------------------------+
#ifndef MOMENTUM_ENGINE_MQH
#define MOMENTUM_ENGINE_MQH

class CMomentumEngine
  {
private:
   int      m_window;      // closed candles analyzed
   int      m_atrPeriod;
   // computed outputs
   double   m_buy;        // 0..1
   double   m_sell;       // 0..1
   double   m_net;        // -1..+1
   double   m_atrM1;
   double   m_velocity;   // price change over window / ATR
   int      m_consec;     // +n bullish streak, -n bearish streak
   double   m_wickBias;  // + = bullish wick rejection, - = bearish
   int      m_structDir;  // +1 HH/HL, -1 LH/LL, 0 none

public:
   CMomentumEngine()
     {
      m_window    = 12;
      m_atrPeriod = 14;
      m_buy = m_sell = m_net = 0;
      m_atrM1 = 0;
      m_velocity = 0;
      m_consec = 0;
      m_wickBias = 0;
      m_structDir = 0;
     }

   void SetParams(int window, int atrPeriod)
     {
      m_window = (window > 4 ? window : 4);
      m_atrPeriod = (atrPeriod > 0 ? atrPeriod : 14);
     }

   // Refresh all momentum metrics from closed candles.
   // Uses the symbol's last CLOSED M1 candle as reference (no repainting).
   bool Calculate(const string symbol, const ENUM_TIMEFRAMES tf)
     {
      if(Bars(symbol, tf) < m_window + 10)
         return false;

      double close[], open[], high[], low[];
      long   tickVol[];
      ArraySetAsSeries(close, true);
      ArraySetAsSeries(open,  true);
      ArraySetAsSeries(high,  true);
      ArraySetAsSeries(low,   true);
      ArraySetAsSeries(tickVol, true);
      if(CopyClose(symbol, tf, 1, m_window + 4, close) < m_window + 4)
         return false;
      if(CopyOpen (symbol, tf, 1, m_window + 4, open)  < m_window + 4)
         return false;
      if(CopyHigh (symbol, tf, 1, m_window + 4, high)  < m_window + 4)
         return false;
      if(CopyLow  (symbol, tf, 1, m_window + 4, low)   < m_window + 4)
         return false;
      if(CopyTickVolume(symbol, tf, 1, m_window + 4, tickVol) < m_window + 4)
         // tick volume is broker-provided activity data; tolerate its absence
         ArrayResize(tickVol, m_window + 4);

      // ATR for normalization (iATR + CopyBuffer: old-build compatible)
      int hAtr = iATR(symbol, tf, m_atrPeriod);
      if(hAtr == INVALID_HANDLE)
         return false;
      double atr[];
      ArraySetAsSeries(atr, true);
      if(CopyBuffer(hAtr, 0, 1, 3, atr) < 3)
         return false;
      m_atrM1 = atr[0];
      if(m_atrM1 <= 0)
         return false;

      double bullScore = 0, bearScore = 0;

      // --- Candle body displacement vs ATR (recent window) ---
      for(int i = 0; i < m_window; i++)
        {
         double body = close[i] - open[i];
         double bodyAtr = body / m_atrM1;
         if(bodyAtr > 0)
           {
            bullScore += MathMin(bodyAtr, 2.0);
           }
         else
           {
            bearScore += MathMin(-bodyAtr, 2.0);
           }
        }

      // --- Velocity: displacement over the whole window, ATR-normalized ---
      m_velocity = (close[m_window-1] - close[0]) / m_atrM1;
      if(m_velocity > 0)
         bullScore += MathMin(m_velocity, 2.0) * 0.5;
      else
         bearScore += MathMin(-m_velocity, 2.0) * 0.5;

      // --- Consecutive directional candles ---
      m_consec = 0;
      int i = 0;
      double lastBody = close[0] - open[0];
      while(i < m_window)
        {
         double b = close[i] - open[i];
         if(MathAbs(b) < 0.05 * m_atrM1)   // doji-ish, stop streak
            break;
         if((b > 0 && lastBody > 0) || (b < 0 && lastBody < 0))
           {
            m_consec += (b > 0 ? 1 : -1);
            i++;
           }
         else
            break;
        }
      if(m_consec >  0) bullScore += MathMin(m_consec * 0.25, 1.5);
      if(m_consec <  0) bearScore += MathMin((-m_consec) * 0.25, 1.5);

      // --- Wick rejection on last closed candle ---
      double rng = high[m_window-1] - low[m_window-1];
      if(rng > 0)
        {
         double body   = MathAbs(close[m_window-1] - open[m_window-1]);
         double lower  = MathMin(open[m_window-1], close[m_window-1]) - low[m_window-1];
         double upper  = high[m_window-1] - MathMax(open[m_window-1], close[m_window-1]);
         if(lower > upper && lower > 0.6 * rng)
            m_wickBias = +MathMin(lower / m_atrM1, 1.5);      // rejection from below
         else if(upper > lower && upper > 0.6 * rng)
            m_wickBias = -MathMin(upper / m_atrM1, 1.5);      // rejection from above
         else
            m_wickBias = 0;
         if(m_wickBias > 0)  bullScore += m_wickBias * 0.5;
         if(m_wickBias < 0)  bearScore += (-m_wickBias) * 0.5;
        }

      // --- Tick-volume confirmation (broker activity, not order flow) ---
      if(ArraySize(tickVol) > 3)
        {
         double vAvg = 0;
         for(i = 2; i < m_window; i++) vAvg += (double)tickVol[i];
         vAvg /= MathMax(1, m_window - 2);
         if(vAvg > 0)
           {
            double vRatio = tickVol[m_window-1] / vAvg;
            if(vRatio > 1.3)
              {
               if(close[m_window-1] > open[m_window-1]) bullScore += 0.5 * MathMin(vRatio - 1.0, 1.0);
               else                                      bearScore += 0.5 * MathMin(vRatio - 1.0, 1.0);
              }
           }
        }

      // --- Short-term swing structure: HH/HL vs LH/LL over two windows ---
      m_structDir = DetectSwingStructure(symbol, tf);

      // Normalize
      double maxScore = MathMax(bullScore + bearScore, 0.0001);
      m_buy  = bullScore / maxScore;
      m_sell = bearScore / maxScore;
      m_net  = m_buy - m_sell;
      return true;
     }

   int DetectSwingStructure(const string symbol, const ENUM_TIMEFRAMES tf)
     {
      // Compare two recent M1 swing points:
      //   earlier swing high/low vs most recent swing high/low
      int w = MathMax(2, m_window / 4);
      if(Bars(symbol, tf) < 2 * w + 2)
         return 0;

      double hi[], lo[];
      ArraySetAsSeries(hi, true);
      ArraySetAsSeries(lo, true);
      if(CopyHigh(symbol, tf, 1, 2 * w, hi) < 2 * w)
         return 0;
      if(CopyLow (symbol, tf, 1, 2 * w, lo) < 2 * w)
         return 0;

      // most recent swing (first w bars) and earlier swing (next w bars)
      double h1 = 0, l1 = 0, h2 = 0, l2 = 0;
      int a = 0;
      for(a = 0; a < w; a++)
        {
         h1 = MathMax(h1, hi[a]);
         l1 = MathMin(l1, lo[a]);
        }
      for(a = w; a < 2 * w; a++)
        {
         h2 = MathMax(h2, hi[a]);
         l2 = MathMin(l2, lo[a]);
        }

      bool hh = (h1 > h2 + 0.05 * m_atrM1);   // higher high
      bool hl = (l1 > l2 + 0.05 * m_atrM1);   // higher low
      bool lh = (h1 < h2 - 0.05 * m_atrM1);
      bool ll = (l1 < l2 - 0.05 * m_atrM1);

      if((hh || hl) && !(lh && ll))
         return +1;   // uptrend structure
      if((lh || ll) && !(hh && hl))
         return -1;   // downtrend structure
      return 0;
     }

   double AtrM1()      { return m_atrM1; }
   double BuyPressure()  { return m_buy; }
   double SellPressure() { return m_sell; }
   double Net()          { return m_net; }
   double Velocity()     { return m_velocity; }
   int    Consec()       { return m_consec; }
   double WickBias()     { return m_wickBias; }
   int    StructureDir() { return m_structDir; }

   // 0..1: how dominant the current direction is
   double Dominance()
     {
      return MathAbs(m_net);
     }
};

#endif // MOMENTUM_ENGINE_MQH
