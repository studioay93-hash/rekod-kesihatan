//+------------------------------------------------------------------+
//|                                              AI_Scalper_M1.mq5   |
//|  Robot scalping agresif M1: analisis candle + trend + skor       |
//|  AMARAN: Trading berisiko tinggi. Uji di akaun DEMO dahulu.      |
//+------------------------------------------------------------------+
#property copyright "AI Scalper M1"
#property version   "1.00"
#property description "Scalper agresif M1 - EMA trend, HTF filter, corak candle, RSI, ATR SL/TP"

#include <Trade\Trade.mqh>

//=== INPUT ==========================================================
input group "=== Pengurusan Risiko ==="
input bool   InpUseRiskPercent       = true;   // Guna lot ikut % risiko
input double InpRiskPercent          = 1.0;    // Risiko setiap trade (% ekuiti)
input double InpFixedLot             = 0.01;   // Lot tetap (jika risiko % off)
input double InpMaxDailyLossPct      = 5.0;    // Had rugi harian % (0 = off)
input double InpDailyTargetPct       = 0.0;    // Sasaran untung harian % (0 = off)
input int    InpMaxPositions         = 3;      // Maksimum posisi terbuka serentak
input int    InpMaxSpreadPoints      = 30;     // Spread maksimum (points)

input group "=== Strategi (Trend + Candle) ==="
input ENUM_TIMEFRAMES InpTF          = PERIOD_M1; // Timeframe dagangan
input int    InpEmaFast              = 9;      // EMA laju
input int    InpEmaSlow              = 21;     // EMA perlahan
input int    InpEmaTrend             = 200;    // EMA trend utama
input ENUM_TIMEFRAMES InpHTF         = PERIOD_M5; // Timeframe tinggi (penapis trend)
input int    InpHtfEma               = 50;     // EMA timeframe tinggi
input int    InpRsiPeriod            = 7;      // Tempoh RSI
input double InpRsiBuyMax            = 75.0;   // RSI maks untuk BUY (elak overbought)
input double InpRsiSellMin           = 25.0;   // RSI min untuk SELL (elak oversold)
input int    InpAtrPeriod            = 14;     // Tempoh ATR
input int    InpMinScore             = 5;      // Skor minimum masuk (rendah = lebih agresif, 3-12)
input bool   InpCloseOnReverse       = true;   // Tutup posisi lawan bila signal berbalik
input int    InpCooldownBars         = 1;      // Bar menunggu selepas setiap entry

input group "=== Stop Loss / Take Profit ==="
input double InpSlAtrMult            = 1.5;    // SL = ATR x
input double InpTpAtrMult            = 2.0;    // TP = ATR x
input bool   InpUseBreakeven         = true;   // Guna breakeven
input double InpBeTriggerAtr         = 0.8;    // Breakeven bila untung >= ATR x
input bool   InpUseTrailing          = true;   // Guna trailing stop
input double InpTrailAtr             = 1.0;    // Jarak trailing = ATR x

input group "=== Penapis Masa (waktu server) ==="
input bool   InpUseTimeFilter        = false;  // Guna penapis masa
input int    InpStartHour            = 8;      // Jam mula
input int    InpEndHour              = 22;     // Jam tamat

input group "=== Lain-lain ==="
input ulong  InpMagic                = 20261216; // Magic number
input int    InpSlippage             = 20;     // Slippage maks (points)

//=== GLOBAL =========================================================
CTrade   trade;
int      hEmaFast = INVALID_HANDLE, hEmaSlow = INVALID_HANDLE, hEmaTrend = INVALID_HANDLE;
int      hHtfEma  = INVALID_HANDLE, hRsi     = INVALID_HANDLE, hAtr      = INVALID_HANDLE;
datetime lastBarTime     = 0;
int      barsSinceTrade  = 1000;
int      currentDay      = -1;
double   dayStartEquity  = 0;
bool     dailyStopped    = false;
int      lastBuyScore    = 0, lastSellScore = 0;
string   lastPattern     = "-";

