//+------------------------------------------------------------------+
//|                                          AI_TrendCandle_EA.mq5   |
//|  Robot trading MT5: auto BUY/SELL berdasarkan analisis candle,   |
//|  trend multi-timeframe, sistem skor keyakinan & anggaran harga.  |
//|                                                                  |
//|  AMARAN: Tiada robot yang boleh menjamin keuntungan. Uji dahulu  |
//|  di Strategy Tester & akaun DEMO sebelum guna wang sebenar.      |
//+------------------------------------------------------------------+
#property copyright "AI Trend Candle EA"
#property version   "1.00"
#property description "Auto BUY/SELL: analisis candle + trend + skor keyakinan + anggaran harga"

#include <Trade\Trade.mqh>

//==================== INPUT ====================
input group "=== Umum ==="
input ulong           InpMagic          = 20261215;      // Magic number
input ENUM_TIMEFRAMES InpTF             = PERIOD_CURRENT; // Timeframe isyarat
input ENUM_TIMEFRAMES InpHTF            = PERIOD_H4;      // Timeframe besar (penapis trend)
input bool            InpAutoTrade      = true;           // Benarkan auto buy/sell
input string          InpComment        = "AI-TC-EA";     // Komen order

input group "=== Trend ==="
input int             InpFastEMA        = 20;             // EMA laju
input int             InpSlowEMA        = 50;             // EMA perlahan
input int             InpTrendEMA       = 200;            // EMA trend utama
input int             InpHTF_EMA        = 50;             // EMA timeframe besar
input int             InpADXPeriod      = 14;             // Tempoh ADX
input double          InpADXMin         = 20.0;           // ADX minimum (kekuatan trend)
input int             InpRSIPeriod      = 14;             // Tempoh RSI

input group "=== Keputusan (Skor) ==="
input int             InpMinScore       = 6;              // Skor bersih minimum untuk masuk
input double          InpMinConfidence  = 65.0;           // Keyakinan minimum (%)
input bool            InpCloseOnOpposite= true;           // Tutup posisi bila isyarat berlawanan kuat

input group "=== Anggaran (Forecast) ==="
input int             InpRegBars        = 30;             // Bar untuk regresi linear
input int             InpForecastBars   = 5;              // Anggar berapa bar ke depan
input bool            InpDrawForecast   = true;           // Lukis garis anggaran pada carta

input group "=== Risiko ==="
input double          InpRiskPercent    = 1.0;            // Risiko setiap trade (% baki)
input double          InpFixedLot       = 0.0;            // Lot tetap (0 = guna % risiko)
input int             InpATRPeriod      = 14;             // Tempoh ATR
input double          InpSL_ATR         = 1.5;            // Stop Loss = ATR x
input double          InpTP_ATR         = 3.0;            // Take Profit = ATR x
input double          InpBE_ATR         = 1.0;            // Pindah SL ke breakeven selepas untung ATR x (0=off)
input double          InpTrail_ATR      = 1.5;            // Trailing stop jarak ATR x (0=off)
input int             InpMaxSpread      = 30;             // Spread maksimum (points)
input double          InpMaxDailyLoss   = 3.0;            // Henti trade jika rugi harian > % baki (0=off)
input int             InpMaxPositions   = 1;              // Posisi maksimum serentak

input group "=== Waktu Trading (waktu server) ==="
input bool            InpUseHours       = false;          // Hadkan waktu trading
input int             InpStartHour      = 8;              // Jam mula
input int             InpEndHour        = 20;             // Jam tamat

//==================== GLOBAL ====================
CTrade   trade;
int      hFast, hSlow, hTrend, hHTF, hADX, hRSI, hATR;
datetime g_lastBar = 0;
double   g_atr     = 0.0;

struct SignalInfo
  {
   int    buyScore;
   int    sellScore;
   double confidence;   // 0-100, arah = direction
   int    direction;    // 1 buy, -1 sell, 0 neutral
   string pattern;
   string reasons;
   double forecastPrice;
   double forecastR2;
   double slope;
  };
SignalInfo g_sig;

