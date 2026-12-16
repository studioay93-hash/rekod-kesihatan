//+------------------------------------------------------------------+
//|                                              AI_Scalper_M1.mq5   |
//|  Robot scalping agresif M1 khas GOLD (XAUUSD)                     |
//|  Untung setiap trade: $1 - $5 (ikut volatiliti ATR)               |
//|  AMARAN: Trading berisiko tinggi. Uji di akaun DEMO dahulu.      |
//+------------------------------------------------------------------+
#property copyright "AI Scalper M1"
#property version   "2.10"
#property description "Scalper agresif M1 khas GOLD - untung $1-$5 setiap trade"

#include <Trade\Trade.mqh>

//=== MOD AGRESIF ===================================================
enum ENUM_AGGR_MODE
{
   MOD_NORMAL         = 0, // Normal (lebih selektif)
   MOD_AGRESIF        = 1, // Agresif
   MOD_SANGAT_AGRESIF = 2, // Sangat Agresif
   MOD_CUSTOM         = 3  // Custom (guna tetapan manual di bawah)
};

//=== INPUT ==========================================================
input group "=== Mod Robot ==="
input ENUM_AGGR_MODE InpMode         = MOD_AGRESIF; // Mod agresif

input group "=== Pengurusan Risiko ==="
input bool   InpUseRiskPercent       = false;  // Guna lot ikut % risiko (false = lot tetap)
input double InpRiskPercent          = 1.0;    // Risiko setiap trade (% ekuiti)
input double InpFixedLot             = 0.01;   // Lot tetap
input double InpMaxLossMoney         = 5.0;    // Rugi maksimum setiap trade ($) - had SL
input double InpMaxDailyLossPct      = 5.0;    // Had rugi harian % (0 = off)
input double InpDailyTargetPct       = 0.0;    // Sasaran untung harian % (0 = off)
input int    InpMaxPositions         = 3;      // [Custom] Maksimum posisi terbuka serentak
input double InpMaxSpreadPrice       = 0.40;   // Spread maksimum (harga gold, cth 0.40 = 40 sen)

input group "=== Strategi (Trend + Candle) ==="
input ENUM_TIMEFRAMES InpTF          = PERIOD_M1; // Timeframe dagangan
input int    InpEmaFast              = 9;      // EMA laju
input int    InpEmaSlow              = 21;     // EMA perlahan
input int    InpEmaTrend             = 200;    // EMA trend utama
input ENUM_TIMEFRAMES InpHTF         = PERIOD_M5; // Timeframe tinggi (penapis trend)
input int    InpHtfEma               = 50;     // EMA timeframe tinggi
input int    InpRsiPeriod            = 7;      // Tempoh RSI
input double InpRsiBuyMax            = 75.0;   // [Custom] RSI maks untuk BUY (elak overbought)
input double InpRsiSellMin           = 25.0;   // [Custom] RSI min untuk SELL (elak oversold)
input int    InpAtrPeriod            = 14;     // Tempoh ATR
input int    InpMinScore             = 5;      // [Custom] Skor minimum masuk (rendah = lebih agresif, 3-12)
input bool   InpCloseOnReverse       = true;   // Tutup posisi lawan bila signal berbalik
input int    InpCooldownBars         = 1;      // [Custom] Bar menunggu selepas setiap entry

input group "=== Sasaran Untung ($) / Stop Loss ==="
input double InpTpMinMoney           = 1.0;    // Untung minimum setiap trade ($)
input double InpTpMaxMoney           = 5.0;    // Untung maksimum setiap trade ($)
input double InpTpAtrMult            = 1.0;    // Saiz TP asal = ATR x (kemudian dihadkan $min-$max)
input double InpSlAtrMult            = 1.5;    // SL = ATR x (dihadkan oleh InpMaxLossMoney)
input bool   InpUseBreakeven         = true;   // Guna breakeven
input double InpBePercent            = 60.0;   // Breakeven bila untung capai % sasaran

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

