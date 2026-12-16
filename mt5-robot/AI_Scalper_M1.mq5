//+------------------------------------------------------------------+
//|                                              AI_Scalper_M1.mq5   |
//|  Robot scalping agresif M1 khas GOLD (XAUUSD)                     |
//|  Untung setiap trade: $1 - $5 (ikut volatiliti ATR)               |
//|  AMARAN: Trading berisiko tinggi. Uji di akaun DEMO dahulu.      |
//+------------------------------------------------------------------+
#property copyright "AI Scalper M1"
#property version   "3.30"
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

input group "=== Modal Kecil (aktif automatik) ==="
input bool   InpSmallAcctAuto        = true;   // Aktifkan perlindungan modal kecil secara automatik
input double InpSmallAcctLimit       = 100.0;  // Modal kecil = baki di bawah nilai ini ($)
input double InpSmallRiskPct         = 20.0;   // Rugi maks setiap trade (% baki) - $10 => $2
input double InpSmallDailyLossPct    = 30.0;   // Had rugi harian (% baki) - $10 => $3
input double InpMinEquityStop        = 3.0;    // Berhenti buka trade jika ekuiti di bawah ($)
input bool   InpSmallSelective       = true;   // Modal kecil: hanya ambil signal berkualiti (seperti mod Normal)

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
input int    InpMinPatternWeight     = 1;      // [Custom] Kekuatan corak candle minimum (0 = tidak wajib)

input group "=== Corak Candle ==="
input bool   InpBlockOpposite        = true;   // Batal entry jika ada corak kuat arah bertentangan
input bool   InpShowPatterns         = true;   // Papar nama corak candle pada carta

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
string   gBlock          = "Menunggu candle M1 pertama ditutup";   // sebab terkini tiada trade
string   gBlockKey       = "";

//+------------------------------------------------------------------+
//| Rekod sebab tiada trade (panel + log bila sebab bertukar)         |
//+------------------------------------------------------------------+
void SetBlock(string key, string detail = "")
{
   gBlock = key + (detail == "" ? "" : " " + detail);
   if(key != gBlockKey)
   {
      gBlockKey = key;
      if(key != "") Print("Status: ", gBlock);
   }
}

// Tetapan berkesan (ditentukan oleh mod)
int      gMinScore    = 5;
int      gMaxPos      = 3;
int      gCooldown    = 1;
double   gRsiBuyMax   = 75.0;
double   gRsiSellMin  = 25.0;
string   gModeName    = "";
int      gMinPatW     = 1;

//=== PENGESAN CORAK CANDLE ==========================================
// Indeks siri: [1] = candle terakhir yang tutup, [2] = sebelumnya, dst.
#define PAT_BARS 16
double gO[PAT_BARS], gH[PAT_BARS], gL[PAT_BARS], gC[PAT_BARS];
double gAvgBody = 0, gAtr = 0;
int    gBullW = 0, gBearW = 0;
string gBullNames = "", gBearNames = "", gNeutral = "";

double Body(int i)    { return MathAbs(gC[i] - gO[i]); }
double Rng(int i)     { return gH[i] - gL[i]; }
double UpW(int i)     { return gH[i] - MathMax(gO[i], gC[i]); }
double LoW(int i)     { return MathMin(gO[i], gC[i]) - gL[i]; }
double Mid(int i)     { return (gO[i] + gC[i]) / 2.0; }
bool   IsBull(int i)  { return gC[i] > gO[i]; }
bool   IsBear(int i)  { return gC[i] < gO[i]; }
bool   IsLong(int i)  { return Body(i) >= MathMax(1.2 * gAvgBody, 0.4 * gAtr); }
bool   IsSmall(int i) { return Body(i) <= 0.6 * gAvgBody; }
bool   IsDoji(int i)  { return Rng(i) > 0 && Body(i) <= 0.1 * Rng(i); }
bool   PriorDown(int s) { return gC[s] < gC[s + 3]; } // harga turun sebelum corak
bool   PriorUp(int s)   { return gC[s] > gC[s + 3]; } // harga naik sebelum corak
bool   BodyInside(int inner, int outer)
{
   return MathMax(gO[inner], gC[inner]) <= MathMax(gO[outer], gC[outer]) &&
          MathMin(gO[inner], gC[inner]) >= MathMin(gO[outer], gC[outer]);
}