//+------------------------------------------------------------------+
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(20);
   trade.SetTypeFillingBySymbol(_Symbol);

   hFast  = iMA(_Symbol, InpTF,  InpFastEMA,  0, MODE_EMA, PRICE_CLOSE);
   hSlow  = iMA(_Symbol, InpTF,  InpSlowEMA,  0, MODE_EMA, PRICE_CLOSE);
   hTrend = iMA(_Symbol, InpTF,  InpTrendEMA, 0, MODE_EMA, PRICE_CLOSE);
   hHTF   = iMA(_Symbol, InpHTF, InpHTF_EMA,  0, MODE_EMA, PRICE_CLOSE);
   hADX   = iADX(_Symbol, InpTF, InpADXPeriod);
   hRSI   = iRSI(_Symbol, InpTF, InpRSIPeriod, PRICE_CLOSE);
   hATR   = iATR(_Symbol, InpTF, InpATRPeriod);

   if(hFast==INVALID_HANDLE || hSlow==INVALID_HANDLE || hTrend==INVALID_HANDLE ||
      hHTF==INVALID_HANDLE || hADX==INVALID_HANDLE || hRSI==INVALID_HANDLE || hATR==INVALID_HANDLE)
     {
      Print("Gagal mencipta indikator. Kod ralat: ", GetLastError());
      return(INIT_FAILED);
     }
   if(InpFastEMA >= InpSlowEMA)
     {
      Print("EMA laju mesti lebih kecil daripada EMA perlahan.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   ZeroMemory(g_sig);
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   IndicatorRelease(hFast);  IndicatorRelease(hSlow); IndicatorRelease(hTrend);
   IndicatorRelease(hHTF);   IndicatorRelease(hADX);  IndicatorRelease(hRSI);
   IndicatorRelease(hATR);
   ObjectDelete(0, "AI_Forecast_Line");
   ObjectDelete(0, "AI_Forecast_Label");
   Comment("");
  }

//+------------------------------------------------------------------+
double GetBuf(int handle, int buffer, int shift)
  {
   double v[];
   ArraySetAsSeries(v, true);
   if(CopyBuffer(handle, buffer, shift, 1, v) != 1) return(EMPTY_VALUE);
   return(v[0]);
  }

//==================== ANALISIS CANDLE ====================
double Body(const MqlRates &r)      { return MathAbs(r.close - r.open); }
double Range(const MqlRates &r)     { return r.high - r.low; }
double UpWick(const MqlRates &r)    { return r.high - MathMax(r.open, r.close); }
double LowWick(const MqlRates &r)   { return MathMin(r.open, r.close) - r.low; }
bool   IsBull(const MqlRates &r)    { return r.close > r.open; }
bool   IsBear(const MqlRates &r)    { return r.close < r.open; }

// Pulangkan skor corak candle (+ = bullish, - = bearish) dan nama corak
int CandlePatternScore(const MqlRates &r[], double atr, string &name)
  {
   name = "";
   int score = 0;
   MqlRates c1 = r[1], c2 = r[2], c3 = r[3];

   // Bullish / Bearish Engulfing
   if(IsBear(c2) && IsBull(c1) && c1.close >= c2.open && c1.open <= c2.close && Body(c1) > Body(c2))
     { score += 2; name += "Bullish Engulfing "; }
   if(IsBull(c2) && IsBear(c1) && c1.close <= c2.open && c1.open >= c2.close && Body(c1) > Body(c2))
     { score -= 2; name += "Bearish Engulfing "; }

   // Hammer / Shooting Star (pin bar)
   if(Range(c1) > 0 && Body(c1) > 0)
     {
      if(LowWick(c1) >= 2.0*Body(c1) && UpWick(c1) <= 0.3*Range(c1))
        { score += 2; name += "Hammer/PinBar Bull "; }
      if(UpWick(c1) >= 2.0*Body(c1) && LowWick(c1) <= 0.3*Range(c1))
        { score -= 2; name += "Shooting Star "; }
     }

   // Morning Star / Evening Star
   if(IsBear(c3) && Body(c3) > 0.5*atr && Body(c2) < 0.3*Body(c3) &&
      IsBull(c1) && c1.close > (c3.open + c3.close)/2.0)
     { score += 2; name += "Morning Star "; }
   if(IsBull(c3) && Body(c3) > 0.5*atr && Body(c2) < 0.3*Body(c3) &&
      IsBear(c1) && c1.close < (c3.open + c3.close)/2.0)
     { score -= 2; name += "Evening Star "; }

   // Marubozu (candle momentum kuat)
   if(Range(c1) > 0 && Body(c1) >= 0.8*Range(c1) && Body(c1) >= 0.6*atr)
     {
      if(IsBull(c1)) { score += 1; name += "Bull Marubozu "; }
      else           { score -= 1; name += "Bear Marubozu "; }
     }

   // Three White Soldiers / Three Black Crows
   if(IsBull(c1) && IsBull(c2) && IsBull(c3) && c1.close > c2.close && c2.close > c3.close)
     { score += 1; name += "3 White Soldiers "; }
   if(IsBear(c1) && IsBear(c2) && IsBear(c3) && c1.close < c2.close && c2.close < c3.close)
     { score -= 1; name += "3 Black Crows "; }

   // Doji (ketidakpastian) -> kurangkan kekuatan
   if(Range(c1) > 0 && Body(c1) <= 0.1*Range(c1))
     { name += "Doji "; score = (int)(score/2); }

   if(name == "") name = "Tiada corak";
   return(score);
  }

//==================== ANGGARAN (REGRESI LINEAR) ====================
// Muat garis regresi ke harga tutup, unjurkan K bar ke depan, kira R^2
bool LinearForecast(const MqlRates &r[], int n, int k, double &forecast, double &r2, double &slope)
  {
   if(ArraySize(r) < n + 1) return(false);
   double sx=0, sy=0, sxy=0, sxx=0;
   for(int i=0; i<n; i++)
     {
      double x = i;                 // 0 = bar paling lama
      double y = r[n - i].close;    // r[n]..r[1] (bar tertutup)
      sx += x; sy += y; sxy += x*y; sxx += x*x;
     }
   double den = n*sxx - sx*sx;
   if(den == 0) return(false);
   slope = (n*sxy - sx*sy)/den;
   double a = (sy - slope*sx)/n;
   forecast = a + slope*(n - 1 + k);

   double mean = sy/n, ssTot=0, ssRes=0;
   for(int i=0; i<n; i++)
     {
      double y = r[n - i].close;
      double f = a + slope*i;
      ssTot += (y-mean)*(y-mean);
      ssRes += (y-f)*(y-f);
     }
   r2 = (ssTot > 0) ? 1.0 - ssRes/ssTot : 0.0;
   return(true);
  }

//==================== ENJIN KEPUTUSAN ====================
bool Analyse(SignalInfo &s)
  {
   ZeroMemory(s);
   int need = MathMax(InpRegBars + 2, 10);
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, InpTF, 0, need, r) < need) return(false);

   double fast  = GetBuf(hFast, 0, 1);
   double slow  = GetBuf(hSlow, 0, 1);
   double trend = GetBuf(hTrend,0, 1);
   double htf   = GetBuf(hHTF,  0, 1);
   double adx   = GetBuf(hADX,  0, 1);
   double pdi   = GetBuf(hADX,  1, 1);
   double mdi   = GetBuf(hADX,  2, 1);
   double rsi   = GetBuf(hRSI,  0, 1);
   double atr   = GetBuf(hATR,  0, 1);
   if(fast==EMPTY_VALUE || slow==EMPTY_VALUE || trend==EMPTY_VALUE || htf==EMPTY_VALUE ||
      adx==EMPTY_VALUE || rsi==EMPTY_VALUE || atr==EMPTY_VALUE || atr<=0) return(false);
   g_atr = atr;

   double close1 = r[1].close;
   double htfClose = iClose(_Symbol, InpHTF, 1);
   string why = "";

   // 1) Trend EMA timeframe isyarat (2 mata)
   if(fast > slow) { s.buyScore += 2;  why += "EMA20>EMA50 | "; }
   else            { s.sellScore += 2; why += "EMA20<EMA50 | "; }

   // 2) Trend utama EMA200 (1 mata)
   if(close1 > trend) { s.buyScore += 1;  why += "Atas EMA200 | "; }
   else               { s.sellScore += 1; why += "Bawah EMA200 | "; }

   // 3) Trend timeframe besar (2 mata)
   if(htfClose > htf) { s.buyScore += 2;  why += "HTF naik | "; }
   else               { s.sellScore += 2; why += "HTF turun | "; }

   // 4) Kekuatan trend ADX (1 mata)
   if(adx >= InpADXMin)
     {
      if(pdi > mdi) { s.buyScore += 1;  why += "ADX kuat +DI | "; }
      else          { s.sellScore += 1; why += "ADX kuat -DI | "; }
     }
   else why += "ADX lemah | ";

   // 5) Momentum RSI (1 mata, penalti jika terlebih beli/jual)
   if(rsi > 50 && rsi < 70) { s.buyScore += 1;  why += "RSI bull | "; }
   if(rsi < 50 && rsi > 30) { s.sellScore += 1; why += "RSI bear | "; }
   if(rsi >= 75) { s.buyScore  -= 1; why += "RSI overbought | "; }
   if(rsi <= 25) { s.sellScore -= 1; why += "RSI oversold | "; }

   // 6) Corak candle (sehingga +/- 3 mata)
   string pname;
   int cs = CandlePatternScore(r, atr, pname);
   cs = MathMax(-3, MathMin(3, cs));
   if(cs > 0) s.buyScore  += cs;
   if(cs < 0) s.sellScore += -cs;
   s.pattern = pname;

   // 7) Anggaran regresi linear (1 mata jika trend harga jelas)
   double fc=0, r2=0, slope=0;
   if(LinearForecast(r, InpRegBars, InpForecastBars, fc, r2, slope))
     {
      s.forecastPrice = fc; s.forecastR2 = r2; s.slope = slope;
      if(r2 >= 0.5)
        {
         if(slope > 0) { s.buyScore += 1;  why += "Regresi naik | "; }
         else          { s.sellScore += 1; why += "Regresi turun | "; }
        }
     }

   // Skor maksimum teori sebelah = 2+1+2+1+1+3+1 = 11
   const double maxScore = 11.0;
   int net = s.buyScore - s.sellScore;
   s.direction  = (net > 0) ? 1 : (net < 0 ? -1 : 0);
   s.confidence = 50.0 + 50.0 * MathMin(1.0, MathAbs(net)/maxScore);
   s.reasons = why;
   return(true);
  }

