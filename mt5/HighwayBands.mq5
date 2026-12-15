//+------------------------------------------------------------------+
//| HighwayBands.mq5 - versi MT5 untuk indikator "Highway"           |
//+------------------------------------------------------------------+
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 12
#property indicator_plots   8

#property indicator_label1  "Zon Atas"
#property indicator_type1   DRAW_FILLING
#property indicator_color1  C'255,205,210',C'255,205,210'
#property indicator_label2  "Zon Bawah"
#property indicator_type2   DRAW_FILLING
#property indicator_color2  C'178,235,242',C'178,235,242'
#property indicator_label3  "Atas Luar"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrSeaGreen
#property indicator_width3  2
#property indicator_label4  "Atas Dalam"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrDarkSlateGray
#property indicator_width4  2
#property indicator_label5  "Bawah Dalam"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrDarkSlateGray
#property indicator_width5  2
#property indicator_label6  "Bawah Luar"
#property indicator_type6   DRAW_LINE
#property indicator_color6  clrSeaGreen
#property indicator_width6  2
#property indicator_label7  "H Extreme"
#property indicator_type7   DRAW_ARROW
#property indicator_color7  clrRed
#property indicator_width7  2
#property indicator_label8  "L Extreme"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrLimeGreen
#property indicator_width8  2

//--- input
input double InpBandwidth = 8.0;   // Kelancaran (bandwidth)
input int    InpLookback  = 60;    // Lookback kernel
input int    InpDevLen    = 100;   // Panjang ATR (lebar band)
input double InpInner     = 1.5;   // Pengganda band dalam
input double InpOuter     = 3.0;   // Pengganda band luar
input int    InpPivR      = 3;     // Bar pengesahan Extreme
input bool   InpShowText  = true;  // Tunjuk teks H/L Extreme
input bool   InpAlert     = true;  // Alert pop-up di MT5 desktop
input bool   InpPush      = true;  // Push notification ke MT5 mobile

//--- buffers
double fUpA[], fUpB[], fLoA[], fLoB[];
double upO[], upI[], loI[], loO[];
double hArr[], lArr[];
double mid[], dev[];

double w[];
double sumW;
int    lastDone = -1;
bool   armH = true, armL = true;
const string PFX = "HWY_";

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpLookback < 10 || InpDevLen < 1 || InpPivR < 1 || InpBandwidth <= 0)
      return(INIT_PARAMETERS_INCORRECT);

   SetIndexBuffer(0,  fUpA, INDICATOR_DATA);
   SetIndexBuffer(1,  fUpB, INDICATOR_DATA);
   SetIndexBuffer(2,  fLoA, INDICATOR_DATA);
   SetIndexBuffer(3,  fLoB, INDICATOR_DATA);
   SetIndexBuffer(4,  upO,  INDICATOR_DATA);
   SetIndexBuffer(5,  upI,  INDICATOR_DATA);
   SetIndexBuffer(6,  loI,  INDICATOR_DATA);
   SetIndexBuffer(7,  loO,  INDICATOR_DATA);
   SetIndexBuffer(8,  hArr, INDICATOR_DATA);
   SetIndexBuffer(9,  lArr, INDICATOR_DATA);
   SetIndexBuffer(10, mid,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(11, dev,  INDICATOR_CALCULATIONS);

   for(int p = 0; p < 8; p++)
   {
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);
      PlotIndexSetInteger(p, PLOT_DRAW_BEGIN, InpLookback);
   }
   PlotIndexSetInteger(6, PLOT_ARROW, 234);
   PlotIndexSetInteger(6, PLOT_ARROW_SHIFT, -15);
   PlotIndexSetInteger(7, PLOT_ARROW, 233);
   PlotIndexSetInteger(7, PLOT_ARROW_SHIFT, 15);

   //--- berat Gaussian
   ArrayResize(w, InpLookback);
   sumW = 0.0;
   for(int j = 0; j < InpLookback; j++)
   {
      w[j] = MathExp(-(double)(j * j) / (2.0 * InpBandwidth * InpBandwidth));
      sumW += w[j];
   }

   IndicatorSetString(INDICATOR_SHORTNAME, "Highway");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason) { ObjectsDeleteAll(0, PFX); }

