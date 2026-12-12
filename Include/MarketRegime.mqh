//+------------------------------------------------------------------+
//|                                                    MarketRegime.mqh|
//|  Market-regime classifier using M1 + M5 information.             |
//+------------------------------------------------------------------+
#ifndef MARKET_REGIME_MQH
#define MARKET_REGIME_MQH

enum EMarketRegime
  {
   REGIME_BULL_TREND,
   REGIME_BEAR_TREND,
   REGIME_RANGE,
   REGIME_HIGH_VOL,
   REGIME_LOW_VOL,
   REGIME_ABNORMAL
  };

class CMarketRegime
  {
private:
   int      m_adxPeriod;
   int      m_adxLevel;      // trend strength threshold
   double   m_volHighMult;   // ATR multiplier for "high vol"
   double   m_volLowMult;    // ATR multiplier for "low vol"
   int      m_dataGapSec;    // ticks gap that indicates abnormal data

   double   m_atr5;
   double   m_atrAvg5;
   double   m_adx5;
   double   m_slope5;        // M5 price slope normalized by ATR

   EMarketRegime m_regime;

public:
   CMarketRegime()
     {
      m_adxPeriod = 14;
      m_adxLevel = 22.0;
      m_volHighMult = 1.8;
      m_volLowMult = 0.55;
      m_dataGapSec = 90;
      m_regime = REGIME_RANGE;
      m_atr5 = m_atrAvg5 = m_adx5 = m_slope5 = 0;
     }

   void SetParams(int adxPeriod, int adxLevel, double highVol, double lowVol, int dataGapSec)
     {
      m_adxPeriod = MathMax(5, adxPeriod);
      m_adxLevel = adxLevel;
      m_volHighMult = highVol;
      m_volLowMult = lowVol;
      m_dataGapSec = dataGapSec;
     }

   bool Update(const string symbol, const ENUM_TIMEFRAMES tfM1,
               const ENUM_TIMEFRAMES tfM5, double &atrM1Out, double &atrM5Out)
     {
      if(Bars(symbol, tfM5) < 100 || Bars(symbol, tfM1) < 100)
         return false;

      int hAtr5 = iATR(symbol, tfM5, m_adxPeriod);
      if(hAtr5 == INVALID_HANDLE)
         return false;
      double atr[];
      ArraySetAsSeries(atr, true);
      // ATR on M5
      if(CopyBuffer(hAtr5, 0, 0, 60, atr) < 60)
         return false;
      m_atr5 = atr[0];
      m_atrAvg5 = 0;
      for(int i = 0; i < 60; i++)
         m_atrAvg5 += atr[i];
      m_atrAvg5 /= 60.0;
      if(m_atr5 <= 0 || m_atrAvg5 <= 0)
         return false;

      // ATR on M1
      int hAtr1 = iATR(symbol, tfM1, m_adxPeriod);
      if(hAtr1 == INVALID_HANDLE)
         return false;
      double atr1[];
      ArraySetAsSeries(atr1, true);
      if(CopyBuffer(hAtr1, 0, 0, 1, atr1) < 1)
         return false;
      double atrM1Val = atr1[0];
      atrM1Out = atrM1Val;
      atrM5Out = m_atr5;
      if(atrM1Val <= 0)
         return false;

      // ADX on M5 (old-build 3-param iADX, main line = buffer 0)
      int hAdx = iADX(symbol, tfM5, m_adxPeriod);
      if(hAdx == INVALID_HANDLE)
         return false;
      double adx[];
      ArraySetAsSeries(adx, true);
      if(CopyBuffer(hAdx, 0, 0, 1, adx) < 1)
         return false;
      m_adx5 = adx[0];

      // M5 price slope over 24 bars (2 hours), ATR-normalized
      double close[];
      ArraySetAsSeries(close, true);
      if(CopyClose(symbol, tfM5, 0, 25, close) < 25)
         return false;
      m_slope5 = (close[0] - close[24]) / (24 * m_atr5);

      // Data-staleness check (abnormal conditions): M1 bar interval sanity
      datetime t0 = iTime(symbol, tfM1, 0);
      datetime t1 = iTime(symbol, tfM1, 1);
      int barSec = (int)(t0 - t1);
      if(barSec <= 0 || barSec > 300)
        {
         m_regime = REGIME_ABNORMAL;
         return true;
        }

      // --- Classify ---
      double volRatio = m_atr5 / m_atrAvg5;
      if(volRatio > m_volHighMult)
        {
         // High volatility regime
         m_regime = REGIME_HIGH_VOL;
         // If ADX is also strong, keep trend label for bias
         return true;
        }
      if(volRatio < m_volLowMult)
        {
         m_regime = REGIME_LOW_VOL;
         return true;
        }

      if(m_adx5 >= m_adxLevel)
        {
         // Trending
         if(m_slope5 > 0.25)
            m_regime = REGIME_BULL_TREND;
         else if(m_slope5 < -0.25)
            m_regime = REGIME_BEAR_TREND;
         else
            m_regime = REGIME_RANGE;
        }
      else
        {
         m_regime = REGIME_RANGE;
        }
      return true;
     }

   EMarketRegime Regime() { return m_regime; }

   string RegimeText()
     {
      switch(m_regime)
        {
         case REGIME_BULL_TREND: return "BULL_TREND";
         case REGIME_BEAR_TREND: return "BEAR_TREND";
         case REGIME_RANGE:      return "RANGE";
         case REGIME_HIGH_VOL:   return "HIGH_VOL";
         case REGIME_LOW_VOL:    return "LOW_VOL";
         case REGIME_ABNORMAL:   return "ABNORMAL";
        }
      return "?";
     }

   double Slope5()  { return m_slope5; }
   double Atr5()    { return m_atr5; }
   double Adx5()    { return m_adx5; }

   // 5-minute M5 bias: +1 bullish, -1 bearish, 0 neutral
   int M5Bias()
     {
      if(m_slope5 > 0.2)  return +1;
      if(m_slope5 < -0.2) return -1;
      return 0;
     }
};

#endif // MARKET_REGIME_MQH
