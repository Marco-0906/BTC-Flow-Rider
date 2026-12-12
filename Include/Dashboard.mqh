//+------------------------------------------------------------------+
//|                                                     Dashboard.mqh|
//|  Chart dashboard + emergency trading controls for BTC Flow Rider|
//+------------------------------------------------------------------+
#ifndef DASHBOARD_MQH
#define DASHBOARD_MQH

class CDashboard
  {
private:
   string m_prefix;
   string m_btnStop;
   string m_btnResume;

public:
   CDashboard()
     {
      m_prefix = "BTCFR_";
      m_btnStop   = m_prefix + "EMERGENCY_STOP";
      m_btnResume = m_prefix + "RESUME";
     }

   void CreateEmergencyButtons()
     {
      CreateButton(m_btnStop, "EMERGENCY STOP", 10, 20, 130, 22, clrDarkRed, clrWhite);
      CreateButton(m_btnResume, "RESUME", 10, 46, 130, 22, clrDarkGreen, clrWhite);
      if(GlobalVariableCheck(m_prefix + "LOCKED"))
        {
         ObjectSetInteger(0, m_btnStop, OBJPROP_STATE, true);
         ObjectSetInteger(0, m_btnResume, OBJPROP_STATE, false);
        }
      ChartRedraw();
     }

   void CreateButton(const string name, const string text, int x, int y,
                    int w, int h, color bg, color fg)
     {
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, name, OBJPROP_COLOR, fg);
      ObjectSetInteger(0, name, OBJPROP_STATE, false);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
     }

   // Called from OnChartEvent with lparam (the clicked object ID).
   // Returns "stop", "resume", or "" if the click was not on our buttons.
   string HandleChartEvent(const long lparam)
     {
      if(lparam == ObjectFind(0, m_btnStop))
        {
         GlobalVariableSet(m_prefix + "LOCKED", 1.0);
         ObjectSetInteger(0, m_btnStop, OBJPROP_STATE, true);
         Print("BTCFR: EMERGENCY LOCK set from dashboard.");
         return "stop";
        }
      if(lparam == ObjectFind(0, m_btnResume))
        {
         GlobalVariableSet(m_prefix + "LOCKED", 0.0);
         ObjectSetInteger(0, m_btnResume, OBJPROP_STATE, false);
         Print("BTCFR: EMERGENCY LOCK cleared from dashboard.");
         return "resume";
        }
      return "";
     }

   void Render(string status,
               string symbol, double price,
               string m1Momentum, string m5Bias, string regime,
               double buyP, double sellP, double spread,
               double balance, double equity, double lot,
               double hwm, double openPos, double initRisk,
               double floatingPnl, string trailing,
               double dayPnl, double dd, string lockStatus)
     {
      string c = "";
      c += "========== BTC FLOW RIDER ==========\n";
      c += "Status: " + status + "\n";
      c += "Symbol: " + symbol + "   Price: " + DoubleToString(price, 2) + "\n";
      c += "M1 Momentum: " + m1Momentum + "\n";
      c += "M5 Bias: " + m5Bias + "   Regime: " + regime + "\n";
      c += "Buy Pressure: " + DoubleToString(buyP, 2) +
           "   Sell Pressure: " + DoubleToString(sellP, 2) + "\n";
      c += "Spread: " + DoubleToString(spread, 2) + "\n";
      c += "Balance: " + DoubleToString(balance, 2) +
           "   Equity: " + DoubleToString(equity, 2) + "\n";
      c += "Lot Size: " + DoubleToString(lot, 2) +
           "   HWM: " + DoubleToString(hwm, 2) + "\n";
      c += "Open Position: " + (openPos > 0 ? "YES" : "NO") + "\n";
      c += "Initial Risk: $" + DoubleToString(initRisk, 2) +
           "   Floating P/L: $" + DoubleToString(floatingPnl, 2) + "\n";
      c += "Trailing: " + trailing + "\n";
      c += "Day P/L: $" + DoubleToString(dayPnl, 2) +
           "   Drawdown: " + DoubleToString(dd, 1) + "%\n";
      c += "Trading Lock: " + lockStatus + "\n";
      c += "=====================================\n";
      c += "Buttons: [EMERGENCY STOP] [RESUME]\n";
      Comment(c);
     }

   void Clear()
     {
      Comment("");
     }
};

#endif // DASHBOARD_MQH