void AddBull(string name, int w) { gBullW += w; gBullNames += (gBullNames == "" ? "" : ", ") + name; }
void AddBear(string name, int w) { gBearW += w; gBearNames += (gBearNames == "" ? "" : ", ") + name; }

//+------------------------------------------------------------------+
//| Kesan semua corak candle utama (1, 2, 3 dan 5 candle)             |
//| Kekuatan: 1 = lemah, 2 = sederhana, 3 = kuat                      |
//+------------------------------------------------------------------+
void DetectPatterns()
{
   gBullW = 0; gBearW = 0; gBullNames = ""; gBearNames = ""; gNeutral = "";
   double r1 = Rng(1), b1 = Body(1);
   if(r1 <= 0 || gAtr <= 0) return;

   //--- 1 CANDLE (abaikan candle terlalu kecil)
   if(r1 >= 0.3 * gAtr)
   {
      if(IsDoji(1))
      {
         if(LoW(1) >= 0.6 * r1 && UpW(1) <= 0.1 * r1 && PriorDown(2))      AddBull("Dragonfly Doji", 1);
         else if(UpW(1) >= 0.6 * r1 && LoW(1) <= 0.1 * r1 && PriorUp(2))   AddBear("Gravestone Doji", 1);
         else gNeutral = (LoW(1) >= 0.3 * r1 && UpW(1) >= 0.3 * r1) ? "Long-legged Doji" : "Doji";
      }
      else
      {
         bool lowerPin = LoW(1) >= 2.0 * b1 && UpW(1) <= 0.15 * r1;
         bool upperPin = UpW(1) >= 2.0 * b1 && LoW(1) <= 0.15 * r1;
         if(lowerPin && PriorDown(2))      AddBull("Hammer", 2);
         else if(lowerPin && PriorUp(2))   AddBear("Hanging Man", 1);
         if(upperPin && PriorUp(2))        AddBear("Shooting Star", 2);
         else if(upperPin && PriorDown(2)) AddBull("Inverted Hammer", 1);

         if(b1 >= 0.9 * r1 && IsLong(1))
         {
            if(IsBull(1)) AddBull("Bullish Marubozu", 2); else AddBear("Bearish Marubozu", 2);
         }
         else if(b1 >= 0.6 * r1 && b1 >= 0.5 * gAtr)
         {
            if(IsBull(1)) AddBull("Bull Momentum", 1); else AddBear("Bear Momentum", 1);
         }
         else if(b1 <= 0.3 * r1 && UpW(1) >= 0.3 * r1 && LoW(1) >= 0.3 * r1)
            gNeutral = "Spinning Top";
      }
   }

   //--- 2 CANDLE
   if(IsBear(2) && IsBull(1) && gC[1] >= gO[2] && gO[1] <= gC[2] && b1 > Body(2))
      AddBull("Bullish Engulfing", PriorDown(3) ? 3 : 2);
   if(IsBull(2) && IsBear(1) && gC[1] <= gO[2] && gO[1] >= gC[2] && b1 > Body(2))
      AddBear("Bearish Engulfing", PriorUp(3) ? 3 : 2);

   if(IsBear(2) && IsLong(2) && IsBull(1) && gO[1] <= gC[2] && gC[1] > Mid(2) && gC[1] < gO[2] && PriorDown(3))
      AddBull("Piercing Line", 2);
   if(IsBull(2) && IsLong(2) && IsBear(1) && gO[1] >= gC[2] && gC[1] < Mid(2) && gC[1] > gO[2] && PriorUp(3))
      AddBear("Dark Cloud Cover", 2);

   bool harami = BodyInside(1, 2) && b1 <= 0.5 * Body(2);
   if(IsBear(2) && IsLong(2) && harami && PriorDown(3))
   {
      if(IsDoji(1)) AddBull("Bullish Harami Cross", 2);
      else if(IsBull(1)) AddBull("Bullish Harami", 1);
   }
   if(IsBull(2) && IsLong(2) && harami && PriorUp(3))
   {
      if(IsDoji(1)) AddBear("Bearish Harami Cross", 2);
      else if(IsBear(1)) AddBear("Bearish Harami", 1);
   }

   double tol = 0.05 * gAtr;
   if(IsBear(2) && IsBull(1) && MathAbs(gL[1] - gL[2]) <= tol && PriorDown(3)) AddBull("Tweezer Bottom", 2);
   if(IsBull(2) && IsBear(1) && MathAbs(gH[1] - gH[2]) <= tol && PriorUp(3))   AddBear("Tweezer Top", 2);

   if(IsBear(2) && IsBull(1) && IsLong(1) && gO[1] > gO[2]) AddBull("Bullish Kicker", 3);
   if(IsBull(2) && IsBear(1) && IsLong(1) && gO[1] < gO[2]) AddBear("Bearish Kicker", 3);

   //--- 3 CANDLE
   bool star2 = IsSmall(2) || IsDoji(2);
   if(IsBear(3) && IsLong(3) && star2 && IsBull(1) && gC[1] > Mid(3) && PriorDown(4))
      AddBull(IsDoji(2) ? "Morning Doji Star" : "Morning Star", 3);
   if(IsBull(3) && IsLong(3) && star2 && IsBear(1) && gC[1] < Mid(3) && PriorUp(4))
      AddBear(IsDoji(2) ? "Evening Doji Star" : "Evening Star", 3);

   bool soldiers = true, crows = true;
   for(int i = 1; i <= 3; i++)
   {
      bool solid = Body(i) >= 0.5 * gAvgBody && Body(i) >= 0.5 * Rng(i); // badan candle mesti dominan
      if(!(IsBull(i) && solid && UpW(i) <= 0.35 * Body(i))) soldiers = false;
      if(!(IsBear(i) && solid && LoW(i) <= 0.35 * Body(i))) crows = false;
   }
   if(soldiers && gC[1] > gC[2] && gC[2] > gC[3] && gO[1] >= gO[2] && gO[2] >= gO[3])
      AddBull("Three White Soldiers", 3);
   if(crows && gC[1] < gC[2] && gC[2] < gC[3] && gO[1] <= gO[2] && gO[2] <= gO[3])
      AddBear("Three Black Crows", 3);

   bool inside32 = BodyInside(2, 3) && Body(2) <= 0.6 * Body(3);
   if(IsBear(3) && IsLong(3) && IsBull(2) && inside32 && IsBull(1) && gC[1] > gO[3]) AddBull("Three Inside Up", 3);
   if(IsBull(3) && IsLong(3) && IsBear(2) && inside32 && IsBear(1) && gC[1] < gO[3]) AddBear("Three Inside Down", 3);

   if(IsBear(3) && IsBull(2) && gC[2] >= gO[3] && gO[2] <= gC[3] && Body(2) > Body(3) && IsBull(1) && gC[1] > gC[2])
      AddBull("Three Outside Up", 3);
   if(IsBull(3) && IsBear(2) && gC[2] <= gO[3] && gO[2] >= gC[3] && Body(2) > Body(3) && IsBear(1) && gC[1] < gC[2])
      AddBear("Three Outside Down", 3);

   //--- 5 CANDLE
   bool contained = true;
   for(int i = 2; i <= 4; i++)
      if(!(gH[i] <= gH[5] && gL[i] >= gL[5] && IsSmall(i))) contained = false;
   if(contained && IsBull(5) && IsLong(5) && IsBull(1) && IsLong(1) && gC[1] > gC[5]) AddBull("Rising Three Methods", 3);
   if(contained && IsBear(5) && IsLong(5) && IsBear(1) && IsLong(1) && gC[1] < gC[5]) AddBear("Falling Three Methods", 3);
}

