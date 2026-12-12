//+------------------------------------------------------------------+
//|                                                 PositionManager.mqh|
//|  Single-position ownership and identification for BTC Flow Rider|
//+------------------------------------------------------------------+
#ifndef POSITION_MANAGER_MQH
#define POSITION_MANAGER_MQH

#include <Trade\PositionInfo.mqh>

class CPositionManager
  {
private:
   long m_magic;

public:
   CPositionManager() { m_magic = 0; }
   void Init(long magic) { m_magic = magic; }

   // Find our open position on this symbol. Returns ticket, 0 if none.
   // On netting accounts the magic identifies ownership; on hedging we
   // still require an exact magic match — otherwise we refuse to trade.
   ulong FindOurPosition(const string symbol)
     {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != symbol)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         return ticket;
        }
      return 0;
     }

   // Count positions with our magic on this symbol (should be <= 1).
   int CountOurPositions(const string symbol)
     {
      int n = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != symbol)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         n++;
        }
      return n;
     }

   // Foreign (manual or other-EA) BTC positions — netting collision guard.
   bool ForeignPositionExists(const string symbol)
     {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != symbol)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) == m_magic)
            continue;
         return true;   // someone else owns a BTCUSD position
        }
      return false;
     }

   bool PendingOrderExists(const string symbol)
     {
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         ulong ticket = OrderGetTicket(i);
         if(ticket == 0)
            continue;
         if(OrderGetString(ORDER_SYMBOL) != symbol)
            continue;
         if(OrderGetInteger(ORDER_MAGIC) == m_magic)
            continue;
         return true;
        }
      return false;
     }

   double PositionSl(const ulong ticket)
     {
      return PositionGetDouble(POSITION_SL);
     }
   double PositionTp(const ulong ticket)
     {
      return PositionGetDouble(POSITION_TP);
     }
   double PositionPrice(const ulong ticket)
     {
      return PositionGetDouble(POSITION_PRICE_OPEN);
     }
   double PositionVolume(const ulong ticket)
     {
      return PositionGetDouble(POSITION_VOLUME);
     }
   long   PositionType(const ulong ticket)
     {
      return PositionGetInteger(POSITION_TYPE);
     }
};

#endif // POSITION_MANAGER_MQH
