//+------------------------------------------------------------------+
//|                                                  ExecutionEngine.mqh|
//|  Robust CTrade-based execution with result validation.          |
//+------------------------------------------------------------------+
#ifndef EXECUTION_ENGINE_MQH
#define EXECUTION_ENGINE_MQH

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

struct SExecResult
  {
   bool     ok;
   long     retcode;
   string   comment;
   double   dealPrice;
   double   dealVolume;
   double   dealSl;
   double   dealTp;
   SExecResult() { ok=false; retcode=0; comment=""; dealPrice=0; dealVolume=0; dealSl=0; dealTp=0; }
};

class CExecutionEngine : public CTrade
  {
private:
public:
   CExecutionEngine()
     {
     }

   void Init(const string symbol, long magic, double slippagePoints)
     {
      SetExpertMagicNumber(magic);
      SetDeviationInPoints((ulong)slippagePoints);
      SetTypeFillingBySymbol(symbol);
     }

   SExecResult OpenMarket(const string symbol, int type, double volume,
                          double sl, double tp)
     {
      SExecResult r;

      // Normalize
      volume = NormalizeDouble(volume, 2);
      if(sl > 0) sl = NormalizeDouble(sl, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));
      if(tp > 0) tp = NormalizeDouble(tp, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));

      // price = 0 lets CTrade use the current market price
      bool sent = false;
      if(type > 0)
         sent = Buy(volume, symbol, 0.0, sl, tp, "BTC_Flow_Rider");
      else
         sent = Sell(volume, symbol, 0.0, sl, tp, "BTC_Flow_Rider");

      r.ok = sent &&
            (ResultRetcode() == TRADE_RETCODE_DONE ||
             ResultRetcode() == TRADE_RETCODE_PLACED);
      r.retcode = (long)ResultRetcode();
      r.comment = ResultRetcodeDescription();
      r.dealPrice = ResultPrice();
      r.dealVolume = ResultVolume();
      return r;
     }

   SExecResult ModifySl(const ulong ticket, double newSl)
     {
      SExecResult r;
      if(!PositionModify(ticket, 0, newSl))
        {
         r.ok = false;
         r.retcode = (long)ResultRetcode();
         r.comment = ResultRetcodeDescription();
         return r;
        }
      r.ok = (ResultRetcode() == TRADE_RETCODE_DONE);
      r.retcode = (long)ResultRetcode();
      r.comment = ResultRetcodeDescription();
      return r;
     }

   SExecResult ClosePosition(const ulong ticket, const string symbol)
     {
      SExecResult r;
      // CTrade closes a position by ticket (deviation = 0 market close)
      if(!PositionClose(ticket))
        {
         r.ok = false;
         r.retcode = (long)ResultRetcode();
         r.comment = ResultRetcodeDescription();
         return r;
        }
      r.ok = (ResultRetcode() == TRADE_RETCODE_DONE);
      r.retcode = (long)ResultRetcode();
      r.comment = ResultRetcodeDescription();
      return r;
     }
};

#endif // EXECUTION_ENGINE_MQH