//+------------------------------------------------------------------+
int OnInit()
{
   hEmaFast  = iMA(_Symbol, InpTF, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   hEmaSlow  = iMA(_Symbol, InpTF, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   hEmaTrend = iMA(_Symbol, InpTF, InpEmaTrend, 0, MODE_EMA, PRICE_CLOSE);
   hHtfEma   = iMA(_Symbol, InpHTF, InpHtfEma, 0, MODE_EMA, PRICE_CLOSE);
   hRsi      = iRSI(_Symbol, InpTF, InpRsiPeriod, PRICE_CLOSE);
   hAtr      = iATR(_Symbol, InpTF, InpAtrPeriod);

   if(hEmaFast == INVALID_HANDLE || hEmaSlow == INVALID_HANDLE || hEmaTrend == INVALID_HANDLE ||
      hHtfEma == INVALID_HANDLE || hRsi == INVALID_HANDLE || hAtr == INVALID_HANDLE)
   {
      Print("Gagal cipta indikator. Error: ", GetLastError());
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   CheckDay();
   Print("AI Scalper M1 dimulakan pada ", _Symbol);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(hEmaFast);
   IndicatorRelease(hEmaSlow);
   IndicatorRelease(hEmaTrend);
   IndicatorRelease(hHtfEma);
   IndicatorRelease(hRsi);
   IndicatorRelease(hAtr);
   Comment("");
}

//+------------------------------------------------------------------+
void OnTick()
{
   CheckDay();
   ManagePositions();
   ShowStatus();

   if(dailyStopped)
      return;

   // Analisis hanya sekali setiap candle baru ditutup
   datetime t = iTime(_Symbol, InpTF, 0);
   if(t == 0 || t == lastBarTime)
      return;
   lastBarTime = t;
   barsSinceTrade++;

   double atr = 0;
   int signal = GetSignal(atr);

   if(signal != 0 && InpCloseOnReverse)
      ClosePositions(signal > 0 ? POSITION_TYPE_SELL : POSITION_TYPE_BUY);

   if(signal == 0)                              return;
   if(!SpreadOk())                              return;
   if(!TimeOk())                                return;
   if(CountPositions(-1) >= InpMaxPositions)    return;
   if(barsSinceTrade < InpCooldownBars)         return;

   if(OpenTrade(signal, atr))
      barsSinceTrade = 0;
}

//+------------------------------------------------------------------+
//| Analisis: pulangkan 1 = BUY, -1 = SELL, 0 = tiada                 |
//+------------------------------------------------------------------+
int GetSignal(double &atr)
{
   MqlRates r[];
   double ef[], es[], et[], rsi[], atrb[], htf[];
   ArraySetAsSeries(r, true);
   ArraySetAsSeries(ef, true);
   ArraySetAsSeries(es, true);
   ArraySetAsSeries(et, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(atrb, true);
   ArraySetAsSeries(htf, true);

   if(CopyRates(_Symbol, InpTF, 0, 5, r) < 5)       return 0;
   if(CopyBuffer(hEmaFast, 0, 0, 4, ef) < 4)        return 0;
   if(CopyBuffer(hEmaSlow, 0, 0, 4, es) < 4)        return 0;
   if(CopyBuffer(hEmaTrend, 0, 0, 4, et) < 4)       return 0;
   if(CopyBuffer(hRsi, 0, 0, 3, rsi) < 3)           return 0;
   if(CopyBuffer(hAtr, 0, 0, 3, atrb) < 3)          return 0;
   if(CopyBuffer(hHtfEma, 0, 0, 3, htf) < 3)        return 0;

   double htfClose = iClose(_Symbol, InpHTF, 1);
   atr = atrb[1];
   if(atr <= 0 || htfClose <= 0) return 0;

   // Candle [1] = candle terakhir yang sudah tutup, [2] = sebelumnya
   double o1 = r[1].open, c1 = r[1].close, h1 = r[1].high, l1 = r[1].low;
   double o2 = r[2].open, c2 = r[2].close, h2 = r[2].high, l2 = r[2].low;
   double range1 = h1 - l1;
   if(range1 <= 0) return 0;
   double body1  = MathAbs(c1 - o1);
   double upper1 = h1 - MathMax(o1, c1);
   double lower1 = MathMin(o1, c1) - l1;

   //--- Corak candle
   bool bullEngulf   = (c1 > o1 && c2 < o2 && c1 >= o2 && o1 <= c2);
   bool bearEngulf   = (c1 < o1 && c2 > o2 && c1 <= o2 && o1 >= c2);
   bool hammer       = (lower1 >= 0.55 * range1 && body1 <= 0.35 * range1);
   bool shootingStar = (upper1 >= 0.55 * range1 && body1 <= 0.35 * range1);
   bool bullMomentum = (c1 > o1 && body1 >= 0.6 * range1 && body1 >= 0.5 * atr);
   bool bearMomentum = (c1 < o1 && body1 >= 0.6 * range1 && body1 >= 0.5 * atr);
   bool breakHigh    = (c1 > h2);
   bool breakLow     = (c1 < l2);

   //--- Trend
   bool emaBull   = ef[1] > es[1];
   bool emaBear   = ef[1] < es[1];
   bool crossUp   = emaBull && ef[2] <= es[2];
   bool crossDown = emaBear && ef[2] >= es[2];
   bool trendBull = c1 > et[1] && et[1] > et[3];
   bool trendBear = c1 < et[1] && et[1] < et[3];
   bool htfBull   = htfClose > htf[1];
   bool htfBear   = htfClose < htf[1];

   //--- Skor BUY
   int bs = 0;
   if(trendBull)                          bs += 1;
   if(htfBull)                            bs += 1;
   if(emaBull)                            bs += 1;
   if(crossUp)                            bs += 2;
   if(bullEngulf)                         bs += 2;
   if(hammer && (trendBull || htfBull))   bs += 2;
   if(bullMomentum)                       bs += 1;
   if(breakHigh)                          bs += 1;
   if(rsi[1] > 50 && rsi[1] < InpRsiBuyMax) bs += 1;

   //--- Skor SELL
   int ss = 0;
   if(trendBear)                          ss += 1;
   if(htfBear)                            ss += 1;
   if(emaBear)                            ss += 1;
   if(crossDown)                          ss += 2;
   if(bearEngulf)                         ss += 2;
   if(shootingStar && (trendBear || htfBear)) ss += 2;
   if(bearMomentum)                       ss += 1;
   if(breakLow)                           ss += 1;
   if(rsi[1] < 50 && rsi[1] > InpRsiSellMin) ss += 1;

   lastBuyScore  = bs;
   lastSellScore = ss;
   lastPattern   = bullEngulf ? "Bullish Engulfing" : bearEngulf ? "Bearish Engulfing" :
                   hammer ? "Hammer/Pin bar" : shootingStar ? "Shooting Star" :
                   bullMomentum ? "Bull Momentum" : bearMomentum ? "Bear Momentum" : "-";

   // Syarat wajib: arah EMA mesti selari & RSI tidak ekstrem
   if(emaBull && rsi[1] < InpRsiBuyMax && bs >= InpMinScore && bs > ss)
      return 1;
   if(emaBear && rsi[1] > InpRsiSellMin && ss >= InpMinScore && ss > bs)
      return -1;
   return 0;
}

//+------------------------------------------------------------------+
bool OpenTrade(int dir, double atr)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double minDist = (double)(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + 5) * _Point;

   double slDist = MathMax(atr * InpSlAtrMult, minDist);
   double tpDist = MathMax(atr * InpTpAtrMult, minDist);

   double lot = CalcLot(slDist, dir);
   if(lot <= 0)
   {
      Print("Lot tidak sah / margin tidak cukup.");
      return false;
   }

   bool ok;
   if(dir > 0)
   {
      double sl = NormalizeDouble(ask - slDist, _Digits);
      double tp = NormalizeDouble(ask + tpDist, _Digits);
      ok = trade.Buy(lot, _Symbol, ask, sl, tp, "AI M1 BUY");
   }
   else
   {
      double sl = NormalizeDouble(bid + slDist, _Digits);
      double tp = NormalizeDouble(bid - tpDist, _Digits);
      ok = trade.Sell(lot, _Symbol, bid, sl, tp, "AI M1 SELL");
   }

   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
   {
      Print("Order gagal. Retcode: ", rc, " - ", trade.ResultRetcodeDescription());
      return false;
   }
   Print(dir > 0 ? "BUY " : "SELL ", DoubleToString(lot, 2), " | Skor B/S: ",
         lastBuyScore, "/", lastSellScore, " | Corak: ", lastPattern);
   return true;
}

//+------------------------------------------------------------------+
double CalcLot(double slDist, int dir)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0) step = 0.01;

   double lot = InpFixedLot;
   if(InpUseRiskPercent)
   {
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tickValue > 0 && tickSize > 0 && slDist > 0)
      {
         double riskMoney  = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiskPercent / 100.0;
         double lossPerLot = slDist / tickSize * tickValue;
         if(lossPerLot > 0) lot = riskMoney / lossPerLot;
      }
   }

   lot = MathFloor(lot / step) * step;
   lot = MathMax(minLot, MathMin(maxLot, lot));

   // Kurangkan lot jika margin tidak cukup
   ENUM_ORDER_TYPE ot = dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double price = dir > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double margin = 0;
   while(lot >= minLot)
   {
      if(OrderCalcMargin(ot, _Symbol, lot, price, margin) && margin < freeMargin * 0.9)
         break;
      lot -= step;
   }
   if(lot < minLot) return 0;

   int volDigits = (int)MathMax(0, MathCeil(-MathLog10(step)));
   return NormalizeDouble(lot, volDigits);
}