// Tetapan berkesan (ditentukan oleh mod)
int      gMinScore    = 5;
int      gMaxPos      = 3;
int      gCooldown    = 1;
double   gRsiBuyMax   = 75.0;
double   gRsiSellMin  = 25.0;
string   gModeName    = "";

//+------------------------------------------------------------------+
void ApplyMode()
{
   switch(InpMode)
   {
      case MOD_NORMAL:
         gMinScore = 6; gMaxPos = 2; gCooldown = 3; gRsiBuyMax = 70; gRsiSellMin = 30;
         gModeName = "NORMAL";
         break;
      case MOD_AGRESIF:
         gMinScore = 5; gMaxPos = 3; gCooldown = 1; gRsiBuyMax = 75; gRsiSellMin = 25;
         gModeName = "AGRESIF";
         break;
      case MOD_SANGAT_AGRESIF:
         gMinScore = 3; gMaxPos = 5; gCooldown = 0; gRsiBuyMax = 80; gRsiSellMin = 20;
         gModeName = "SANGAT AGRESIF";
         break;
      default:
         gMinScore = InpMinScore; gMaxPos = InpMaxPositions; gCooldown = InpCooldownBars;
         gRsiBuyMax = InpRsiBuyMax; gRsiSellMin = InpRsiSellMin;
         gModeName = "CUSTOM";
         break;
   }
}