//+------------------------------------------------------------------+
void DrawPatternLabel(datetime t)
{
   if(!InpShowPatterns) return;
   // Buang label lama (300 bar lalu) supaya carta tidak penuh objek
   datetime old = iTime(_Symbol, InpTF, 300);
   if(old > 0) ObjectDelete(0, "AIS_" + IntegerToString((long)old));
   if(gBullW == 0 && gBearW == 0) return;

   bool   bull  = gBullW >= gBearW;
   string text  = bull ? gBullNames : gBearNames;
   string name  = "AIS_" + IntegerToString((long)t);
   double price = bull ? gL[1] - 0.3 * gAtr : gH[1] + 0.3 * gAtr;
   ObjectDelete(0, name);
   if(ObjectCreate(0, name, OBJ_TEXT, 0, t, price))
   {
      ObjectSetString(0, name, OBJPROP_TEXT, (bull ? "BUY: " : "SELL: ") + text);
      ObjectSetInteger(0, name, OBJPROP_COLOR, bull ? clrLime : clrRed);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, bull ? ANCHOR_UPPER : ANCHOR_LOWER);
      ObjectSetDouble(0, name, OBJPROP_ANGLE, 90.0);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   }
}

//+------------------------------------------------------------------+
void ApplyMode()
{
   switch(InpMode)
   {
      case MOD_NORMAL:
         gMinScore = 6; gMaxPos = 2; gCooldown = 3; gRsiBuyMax = 70; gRsiSellMin = 30; gMinPatW = 2;
         gModeName = "NORMAL";
         break;
      case MOD_AGRESIF:
         gMinScore = 5; gMaxPos = 3; gCooldown = 1; gRsiBuyMax = 75; gRsiSellMin = 25; gMinPatW = 1;
         gModeName = "AGRESIF";
         break;
      case MOD_SANGAT_AGRESIF:
         gMinScore = 3; gMaxPos = 5; gCooldown = 0; gRsiBuyMax = 80; gRsiSellMin = 20; gMinPatW = 1;
         gModeName = "SANGAT AGRESIF";
         break;
      default:
         gMinScore = InpMinScore; gMaxPos = InpMaxPositions; gCooldown = InpCooldownBars;
         gRsiBuyMax = InpRsiBuyMax; gRsiSellMin = InpRsiSellMin; gMinPatW = InpMinPatternWeight;
         gModeName = "CUSTOM";
         break;
   }
}

