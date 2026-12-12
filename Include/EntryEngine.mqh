//+------------------------------------------------------------------+
//|                                                     EntryEngine.mqh|
//|  Deterministic entry evaluation with setup-quality scoring.      |
//|  Supports: continuation, rejection, breakout, pullback.          |
//+------------------------------------------------------------------+
#ifndef ENTRY_ENGINE_MQH
#define ENTRY_ENGINE_MQH

#include "MomentumEngine.mqh"
#include "MarketStructure.mqh"
#include "MarketRegime.mqh"

enum EEntryType
  {
   ENTRY_CONTINUATION,
   ENTRY_REJECTION,
   ENTRY_BREAKOUT,
   ENTRY_PULLBACK,
   ENTRY_NONE
  };

struct SSetup
  {
   int    dir;        // +1 BUY, -1 SELL
   EEntryType type;
   double entry;
   double sl;
   double tp;
   double quality;   // 0..100
   string reason;
   SSetup()
     {
      dir = 0;
      type = ENTRY_NONE;
      entry = sl = tp = 0;
      quality = 0;
      reason = "";
     }
   bool Valid() const { return dir != 0 && type != ENTRY_NONE; }
};

class CEntryEngine
  {
private:
   double m_minQuality;
   double m_maxSpreadPct;   // max spread as fraction of ATR
   double m_maxExtAtr;      // max extension from M5 anchor in ATR units
   double m_rrTarget;       // reward/risk target
   int    m_contMomentum;   // dominance threshold for continuation (0..100)
   int    m_rejMomentum;
   int    m_breakMomentum;
   int    m_pullMomentum;

public:
   CEntryEngine()
     {
      m_minQuality = 60.0;
      m_maxSpreadPct = 0.5;
      m_maxExtAtr = 3.0;
      m_rrTarget = 1.8;
      m_contMomentum = 35;
      m_rejMomentum = 20;
      m_breakMomentum = 40;
      m_pullMomentum = 20;
     }

   void SetParams(double minQuality, double maxSpreadPct, double maxExtAtr,
                  double rrTarget, int cont, int rej, int brk, int pull)
     {
      m_minQuality = minQuality;
      m_maxSpreadPct = maxSpreadPct;
      m_maxExtAtr = maxExtAtr;
      m_rrTarget = rrTarget;
      m_contMomentum = cont;
      m_rejMomentum = rej;
      m_breakMomentum = brk;
      m_pullMomentum = pull;
     }

   // Evaluate the market and return the best valid setup (or invalid).
   SSetup Evaluate(const string symbol,
                   const ENUM_TIMEFRAMES tfM1,
                   const ENUM_TIMEFRAMES tfM5,
                   CMomentumEngine &mom,
                   CMarketStructure &str,
                   CMarketRegime &reg)
     {
      SSetup s;
      s.dir = 0;
      s.type = ENTRY_NONE;

      if(reg.Regime() == REGIME_ABNORMAL || reg.Regime() == REGIME_HIGH_VOL)
        {
         s.reason = "regime_unsuitable";
         return s;
        }

      double atrM1 = mom.AtrM1();
      if(atrM1 <= 0)
        {
         s.reason = "no_data";
         return s;
        }

      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      if(ask <= 0 || bid <= 0)
        {
         s.reason = "no_quote";
         return s;
        }
      double spread = ask - bid;
      double mid = (ask + bid) / 2.0;

      // Hard reject: excessive spread
      if(spread > m_maxSpreadPct * atrM1)
        {
         s.reason = "spread_excessive";
         return s;
        }

      // M5 bias
      int bias = reg.M5Bias();
      int momDir = (mom.Net() > 0.1 ? +1 : (mom.Net() < -0.1 ? -1 : 0));
      int dom = (int)(mom.Dominance() * 100.0);

      // --- A) Momentum continuation ---
      if(reg.Regime() == REGIME_BULL_TREND || reg.Regime() == REGIME_BEAR_TREND)
        {
         if(dom >= m_contMomentum && momDir != 0 && momDir == bias && bias != 0)
           {
            // Confirm: velocity aligned and structure aligned
            if((mom.Velocity() > 0 && momDir > 0) || (mom.Velocity() < 0 && momDir < 0))
              {
               s.dir = momDir;
               s.type = ENTRY_CONTINUATION;
               s.entry = mid;
               double q = 50 + dom * 0.4 + (mom.StructureDir() == momDir ? 10 : 0);
               s.quality = MathMin(q, 95.0);
               s.reason = "momentum_continuation";
              }
           }
        }

      // --- B) Rejection entry ---
      // Wick rejection at a micro level + momentum in the rejection direction
      if(s.type == ENTRY_NONE && mom.WickBias() != 0)
        {
         if(mom.WickBias() > 0 && dom >= m_rejMomentum && momDir >= -1)
           {
            // Bullish rejection: sell short-term, but only if M5 bias is not strongly bearish
            s.dir = +1;
            s.type = ENTRY_REJECTION;
            s.entry = mid;
            s.quality = 45 + dom * 0.3 + (mom.StructureDir() == +1 ? 8 : 0);
            s.reason = "wick_rejection_bull";
           }
         else if(mom.WickBias() < 0 && dom >= m_rejMomentum && momDir <= 1)
           {
            s.dir = -1;
            s.type = ENTRY_REJECTION;
            s.entry = mid;
            s.quality = 45 + dom * 0.3 + (mom.StructureDir() == -1 ? 8 : 0);
            s.reason = "wick_rejection_bear";
           }
        }

      // --- C) Breakout entry ---
      // Price closes beyond range boundary with strong momentum
      if(s.type == ENTRY_NONE)
        {
         double closeNow = SymbolInfoDouble(symbol, SYMBOL_BID);
         if(closeNow > str.RangeHigh() + 0.1 * atrM1 && dom >= m_breakMomentum && momDir > 0)
           {
            s.dir = +1;
            s.type = ENTRY_BREAKOUT;
            s.entry = mid;
            s.quality = 55 + dom * 0.35 + (mom.StructureDir() == +1 ? 10 : 0);
            s.reason = "range_breakout_high";
           }
         else if(closeNow < str.RangeLow() - 0.1 * atrM1 && dom >= m_breakMomentum && momDir < 0)
           {
            s.dir = -1;
            s.type = ENTRY_BREAKOUT;
            s.entry = mid;
            s.quality = 55 + dom * 0.35 + (mom.StructureDir() == -1 ? 10 : 0);
            s.reason = "range_breakout_low";
           }
        }

      // --- D) Pullback entry ---
      // After strong displacement, wait for retrace into pullback zone, momentum resumes
      if(s.type == ENTRY_NONE)
        {
         if(str.PullZoneLow() > 0 && mid >= str.PullZoneLow() && mid <= str.PullZoneHigh())
           {
            // In pullback zone. Only enter if momentum has resumed upward
            if(dom >= m_pullMomentum && momDir > 0 && bias >= 0)
              {
               s.dir = +1;
               s.type = ENTRY_PULLBACK;
               s.entry = mid;
               s.quality = 40 + dom * 0.35 + (mom.StructureDir() == +1 ? 10 : 0);
               s.reason = "pullback_long";
              }
           }
         if(str.PullZoneHigh() > 0 && mid >= str.PullZoneLow() && mid <= str.PullZoneHigh())
           {
            if(dom >= m_pullMomentum && momDir < 0 && bias <= 0)
              {
               s.dir = -1;
               s.type = ENTRY_PULLBACK;
               s.entry = mid;
               s.quality = 40 + dom * 0.35 + (mom.StructureDir() == -1 ? 10 : 0);
               s.reason = "pullback_short";
              }
           }
        }

      if(s.type == ENTRY_NONE)
        {
         s.reason = "no_setup";
         return s;
        }

      // --- Stop loss from structure ---
      double slDist = atrM1 * 1.5;
      if(s.dir > 0)
        {
         double sl = 0;
         if(str.NearestSupport(symbol, tfM1, mid, 30, sl))
            slDist = mid - sl;
         else
            slDist = atrM1 * 1.5;
         s.sl = mid - slDist;
        }
      else
        {
         double sr = 0;
         if(str.NearestResistance(symbol, tfM1, mid, 30, sr))
            slDist = sr - mid;
         else
            slDist = atrM1 * 1.5;
         s.sl = mid + slDist;
        }

      // Hard reject: stop too close or too far
      if(slDist < 0.5 * atrM1)
        {
         s.reason = "stop_too_close";
         s.type = ENTRY_NONE;
         return s;
        }
      if(slDist > 3.0 * atrM1)
        {
         s.reason = "stop_too_far";
         s.type = ENTRY_NONE;
         return s;
        }

      s.tp = s.dir > 0 ? s.entry + slDist * m_rrTarget : s.entry - slDist * m_rrTarget;

      // --- Reward potential check ---
      double rr = MathAbs(s.tp - s.entry) / MathAbs(s.entry - s.sl);
      if(rr < 1.2)
        {
         s.reason = "insufficient_reward";
         s.type = ENTRY_NONE;
         return s;
        }

      // --- Extension check: price not excessively extended from M5 anchor ---
      // Use slope as proxy for M5 anchor distance
      if(MathAbs(reg.Slope5()) > m_maxExtAtr)
        {
         s.reason = "excessively_extended";
         s.type = ENTRY_NONE;
         return s;
        }

      // --- Momentum contradiction check ---
      if((mom.StructureDir() == -1 && s.dir > 0) || (mom.StructureDir() == +1 && s.dir < 0))
        {
         s.quality -= 15.0;
         s.reason = "structure_mismatch";
        }

      // Final quality gate
      if(s.quality < m_minQuality)
        {
         s.reason = "quality_below_threshold";
         s.type = ENTRY_NONE;
         return s;
        }

      return s;
     }
};

#endif // ENTRY_ENGINE_MQH