//==================== PENGURUSAN RISIKO ====================
double NormalizeLot(double lot)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0) step = 0.01;
   lot = MathFloor(lot/step)*step;
   lot = MathMax(minL, MathMin(maxL, lot));
   int d = (int)MathCeil(-MathLog10(step));
   if(d < 0) d = 0;
   return(NormalizeDouble(lot, d));
  }

double CalcLot(double slDist)
  {
   if(InpFixedLot > 0) return(NormalizeLot(InpFixedLot));
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickVal <= 0 || tickSize <= 0 || slDist <= 0) return(NormalizeLot(0));
   double riskMoney  = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
   double lossPerLot = slDist / tickSize * tickVal;
   return(NormalizeLot(riskMoney / lossPerLot));
  }

int CountMyPositions(int &buys, int &sells)
  {
   buys = 0; sells = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) buys++; else sells++;
     }
   return(buys + sells);
  }

double TodayProfit()
  {
   datetime dayStart = iTime(_Symbol, PERIOD_D1, 0);
   double p = 0;
   if(HistorySelect(dayStart, TimeCurrent()))
     {
      for(int i = HistoryDealsTotal()-1; i >= 0; i--)
        {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0) continue;
         if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
         if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
         p += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
              + HistoryDealGetDouble(d, DEAL_COMMISSION);
        }
     }
   for(int i = PositionsTotal()-1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      p += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return(p);
  }