//+------------------------------------------------------------------+
//| Breakeven + trailing stop                                         |
//+------------------------------------------------------------------+
void ManagePositions()
{
   double atrb[];
   ArraySetAsSeries(atrb, true);
   if(CopyBuffer(hAtr, 0, 1, 1, atrb) < 1) return;
   double atr = atrb[0];
   if(atr <= 0) return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stopLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double minStep = 0.1 * atr; // elak modify terlalu kerap

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long   type = PositionGetInteger(POSITION_TYPE);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double newSL = sl;

      if(type == POSITION_TYPE_BUY)
      {
         double profit = bid - open;
         if(InpUseBreakeven && profit >= InpBeTriggerAtr * atr && (sl == 0 || sl < open))
            newSL = open + 2 * _Point;
         if(InpUseTrailing && profit >= InpTrailAtr * atr)
         {
            double t = bid - InpTrailAtr * atr;
            if(t > newSL) newSL = t;
         }
         newSL = NormalizeDouble(newSL, _Digits);
         if(newSL > 0 && (sl == 0 || newSL >= sl + minStep || (sl < open && newSL >= open))
            && newSL < bid - stopLevel && newSL != sl)
            trade.PositionModify(ticket, newSL, tp);
      }
      else if(type == POSITION_TYPE_SELL)
      {
         double profit = open - ask;
         if(InpUseBreakeven && profit >= InpBeTriggerAtr * atr && (sl == 0 || sl > open))
            newSL = open - 2 * _Point;
         if(InpUseTrailing && profit >= InpTrailAtr * atr)
         {
            double t = ask + InpTrailAtr * atr;
            if(newSL == 0 || t < newSL) newSL = t;
         }
         newSL = NormalizeDouble(newSL, _Digits);
         if(newSL > 0 && (sl == 0 || newSL <= sl - minStep || (sl > open && newSL <= open))
            && newSL > ask + stopLevel && newSL != sl)
            trade.PositionModify(ticket, newSL, tp);
      }
   }
}

