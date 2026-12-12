//+------------------------------------------------------------------+
//|                                                    TradeLogger.mqh|
//|  CSV trade journal + performance analytics for BTC Flow Rider   |
//+------------------------------------------------------------------+
#ifndef TRADE_LOGGER_MQH
#define TRADE_LOGGER_MQH

#include "EntryEngine.mqh"

class CTradeLogger
  {
private:
   string m_file;
   struct STrade
     {
      datetime entryTime;
      datetime exitTime;
      string   symbol;
      string   regime;
      double   momentum;
      EEntryType type;
      double   entry;
      double   sl;
      double   riskUSD;
      double   lot;
      double   gross;
      double   commission;
      double   net;
      int      direction;
      string   exitReason;
      int      trailMods;
      STrade()
        {
         entryTime = 0; exitTime = 0; symbol = ""; regime = "";
         momentum = 0; type = ENTRY_NONE; entry = 0; sl = 0;
         riskUSD = 0; lot = 0; gross = 0; commission = 0; net = 0;
         direction = 0; exitReason = ""; trailMods = 0;
        }
     };
   STrade m_last;      // in-flight trade
   int    m_total;
   int    m_wins;
   int    m_losses;
   int    m_consecRun;
   int    m_maxConsecLosses;
   double m_maxDD;

   void EnsureHeader()
     {
      int fh = FileOpen(m_file, FILE_WRITE | FILE_TXT | FILE_CSV);
      if(fh == INVALID_HANDLE)
         return;
      // Write header only if file is new/empty
      if(FileSize(fh) == 0)
         FileWriteString(fh, "entry_time,exit_time,symbol,regime,momentum,entry_type,dir,entry_price,initial_sl,planned_risk_usd,lot,gross_pnl,commission,net_pnl,exit_reason,trail_mods,holding_seconds");
      FileClose(fh);
     }

public:
   CTradeLogger()
     {
      m_file = "BTC_Flow_Rider_trades.csv";
      m_total = 0;
      m_wins = 0;
      m_losses = 0;
      m_consecRun = 0;
      m_maxConsecLosses = 0;
      m_maxDD = 0;
      m_last = STrade();
     }

   void SetFile(const string fname) { m_file = fname; }

   void BeginTrade(const string symbol, const string regime,
                   double momentum, EEntryType type, int dir,
                   double entry, double sl, double riskUSD, double lot)
     {
      m_last = STrade();
      m_last.symbol = symbol;
      m_last.regime = regime;
      m_last.momentum = momentum;
      m_last.type = type;
      m_last.direction = dir;
      m_last.entry = entry;
      m_last.sl = sl;
      m_last.riskUSD = riskUSD;
      m_last.lot = lot;
      m_last.entryTime = TimeCurrent();
     }

   void EndTrade(double gross, double commission, const string exitReason,
                 int trailMods)
     {
      m_last.exitTime = TimeCurrent();
      m_last.gross = gross;
      m_last.commission = commission;
      m_last.net = gross - commission;
      m_last.exitReason = exitReason;
      m_last.trailMods = trailMods;

      m_total++;
      if(m_last.net > 0) m_wins++;
      else if(m_last.net < 0) m_losses++;
      if(m_last.net < 0)
        {
         m_consecRun++;
         if(m_consecRun > m_maxConsecLosses)
            m_maxConsecLosses = m_consecRun;
        }
      else
         m_consecRun = 0;

      EnsureHeader();
      int fh = FileOpen(m_file, FILE_WRITE | FILE_TXT | FILE_CSV | FILE_SHARE_READ);
      if(fh != INVALID_HANDLE)
        {
         FileSeek(fh, 0, SEEK_END);
         FileWriteString(fh,
            (string)m_last.entryTime + "," +
            (string)m_last.exitTime + "," +
            m_last.symbol + "," + m_last.regime + "," +
            DoubleToString(m_last.momentum, 3) + "," +
            (string)m_last.type + "," +
            (string)m_last.direction + "," +
            DoubleToString(m_last.entry, 2) + "," +
            DoubleToString(m_last.sl, 2) + "," +
            DoubleToString(m_last.riskUSD, 2) + "," +
            DoubleToString(m_last.lot, 2) + "," +
            DoubleToString(m_last.gross, 2) + "," +
            DoubleToString(m_last.commission, 2) + "," +
            DoubleToString(m_last.net, 2) + "," +
            m_last.exitReason + "," +
            (string)m_last.trailMods + "," +
            (string)((long)(m_last.exitTime - m_last.entryTime)));
         FileClose(fh);
        }
      Print("BTCFR: Trade logged. Type=", EnumToString(m_last.type),
            " Net=$", DoubleToString(m_last.net, 2),
            " Reason=", exitReason);
     }

   int TotalTrades()    { return m_total; }
   int Wins()          { return m_wins; }
   int Losses()        { return m_losses; }
   int MaxConsec()     { return (int)m_maxConsecLosses; }

   // Build a performance report string
   string PerformanceReport()
     {
      if(m_total == 0)
         return "No trades recorded yet.";

      double avgWin = 0, avgLoss = 0, grossProfit = 0, grossLoss = 0;
      int winCount = 0, lossCount = 0;
      // Re-read CSV for aggregates
      int fh = FileOpen(m_file, FILE_READ | FILE_TXT | FILE_CSV);
      if(fh != INVALID_HANDLE)
        {
         string line = FileReadString(fh);   // header
         if(line != "")
           {
            while(FileIsEnding(fh) == false)
              {
               line = FileReadString(fh);
               string cols[17];
               int n = StringSplit(line, ',', cols);
               if(n >= 13)
                 {
                  double net = StringToDouble(cols[12]);
                  if(net > 0)
                    {
                     grossProfit += net;
                     winCount++;
                    }
                  else
                    {
                     grossLoss += -net;
                     lossCount++;
                    }
                 }
              }
           }
         FileClose(fh);
        }
      if(winCount > 0) avgWin = grossProfit / winCount;
      if(lossCount > 0) avgLoss = grossLoss / lossCount;
      double pf = (grossLoss > 0 ? grossProfit / grossLoss : 99.0);

      string rpt = "";
      rpt += "===== BTC FLOW RIDER PERFORMANCE REPORT =====\n";
      rpt += "Total Trades: " + (string)m_total + "\n";
      double wr = (m_total > 0 ? (double)m_wins / m_total * 100.0 : 0);
      rpt += "Win Rate: " + DoubleToString(wr, 1) + "%\n";
      rpt += "Average Winning Trade: $" + DoubleToString(avgWin, 2) + "\n";
      rpt += "Average Losing Trade: $" + DoubleToString(avgLoss, 2) + "\n";
      rpt += "Profit Factor: " + DoubleToString(pf, 2) + "\n";
      rpt += "Max Consecutive Losses: " + (string)m_maxConsecLosses + "\n";
      rpt += "Gross Profit: $" + DoubleToString(grossProfit, 2) + "\n";
      rpt += "Gross Loss: $" + DoubleToString(grossLoss, 2) + "\n";
      rpt += "Net P/L: $" + DoubleToString(grossProfit - grossLoss, 2) + "\n";
      rpt += "============================================\n";
      return rpt;
     }
};

#endif // TRADE_LOGGER_MQH