void WinStats(int &wins, int &losses, double &net)
  {
   wins = 0; losses = 0; net = 0;
   if(!HistorySelect(0, TimeCurrent())) return;
   for(int i = HistoryDealsTotal()-1; i >= 0; i--)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
      double p = HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
                 + HistoryDealGetDouble(d, DEAL_COMMISSION);
      net += p;
      if(p >= 0) wins++; else losses++;
     }
  }

bool TradingAllowed(string &why)
  {
   if(!InpAutoTrade) { why = "Auto trade OFF"; return(false); }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
     { why = "Algo Trading tidak dibenarkan di terminal"; return(false); }
   long spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpread) { why = "Spread tinggi (" + (string)spread + ")"; return(false); }
   if(InpUseHours)
     {
      MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
      bool inHours = (InpStartHour <= InpEndHour) ? (dt.hour >= InpStartHour && dt.hour < InpEndHour)
                                                 : (dt.hour >= InpStartHour || dt.hour < InpEndHour);
      if(!inHours) { why = "Luar waktu trading"; return(false); }
     }
   if(InpMaxDailyLoss > 0)
     {
      double limit = -AccountInfoDouble(ACCOUNT_BALANCE) * InpMaxDailyLoss / 100.0;
      if(TodayProfit() <= limit) { why = "Had rugi harian dicapai"; return(false); }
     }
   why = "OK";
   return(true);
  }