//+------------------------------------------------------------------+
//| Perlindungan modal kecil: nilai berkesan                          |
//+------------------------------------------------------------------+
bool IsSmallAcct()
{
   return InpSmallAcctAuto && AccountInfoDouble(ACCOUNT_BALANCE) < InpSmallAcctLimit;
}
int EffMaxPos()     { return IsSmallAcct() ? 1 : gMaxPos; }
int EffMinScore()   { return (IsSmallAcct() && InpSmallSelective) ? (int)MathMax(gMinScore, 6) : gMinScore; }
int EffMinPatW()    { return (IsSmallAcct() && InpSmallSelective) ? (int)MathMax(gMinPatW, 2) : gMinPatW; }
double EffMaxLoss()
{
   double m = InpMaxLossMoney;
   if(IsSmallAcct())
   {
      double cap = AccountInfoDouble(ACCOUNT_BALANCE) * InpSmallRiskPct / 100.0;
      m = (m > 0) ? MathMin(m, cap) : cap;
   }
   return m;
}
double EffDailyLossPct() { return IsSmallAcct() ? InpSmallDailyLossPct : InpMaxDailyLossPct; }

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
   // Akaun NETTING hanya boleh ada satu posisi setiap simbol
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
   {
      gMaxPos = 1;
      Print("Akaun jenis NETTING dikesan: maksimum posisi ditetapkan kepada 1.");
   }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   // Amaran awal jika lot terlalu besar untuk sasaran $ yang kecil
   double mpuInit = MoneyPerPriceUnit();
   if(!InpUseRiskPercent && mpuInit > 0)
   {
      double maxMove = InpTpMaxMoney / (InpFixedLot * mpuInit);
      double spr     = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(maxMove <= spr * 1.5)
         Alert("AMARAN: lot ", DoubleToString(InpFixedLot, 2), " terlalu besar. Sasaran $", DoubleToString(InpTpMaxMoney, 2),
               " hanya = pergerakan harga ", DoubleToString(maxMove, _Digits), ", lebih kecil daripada spread. Robot tidak akan trade.");
   }

   if(IsSmallAcct())
   {
      Print("MOD MODAL KECIL aktif (baki $", DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2), "): 1 posisi sahaja, rugi maks $",
            DoubleToString(EffMaxLoss(), 2), "/trade, had rugi harian ", DoubleToString(InpSmallDailyLossPct, 0),
            "%, berhenti jika ekuiti < $", DoubleToString(InpMinEquityStop, 2));
      // Semak margin sebenar untuk lot minimum
      double mNeed = 0, minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
      double eqNow = AccountInfoDouble(ACCOUNT_EQUITY);
      if(OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, minLot, SymbolInfoDouble(_Symbol, SYMBOL_ASK), mNeed))
      {
         Print("Margin untuk lot ", DoubleToString(minLot, 2), " = $", DoubleToString(mNeed, 2),
               " (leverage 1:", AccountInfoInteger(ACCOUNT_LEVERAGE), ")");
         if(mNeed > eqNow * 0.5)
            Alert("AMARAN: margin lot minimum $", DoubleToString(mNeed, 2), " melebihi separuh modal $", DoubleToString(eqNow, 2),
                  ". Selepas sedikit kerugian robot tidak dapat buka trade. Guna leverage lebih tinggi (1:1000 atau lebih) atau akaun cent.");
      }
   }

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
   ObjectsDeleteAll(0, "AIS_");
   Comment("");
}