//+------------------------------------------------------------------+
int OnInit()
{
   string sym = _Symbol;
   StringToUpper(sym);
   if(StringFind(sym, "XAU") < 0 && StringFind(sym, "GOLD") < 0)
   {
      Alert("AI Scalper M1 hanya untuk GOLD (XAUUSD). Simbol semasa: ", _Symbol);
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpTpMinMoney <= 0 || InpTpMaxMoney < InpTpMinMoney)
   {
      Alert("Tetapan untung tidak sah: InpTpMinMoney mesti > 0 dan <= InpTpMaxMoney");
      return INIT_PARAMETERS_INCORRECT;
   }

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

   ApplyMode();
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   CheckDay();
   Print("AI Scalper M1 (GOLD) dimulakan pada ", _Symbol, " | Sasaran untung $", InpTpMinMoney, " - $", InpTpMaxMoney,
         " | Mod: ", gModeName, " (skor min ", gMinScore, ", maks posisi ", gMaxPos, ", cooldown ", gCooldown, ")");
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
   if(CountPositions(-1) >= gMaxPos)            return;
   if(barsSinceTrade < gCooldown)               return;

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
   if(rsi[1] > 50 && rsi[1] < gRsiBuyMax) bs += 1;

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
   if(rsi[1] < 50 && rsi[1] > gRsiSellMin) ss += 1;

   lastBuyScore  = bs;
   lastSellScore = ss;
   lastPattern   = bullEngulf ? "Bullish Engulfing" : bearEngulf ? "Bearish Engulfing" :
                   hammer ? "Hammer/Pin bar" : shootingStar ? "Shooting Star" :
                   bullMomentum ? "Bull Momentum" : bearMomentum ? "Bear Momentum" : "-";

   // Syarat wajib: arah EMA mesti selari & RSI tidak ekstrem
   if(emaBull && rsi[1] < gRsiBuyMax && bs >= gMinScore && bs > ss)
      return 1;
   if(emaBear && rsi[1] > gRsiSellMin && ss >= gMinScore && ss > bs)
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

   double lot = CalcLot(slDist, dir);
   if(lot <= 0)
   {
      Print("Lot tidak sah / margin tidak cukup.");
      return false;
   }

   // Nilai $ bagi pergerakan harga 1.00 untuk lot ini
   double moneyPerUnit = MoneyPerPriceUnit() * lot;
   if(moneyPerUnit <= 0) return false;

   // Sasaran untung ($): ikut ATR, dihadkan antara $min dan $max
   double targetMoney = atr * InpTpAtrMult * moneyPerUnit;
   targetMoney = MathMax(InpTpMinMoney, MathMin(InpTpMaxMoney, targetMoney));
   double tpDist = targetMoney / moneyPerUnit;

   // Had rugi ($) setiap trade
   if(InpMaxLossMoney > 0 && slDist * moneyPerUnit > InpMaxLossMoney)
      slDist = InpMaxLossMoney / moneyPerUnit;

   double spread = ask - bid;
   if(tpDist < minDist || tpDist <= spread || slDist < minDist)
   {
      Print("Langkau: jarak TP/SL terlalu dekat untuk lot ", DoubleToString(lot, 2),
            " (TP ", DoubleToString(tpDist, _Digits), ", spread ", DoubleToString(spread, _Digits),
            "). Kecilkan lot atau naikkan sasaran $.");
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
   Print(dir > 0 ? "BUY " : "SELL ", DoubleToString(lot, 2),
         " | Sasaran +$", DoubleToString(targetMoney, 2),
         " | Had rugi -$", DoubleToString(slDist * moneyPerUnit, 2), " | Skor B/S: ",
         lastBuyScore, "/", lastSellScore, " | Corak: ", lastPattern);
   return true;
}

//+------------------------------------------------------------------+
//| $ bagi pergerakan harga 1.00 untuk 1 lot                          |
//+------------------------------------------------------------------+
double MoneyPerPriceUnit()
{
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickValue <= 0 || tickSize <= 0) return 0;
   return tickValue / tickSize;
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
      double mpu = MoneyPerPriceUnit();
      if(mpu > 0 && slDist > 0)
      {
         double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiskPercent / 100.0;
         if(InpMaxLossMoney > 0) riskMoney = MathMin(riskMoney, InpMaxLossMoney);
         lot = riskMoney / (slDist * mpu);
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
//| Breakeven + tutup paksa bila untung capai had $ maksimum          |
//+------------------------------------------------------------------+
void ManagePositions()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stopLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double mpu = MoneyPerPriceUnit();

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long   type   = PositionGetInteger(POSITION_TYPE);
      double open   = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl     = PositionGetDouble(POSITION_SL);
      double tp     = PositionGetDouble(POSITION_TP);
      double vol    = PositionGetDouble(POSITION_VOLUME);
      double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);

      // Sasaran $ posisi ini (dari harga TP), jika tiada guna had maksimum
      double target = InpTpMaxMoney;
      if(tp > 0 && mpu > 0)
         target = MathMin(InpTpMaxMoney, MathAbs(tp - open) * mpu * vol);

      // Tutup terus jika untung sudah capai sasaran (jaga-jaga TP tidak kena)
      if(profit >= target)
      {
         if(trade.PositionClose(ticket))
            Print("Ambil untung #", ticket, " +$", DoubleToString(profit, 2));
         continue;
      }

      if(!InpUseBreakeven || profit < target * InpBePercent / 100.0) continue;

      if(type == POSITION_TYPE_BUY && (sl == 0 || sl < open))
      {
         double newSL = NormalizeDouble(open + 2 * _Point, _Digits);
         if(newSL < bid - stopLevel)
            trade.PositionModify(ticket, newSL, tp);
      }
      else if(type == POSITION_TYPE_SELL && (sl == 0 || sl > open))
      {
         double newSL = NormalizeDouble(open - 2 * _Point, _Digits);
         if(newSL > ask + stopLevel)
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
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return (InpMaxSpreadPrice <= 0 || spread <= InpMaxSpreadPrice);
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
   Comment("=== AI Scalper M1 (GOLD) ===\n",
           "Mod         : ", gModeName, "\n",
           "Status      : ", dailyStopped ? "BERHENTI (had harian)" : "AKTIF", "\n",
           "Skor BUY    : ", lastBuyScore, "  |  Skor SELL: ", lastSellScore, "  (min ", gMinScore, ")\n",
           "Corak candle: ", lastPattern, "\n",
           "Posisi      : ", CountPositions(-1), " / ", gMaxPos, "\n",
           "Spread      : ", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits), "\n",
           "Sasaran     : $", DoubleToString(InpTpMinMoney, 2), " - $", DoubleToString(InpTpMaxMoney, 2), " / trade\n",
           "P/L hari ini: ", DoubleToString(pct, 2), "%");
}
//+------------------------------------------------------------------+