//==================== EKSEKUSI ====================
void OpenTrade(int dir)
  {
   double atr = g_atr;
   if(atr <= 0) return;
   double point    = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits   = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double minStop  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   double slDist   = MathMax(atr * InpSL_ATR, minStop + 2*point);
   double tpDist   = MathMax(atr * InpTP_ATR, minStop + 2*point);
   double lot      = CalcLot(slDist);

   if(dir > 0)
     {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double sl  = NormalizeDouble(ask - slDist, digits);
      double tp  = NormalizeDouble(ask + tpDist, digits);
      if(!trade.Buy(lot, _Symbol, ask, sl, tp, InpComment))
         Print("BUY gagal: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
      else
         PrintFormat("BUY %.2f lot @ %s | SL %s TP %s | Keyakinan %.1f%% | %s",
                     lot, DoubleToString(ask,digits), DoubleToString(sl,digits),
                     DoubleToString(tp,digits), g_sig.confidence, g_sig.pattern);
     }
   else
     {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double sl  = NormalizeDouble(bid + slDist, digits);
      double tp  = NormalizeDouble(bid - tpDist, digits);
      if(!trade.Sell(lot, _Symbol, bid, sl, tp, InpComment))
         Print("SELL gagal: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
      else
         PrintFormat("SELL %.2f lot @ %s | SL %s TP %s | Keyakinan %.1f%% | %s",
                     lot, DoubleToString(bid,digits), DoubleToString(sl,digits),
                     DoubleToString(tp,digits), g_sig.confidence, g_sig.pattern);
     }
  }

void CloseDirection(long posType)
  {
   for(int i = PositionsTotal()-1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetInteger(POSITION_TYPE) == posType)
         trade.PositionClose(t);
     }
  }

void ManagePositions()
  {
   if(g_atr <= 0) return;
   double point  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double minStop= SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;

   for(int i = PositionsTotal()-1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long   type  = PositionGetInteger(POSITION_TYPE);
      double open  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      double newSL = sl;

      if(type == POSITION_TYPE_BUY)
        {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         if(InpBE_ATR > 0 && bid - open >= g_atr*InpBE_ATR && (sl < open || sl == 0))
            newSL = open + 2*point;
         if(InpTrail_ATR > 0)
           {
            double tr = bid - g_atr*InpTrail_ATR;
            if(tr > open && tr > newSL) newSL = tr;
           }
         newSL = NormalizeDouble(newSL, digits);
         if(newSL > sl + point && bid - newSL > minStop)
            trade.PositionModify(t, newSL, tp);
        }
      else
        {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if(InpBE_ATR > 0 && open - ask >= g_atr*InpBE_ATR && (sl > open || sl == 0))
            newSL = open - 2*point;
         if(InpTrail_ATR > 0)
           {
            double tr = ask + g_atr*InpTrail_ATR;
            if(tr < open && (tr < newSL || newSL == 0)) newSL = tr;
           }
         newSL = NormalizeDouble(newSL, digits);
         if((sl == 0 || newSL < sl - point) && newSL - ask > minStop)
            trade.PositionModify(t, newSL, tp);
        }
     }
  }

//==================== PAPARAN ====================
void DrawForecast()
  {
   if(!InpDrawForecast || g_sig.forecastPrice <= 0) return;
   datetime t1 = iTime(_Symbol, InpTF, 1);
   double   p1 = iClose(_Symbol, InpTF, 1);
   datetime t2 = t1 + (datetime)((InpForecastBars + 1) * PeriodSeconds(InpTF));
   string n = "AI_Forecast_Line";
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_TREND, 0, t1, p1, t2, g_sig.forecastPrice);
   ObjectMove(0, n, 0, t1, p1);
   ObjectMove(0, n, 1, t2, g_sig.forecastPrice);
   ObjectSetInteger(0, n, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, n, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, n, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, n, OBJPROP_COLOR, g_sig.forecastPrice >= p1 ? clrLime : clrRed);

   string l = "AI_Forecast_Label";
   if(ObjectFind(0, l) < 0) ObjectCreate(0, l, OBJ_TEXT, 0, t2, g_sig.forecastPrice);
   ObjectMove(0, l, 0, t2, g_sig.forecastPrice);
   ObjectSetString(0, l, OBJPROP_TEXT, StringFormat(" Anggaran %s (R2 %.2f)",
                   DoubleToString(g_sig.forecastPrice, _Digits), g_sig.forecastR2));
   ObjectSetInteger(0, l, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, l, OBJPROP_FONTSIZE, 9);
  }