//+------------------------------------------------------------------+
void OnTick()
{
   CheckDay();
   ManagePositions();
   ShowStatus();

   if(dailyStopped) { SetBlock("Had rugi/untung harian dicapai - sambung esok"); return; }
   string why = WhyNotAllowed();
   if(why != "")    { SetBlock(why); return; }
   if(LowEquity())  { SetBlock("Ekuiti bawah $" + DoubleToString(InpMinEquityStop, 2) + " - robot berhenti buka trade"); return; }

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

   if(signal == 0)
   {
      SetBlock("Tiada signal cukup kuat", "(skor BUY " + IntegerToString(lastBuyScore) + " / SELL " + IntegerToString(lastSellScore) +
               ", perlu " + IntegerToString(EffMinScore()) + " + corak candle) - ini normal, robot menunggu");
      return;
   }
   if(!SpreadOk())
   {
      SetBlock("Spread terlalu besar", "(" + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits) +
               " > had " + DoubleToString(InpMaxSpreadPrice, 2) + ") - naikkan InpMaxSpreadPrice jika spread broker memang besar");
      return;
   }
   if(!TimeOk())                         { SetBlock("Di luar waktu dagangan (penapis masa)"); return; }
   if(CountPositions(-1) >= EffMaxPos()) { SetBlock("Maksimum posisi sudah dibuka", "(" + IntegerToString(EffMaxPos()) + ")"); return; }
   if(barsSinceTrade < gCooldown)        { SetBlock("Menunggu cooldown selepas trade terakhir"); return; }

   if(OpenTrade(signal, atr))
   {
      barsSinceTrade = 0;
      SetBlock("", "");
      gBlock = "Trade terakhir dibuka pada " + TimeToString(TimeCurrent(), TIME_MINUTES);
   }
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

   if(CopyRates(_Symbol, InpTF, 0, PAT_BARS, r) < PAT_BARS) return 0;
   if(CopyBuffer(hEmaFast, 0, 0, 4, ef) < 4)        return 0;
   if(CopyBuffer(hEmaSlow, 0, 0, 4, es) < 4)        return 0;
   if(CopyBuffer(hEmaTrend, 0, 0, 4, et) < 4)       return 0;
   if(CopyBuffer(hRsi, 0, 0, 3, rsi) < 3)           return 0;
   if(CopyBuffer(hAtr, 0, 0, 3, atrb) < 3)          return 0;
   if(CopyBuffer(hHtfEma, 0, 0, 3, htf) < 3)        return 0;

   double htfClose = iClose(_Symbol, InpHTF, 1);
   atr = atrb[1];
   if(atr <= 0 || htfClose <= 0) return 0;

   // Salin data candle untuk pengesan corak
   for(int i = 0; i < PAT_BARS; i++)
   {
      gO[i] = r[i].open; gH[i] = r[i].high; gL[i] = r[i].low; gC[i] = r[i].close;
   }
   gAtr = atr;
   gAvgBody = 0;
   for(int i = 1; i <= 10; i++) gAvgBody += Body(i);
   gAvgBody /= 10.0;
   if(Rng(1) <= 0) return 0;

   DetectPatterns();
   DrawPatternLabel(r[1].time);

   double c1 = gC[1];
   bool breakHigh = (c1 > gH[2]);
   bool breakLow  = (c1 < gL[2]);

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
   bs += (int)MathMin(gBullW, 4);             // corak candle (maks 4 mata)
   if(breakHigh)                          bs += 1;
   if(rsi[1] > 50 && rsi[1] < gRsiBuyMax) bs += 1;

   //--- Skor SELL
   int ss = 0;
   if(trendBear)                          ss += 1;
   if(htfBear)                            ss += 1;
   if(emaBear)                            ss += 1;
   if(crossDown)                          ss += 2;
   ss += (int)MathMin(gBearW, 4);             // corak candle (maks 4 mata)
   if(breakLow)                           ss += 1;
   if(rsi[1] < 50 && rsi[1] > gRsiSellMin) ss += 1;

   lastBuyScore  = bs;
   lastSellScore = ss;
   lastPattern   = "";
   if(gBullNames != "") lastPattern += "BUY: " + gBullNames + " (" + IntegerToString(gBullW) + ") ";
   if(gBearNames != "") lastPattern += "SELL: " + gBearNames + " (" + IntegerToString(gBearW) + ") ";
   if(gNeutral   != "") lastPattern += "[" + gNeutral + " - ragu-ragu]";
   if(lastPattern == "") lastPattern = "-";

   // Syarat corak: kekuatan minimum & tiada corak kuat bertentangan
   int  minPat    = EffMinPatW();
   int  minScore  = EffMinScore();
   bool patBuyOk  = gBullW >= minPat && (minPat <= 0 || gBullW > gBearW);
   bool patSellOk = gBearW >= minPat && (minPat <= 0 || gBearW > gBullW);
   if(InpBlockOpposite && gBearW >= 2) patBuyOk  = false;
   if(InpBlockOpposite && gBullW >= 2) patSellOk = false;

   // Syarat wajib: arah EMA selari, RSI tidak ekstrem, corak candle menyokong
   if(emaBull && rsi[1] < gRsiBuyMax && patBuyOk && bs >= minScore && bs > ss)
      return 1;
   if(emaBear && rsi[1] > gRsiSellMin && patSellOk && ss >= minScore && ss > bs)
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
      SetBlock("Margin tidak cukup untuk lot minimum - tambah modal / naikkan leverage");
      static datetime lastMarginWarn = 0;
      if(TimeCurrent() - lastMarginWarn >= 3600)
      {
         lastMarginWarn = TimeCurrent();
         Print("Margin tidak cukup untuk lot minimum. Tambah modal atau guna leverage lebih tinggi.");
      }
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
   double maxLoss = EffMaxLoss();
   // Jangan biar satu trade melepasi baki had rugi harian
   double dl = EffDailyLossPct();
   if(dl > 0 && dayStartEquity > 0)
   {
      double room = dayStartEquity * dl / 100.0 - (dayStartEquity - AccountInfoDouble(ACCOUNT_EQUITY));
      if(room <= 0) { SetBlock("Tiada baki had rugi harian"); return false; }
      maxLoss = (maxLoss > 0) ? MathMin(maxLoss, room) : room;
   }
   // Jangan biar satu trade menjatuhkan ekuiti di bawah InpMinEquityStop
   if(InpMinEquityStop > 0)
   {
      double room2 = AccountInfoDouble(ACCOUNT_EQUITY) - InpMinEquityStop;
      if(room2 <= 0) { SetBlock("Ekuiti terlalu hampir had berhenti"); return false; }
      maxLoss = (maxLoss > 0) ? MathMin(maxLoss, room2) : room2;
   }
   if(maxLoss > 0 && slDist * moneyPerUnit > maxLoss)
      slDist = maxLoss / moneyPerUnit;

   // Jika broker ada jarak minimum (stops level), besarkan TP selagi untung <= had maksimum
   double spread = ask - bid;
   double needTp = MathMax(minDist, spread * 1.5);
   if(tpDist < needTp && needTp * moneyPerUnit <= InpTpMaxMoney)
   {
      tpDist      = needTp;
      targetMoney = tpDist * moneyPerUnit;
   }
   // SL BUY diukur broker dari Bid (SL SELL dari Ask), jadi jarak minimum SL = stops level + spread
   double needSl = minDist + spread;
   if(slDist < needSl && (maxLoss <= 0 || needSl * moneyPerUnit <= maxLoss))
      slDist = needSl;

   if(tpDist < needTp || slDist < needSl)
   {
      SetBlock("Trade dilangkau: lot terlalu besar / spread atau stops level broker terlalu besar untuk sasaran $");
      static datetime lastWarn = 0;
      if(TimeCurrent() - lastWarn >= 3600) // amaran sekali sejam sahaja
      {
         lastWarn = TimeCurrent();
         Print("Langkau trade: untuk lot ", DoubleToString(lot, 2), " sasaran $", DoubleToString(InpTpMaxMoney, 2),
               " hanya = pergerakan ", DoubleToString(InpTpMaxMoney / moneyPerUnit, _Digits),
               " (perlu >= ", DoubleToString(needTp, _Digits), " kerana spread/stops level). Kecilkan lot atau naikkan InpTpMaxMoney.");
      }
      return false;
   }

   // Hantar order, cuba semula hingga 3 kali jika harga berubah (requote)
   bool done = false;
   for(int attempt = 0; attempt < 3 && !done; attempt++)
   {
      MqlTick tick;
      if(!SymbolInfoTick(_Symbol, tick)) return false;
      bool ok;
      if(dir > 0)
      {
         double sl = NormalizeDouble(tick.ask - slDist, _Digits);
         double tp = NormalizeDouble(tick.ask + tpDist, _Digits);
         ok = trade.Buy(lot, _Symbol, tick.ask, sl, tp, "AI M1 BUY");
      }
      else
      {
         double sl = NormalizeDouble(tick.bid + slDist, _Digits);
         double tp = NormalizeDouble(tick.bid - tpDist, _Digits);
         ok = trade.Sell(lot, _Symbol, tick.bid, sl, tp, "AI M1 SELL");
      }
      uint rc = trade.ResultRetcode();
      if(ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED))
         done = true;
      else if(rc == TRADE_RETCODE_REQUOTE || rc == TRADE_RETCODE_PRICE_CHANGED || rc == TRADE_RETCODE_PRICE_OFF)
         Sleep(100);
      else
      {
         Print("Order gagal. Retcode: ", rc, " - ", trade.ResultRetcodeDescription());
         SetBlock("Order ditolak broker", "(" + IntegerToString(rc) + " " + trade.ResultRetcodeDescription() + ")");
         return false;
      }
   }
   if(!done)
   {
      Print("Order gagal selepas 3 cubaan (requote).");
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
         double ml = EffMaxLoss();
         if(ml > 0) riskMoney = MathMin(riskMoney, ml);
         lot = riskMoney / (slDist * mpu);
      }
   }

   lot = MathFloor(lot / step + 1e-8) * step;   // +1e-8 elak 0.03 jadi 0.02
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
   double stopLevel = (double)MathMax(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                                      SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) * _Point;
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
   int dayKey = dt.year * 1000 + dt.day_of_year;
   if(dayKey != currentDay)
   {
      currentDay   = dayKey;
      dailyStopped = false;
      // Simpan ekuiti awal hari dalam Global Variable supaya had rugi harian
      // tidak di-reset bila robot/MT5 dimulakan semula pada hari yang sama
      string gvDay = "AIS_DAY_" + IntegerToString((long)InpMagic);
      string gvEq  = "AIS_DSE_" + IntegerToString((long)InpMagic);
      if(GlobalVariableCheck(gvDay) && (int)GlobalVariableGet(gvDay) == dayKey && GlobalVariableCheck(gvEq))
         dayStartEquity = GlobalVariableGet(gvEq);
      else
      {
         dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
         GlobalVariableSet(gvDay, dayKey);
         GlobalVariableSet(gvEq, dayStartEquity);
      }
   }
   if(dayStartEquity <= 0 || dailyStopped) return;

   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double pct = (eq - dayStartEquity) / dayStartEquity * 100.0;

   double dailyLimit = EffDailyLossPct();
   if(dailyLimit > 0 && -pct >= dailyLimit)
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
//| Semak sama ada dagangan dibenarkan (butang Algo Trading, simbol)  |
//+------------------------------------------------------------------+
string WhyNotAllowed()
{
   if(!TerminalInfoInteger(TERMINAL_CONNECTED))          return "TIADA SAMBUNGAN ke server broker (semak internet / login)";
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))      return "Butang 'Algo Trading' di toolbar MT5 OFF - tekan sampai HIJAU";
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))                return "'Allow Algo Trading' tidak ditanda - klik kanan carta > Expert List / tetapan robot > tab Common";
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))        return "Akaun tidak benarkan trade (login guna INVESTOR password? guna password utama)";
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))         return "Broker TIDAK benarkan robot/EA pada akaun ini - hubungi broker";
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_FULL)
                                                         return "Pasaran gold TUTUP / simbol tidak boleh di-trade sekarang";
   return "";
}

