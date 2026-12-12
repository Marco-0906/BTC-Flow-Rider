//+------------------------------------------------------------------+
//| BTCFR_Export.mq5 — one-shot M1/M5 data + symbol spec exporter     |
//| Purpose: dump broker data to MQL5\Files CSVs for offline backtest |
//| Attach to any BTCUSDm chart (any timeframe) in standard MT5.     |
//| No trading occurs. Writes 3 files, then sits idle.               |
//+------------------------------------------------------------------+
#include <StdLibErr.mqh>

#define EXPORT_TAG "BTCFR_EXPORT"

int OnInit()
{
   Print(EXPORT_TAG, ": starting export for ", Symbol());
   ExportTimeframe(PERIOD_M1, "BTCFR_m1_data.csv");
   ExportTimeframe(PERIOD_M5, "BTCFR_m5_data.csv");
   ExportSpecs("BTCFR_specs.csv");
   Print(EXPORT_TAG, ": complete. Check MQL5\\Files for CSVs.");
   return(INIT_SUCCEEDED);
}

void OnTick() {}

//--- write full timeframe history to CSV (utc,open,high,low,close,tick_volume,spread)
void ExportTimeframe(ENUM_TIMEFRAMES tf, string fname)
{
   int bars = Bars(_Symbol, tf);
   if(bars <= 0) { Print(EXPORT_TAG, ": no bars for ", EnumToString(tf)); return; }
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, tf, 0, bars, r);
   if(n <= 0) { Print(EXPORT_TAG, ": CopyRates failed for ", EnumToString(tf), " err=", GetLastError()); return; }
   int h = FileOpen(fname, FILE_WRITE|FILE_CSV, ',');
   if(h == INVALID_HANDLE) { Print(EXPORT_TAG, ": FileOpen failed for ", fname, " err=", GetLastError()); return; }
   FileWriteString(h, "utc,open,high,low,close,tick_volume,spread");
   for(int i = 0; i < n; i++)
   {
      string line = IntegerToString((long)r[i].time) + ","
                 + DoubleToString(r[i].open, 10) + ","
                 + DoubleToString(r[i].high, 10) + ","
                 + DoubleToString(r[i].low, 10) + ","
                 + DoubleToString(r[i].close, 10) + ","
                 + IntegerToString(r[i].tick_volume) + ","
                 + IntegerToString(r[i].spread);
      FileWriteString(h, line);
   }
   FileClose(h);
   Print(EXPORT_TAG, ": ", EnumToString(tf), " exported ", n, " bars -> ", fname);
}

//--- write actual broker symbol specifications (for $30 risk + HWM verification)
void ExportSpecs(string fname)
{
   int h = FileOpen(fname, FILE_WRITE|FILE_CSV, ',');
   if(h == INVALID_HANDLE) { Print(EXPORT_TAG, ": FileOpen specs failed err=", GetLastError()); return; }
   FileWriteString(h, "key,value");
   FileWriteString(h, "symbol," + Symbol());
   FileWriteString(h, "digits," + IntegerToString((long)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS)));
   FileWriteString(h, "point," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_POINT), 10));
   FileWriteString(h, "tick_size," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE), 10));
   FileWriteString(h, "tick_value," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE), 10));
   FileWriteString(h, "trade_tick_size," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE), 10));
   FileWriteString(h, "trade_tick_value," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE), 10));
   FileWriteString(h, "volume_min," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), 10));
   FileWriteString(h, "volume_max," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), 10));
   FileWriteString(h, "volume_step," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), 10));
   FileWriteString(h, "stops_level," + IntegerToString((long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL)));
   FileWriteString(h, "freeze_level," + IntegerToString((long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)));
   FileWriteString(h, "trade_contract_size," + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE), 10));
   FileWriteString(h, "trade_mode," + IntegerToString((long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE)));
   FileWriteString(h, "account_leverage," + IntegerToString((long)AccountInfoInteger(ACCOUNT_LEVERAGE)));
   FileWriteString(h, "account_currency," + AccountInfoString(ACCOUNT_CURRENCY));
   FileWriteString(h, "account_margin_mode," + IntegerToString((long)AccountInfoInteger(ACCOUNT_MARGIN_MODE)));
   FileClose(h);
   Print(EXPORT_TAG, ": specs written -> ", fname);
}