void ShowDashboard(string status)
  {
   int b, s; CountMyPositions(b, s);
   int w, lo; double net; WinStats(w, lo, net);
   double winRate = (w + lo > 0) ? 100.0 * w / (w + lo) : 0.0;
   string dir = g_sig.direction > 0 ? "BUY (NAIK)" : (g_sig.direction < 0 ? "SELL (TURUN)" : "NEUTRAL");
   double close1 = iClose(_Symbol, InpTF, 1);
   string tgt = "-", stp = "-";
   if(g_sig.direction != 0 && g_atr > 0)
     {
      tgt = DoubleToString(close1 + g_sig.direction * g_atr * InpTP_ATR, _Digits);
      stp = DoubleToString(close1 - g_sig.direction * g_atr * InpSL_ATR, _Digits);
     }

   string txt = "";
   txt += "====== AI TREND CANDLE EA ======\n";
   txt += StringFormat("Simbol: %s  TF: %s  HTF: %s\n", _Symbol,
                       EnumToString(InpTF == PERIOD_CURRENT ? (ENUM_TIMEFRAMES)_Period : InpTF),
                       EnumToString(InpHTF));
   txt += StringFormat("Skor BUY: %d   Skor SELL: %d\n", g_sig.buyScore, g_sig.sellScore);
   txt += StringFormat("Keputusan: %s   Keyakinan: %.1f%%\n", dir, g_sig.confidence);
   txt += "Corak candle: " + g_sig.pattern + "\n";
   txt += "Sebab: " + g_sig.reasons + "\n";
   txt += "------ ANGGARAN ------\n";
   txt += StringFormat("Harga dalam %d bar: %s  (kebolehpercayaan R2 = %.2f)\n",
                       InpForecastBars, DoubleToString(g_sig.forecastPrice, _Digits), g_sig.forecastR2);
   txt += StringFormat("Julat dijangka 1 bar (ATR): %s\n", DoubleToString(g_atr, _Digits));
   txt += "Sasaran (TP) anggaran: " + tgt + "   SL anggaran: " + stp + "\n";
   txt += "------ AKAUN ------\n";
   txt += StringFormat("Posisi: %d BUY / %d SELL   Untung hari ini: %.2f\n", b, s, TodayProfit());
   txt += StringFormat("Sejarah EA: %d menang / %d kalah (%.1f%%)  Bersih: %.2f\n", w, lo, winRate, net);
   txt += "Status: " + status + "\n";
   Comment(txt);
  }

//==================== TICK UTAMA ====================
void OnTick()
  {
   // Urus SL breakeven / trailing setiap tick
   ManagePositions();

   // Analisis & keputusan hanya pada bar baru (candle tertutup)
   datetime cur = iTime(_Symbol, InpTF, 0);
   bool newBar = (cur != g_lastBar);
   string status = "Menunggu candle baharu";

   if(newBar)
     {
      if(!Analyse(g_sig)) { ShowDashboard("Data indikator belum sedia"); return; }
      g_lastBar = cur;
      DrawForecast();

      string why;
      bool allowed = TradingAllowed(why);
      status = why;

      int buys, sells;
      int total = CountMyPositions(buys, sells);
      int net   = g_sig.buyScore - g_sig.sellScore;
      bool strong = MathAbs(net) >= InpMinScore && g_sig.confidence >= InpMinConfidence;

      // Tutup posisi jika isyarat berlawanan kuat
      if(InpCloseOnOpposite && strong)
        {
         if(g_sig.direction > 0 && sells > 0) CloseDirection(POSITION_TYPE_SELL);
         if(g_sig.direction < 0 && buys  > 0) CloseDirection(POSITION_TYPE_BUY);
         total = CountMyPositions(buys, sells);
        }

      if(allowed && strong && total < InpMaxPositions)
        {
         if(g_sig.direction > 0 && buys == 0)  { OpenTrade(1);  status = "BUY dibuka"; }
         if(g_sig.direction < 0 && sells == 0) { OpenTrade(-1); status = "SELL dibuka"; }
        }
      else if(allowed && !strong)
         status = "Isyarat belum cukup kuat - tiada trade";
     }
   ShowDashboard(status);
  }
//+------------------------------------------------------------------+