bool TradingAllowed() { return WhyNotAllowed() == ""; }

//+------------------------------------------------------------------+
bool LowEquity()
{
   return InpMinEquityStop > 0 && AccountInfoDouble(ACCOUNT_EQUITY) < InpMinEquityStop;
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
   // Kemas kini panel paling kerap sekali sesaat (jimat CPU)
   static uint lastUpdate = 0;
   uint now = GetTickCount();
   if(now - lastUpdate < 1000 && lastUpdate != 0) return;
   lastUpdate = now;

   string st = dailyStopped ? "BERHENTI (had harian)" :
               !TradingAllowed() ? "TIDAK AKTIF" :
               LowEquity() ? "BERHENTI - ekuiti terlalu rendah" : "AKTIF";
   string small = IsSmallAcct() ? "YA (1 posisi, rugi maks $" + DoubleToString(EffMaxLoss(), 2) + "/trade)" : "tidak";
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double pct = dayStartEquity > 0 ? (eq - dayStartEquity) / dayStartEquity * 100.0 : 0;
   Comment("=== AI Scalper M1 (GOLD) ===\n",
           "Mod         : ", gModeName, "\n",
           "Status      : ", st, "\n",
           "Sebab/info  : ", gBlock, "\n",
           "Modal kecil : ", small, "\n",
           "Skor BUY    : ", lastBuyScore, "  |  Skor SELL: ", lastSellScore, "  (min ", EffMinScore(), ")\n",
           "Corak candle: ", lastPattern, "\n",
           "Posisi      : ", CountPositions(-1), " / ", EffMaxPos(), "\n",
           "Spread      : ", DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits), "\n",
           "Sasaran     : $", DoubleToString(InpTpMinMoney, 2), " - $", DoubleToString(InpTpMaxMoney, 2), " / trade\n",
           "P/L hari ini: ", DoubleToString(pct, 2), "%");
}
//+------------------------------------------------------------------+