//+------------------------------------------------------------------+
//| Kawalan harian: had rugi & sasaran untung                         |
//+------------------------------------------------------------------+
void CheckDay()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(dt.day_of_year != currentDay)
   {
      currentDay     = dt.day_of_year;
      dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      dailyStopped   = false;
   }
   if(dayStartEquity <= 0 || dailyStopped) return;

   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double pct = (eq - dayStartEquity) / dayStartEquity * 100.0;

   if(InpMaxDailyLossPct > 0 && -pct >= InpMaxDailyLossPct)
   {
      ClosePositions(-1);
      dailyStopped = true;
      Print("Had rugi harian dicapai (", DoubleToString(pct, 2), "%). Robot berhenti hingga esok.");
   }
   else if(InpDailyTargetPct > 0 && pct >= InpDailyTargetPct)
   {
      ClosePositions(-1);
      dailyStopped = true;
      Print("Sasaran untung harian dicapai (", DoubleToString(pct, 2), "%). Robot berhenti hingga esok.");
   }
}

//+------------------------------------------------------------------+
//| type: POSITION_TYPE_BUY / POSITION_TYPE_SELL / -1 = semua         |
//+------------------------------------------------------------------+
int CountPositions(long type)
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(type >= 0 && PositionGetInteger(POSITION_TYPE) != type) continue;
      n++;
   }
   return n;
}

void ClosePositions(long type)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(type >= 0 && PositionGetInteger(POSITION_TYPE) != type) continue;
      if(!trade.PositionClose(ticket))
         Print("Gagal tutup #", ticket, " : ", trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
bool SpreadOk()
{
   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   return (InpMaxSpreadPoints <= 0 || spread <= InpMaxSpreadPoints);
}

bool TimeOk()
{
   if(!InpUseTimeFilter) return true;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpStartHour <= InpEndHour)
      return (dt.hour >= InpStartHour && dt.hour < InpEndHour);
   return (dt.hour >= InpStartHour || dt.hour < InpEndHour); // merentas tengah malam
}

void ShowStatus()
{
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double pct = dayStartEquity > 0 ? (eq - dayStartEquity) / dayStartEquity * 100.0 : 0;
   Comment("=== AI Scalper M1 ===\n",
           "Status      : ", dailyStopped ? "BERHENTI (had harian)" : "AKTIF", "\n",
           "Skor BUY    : ", lastBuyScore, "  |  Skor SELL: ", lastSellScore, "  (min ", InpMinScore, ")\n",
           "Corak candle: ", lastPattern, "\n",
           "Posisi      : ", CountPositions(-1), " / ", InpMaxPositions, "\n",
           "Spread      : ", SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), " pts\n",
           "P/L hari ini: ", DoubleToString(pct, 2), "%");
}
//+------------------------------------------------------------------+