//+------------------------------------------------------------------+
bool IsPivotHigh(const double &h[], int c, int r)
{
   for(int k = 1; k <= r; k++)
      if(h[c - k] > h[c] || h[c + k] >= h[c]) return(false);
   return(true);
}

bool IsPivotLow(const double &l[], int c, int r)
{
   for(int k = 1; k <= r; k++)
      if(l[c - k] < l[c] || l[c + k] <= l[c]) return(false);
   return(true);
}

void PutText(string name, datetime t, double price, string txt, color clr, bool above)
{
   if(!InpShowText) return;
   if(ObjectFind(0, name) >= 0) return;
   ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, above ? ANCHOR_LOWER : ANCHOR_UPPER);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void Notify(string msg)
{
   string full = "Highway " + _Symbol + " " + EnumToString((ENUM_TIMEFRAMES)_Period) + ": " + msg;
   if(InpAlert) Alert(full);
   if(InpPush)  SendNotification(full);
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[],
                const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
   if(rates_total < InpLookback + 2 * InpPivR + 2) return(0);

   if(prev_calculated == 0)
   {
      lastDone = -1; armH = true; armL = true;
      ObjectsDeleteAll(0, PFX);
   }

   int start = (prev_calculated == 0) ? 0 : prev_calculated - 1;

   //--- band
   for(int i = start; i < rates_total; i++)
   {
      double tr = (i == 0) ? high[i] - low[i]
                           : MathMax(high[i], close[i - 1]) - MathMin(low[i], close[i - 1]);
      dev[i] = (i == 0) ? tr : dev[i - 1] + (tr - dev[i - 1]) / InpDevLen;
      hArr[i] = EMPTY_VALUE;
      lArr[i] = EMPTY_VALUE;

      if(i < InpLookback - 1)
      {
         mid[i] = close[i];
         fUpA[i] = fUpB[i] = fLoA[i] = fLoB[i] = EMPTY_VALUE;
         upO[i] = upI[i] = loI[i] = loO[i] = EMPTY_VALUE;
         continue;
      }

      double s = 0.0;
      for(int j = 0; j < InpLookback; j++) s += close[i - j] * w[j];
      mid[i] = s / sumW;

      upI[i] = mid[i] + dev[i] * InpInner;
      upO[i] = mid[i] + dev[i] * InpOuter;
      loI[i] = mid[i] - dev[i] * InpInner;
      loO[i] = mid[i] - dev[i] * InpOuter;

      fUpA[i] = upO[i]; fUpB[i] = upI[i];
      fLoA[i] = loI[i]; fLoB[i] = loO[i];
   }

   //--- H / L Extreme (bar yang sudah tutup sahaja, tidak repaint)
   int first = MathMax(lastDone + 1, InpLookback + InpPivR);
   for(int i = first; i <= rates_total - 2; i++)
   {
      lastDone = i;
      if(close[i] < mid[i]) armH = true;
      if(close[i] > mid[i]) armL = true;

      int c = i - InpPivR;
      bool live = (prev_calculated > 0 && i == rates_total - 2);

      if(armH && IsPivotHigh(high, c, InpPivR) && high[c] >= upI[c])
      {
         armH = false;
         hArr[c] = high[c];
         PutText(PFX + "H" + IntegerToString((long)time[c]), time[c], high[c] + dev[c] * 0.6,
                 "H Extreme", clrRed, true);
         if(live) Notify("H Extreme (zon jual)");
      }
      if(armL && IsPivotLow(low, c, InpPivR) && low[c] <= loI[c])
      {
         armL = false;
         lArr[c] = low[c];
         PutText(PFX + "L" + IntegerToString((long)time[c]), time[c], low[c] - dev[c] * 0.6,
                 "L Extreme", clrGreen, false);
         if(live) Notify("L Extreme (zon beli)");
      }
   }

   return(rates_total);
}
