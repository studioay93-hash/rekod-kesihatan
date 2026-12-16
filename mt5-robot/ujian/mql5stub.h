// Minimal MQL5 emulation layer + market simulator for testing the EA logic
#include <string>
#include <vector>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <iostream>
#include <sstream>
#include <map>
#include <algorithm>
#include <ctime>
typedef std::string string;
typedef long long datetime;
#define ulong unsigned long long
#define uint unsigned int
typedef int color;
const color clrLime = 0x00FF00, clrRed = 0xFF0000;
template<class T> struct Arr : public std::vector<T> {};
template<class T> void ArraySetAsSeries(Arr<T>&, bool) {}

enum ENUM_TIMEFRAMES { PERIOD_M1 = 1, PERIOD_M5 = 5 };
enum ENUM_MA_METHOD { MODE_EMA };
enum ENUM_APPLIED_PRICE { PRICE_CLOSE };
enum ENUM_POSITION_TYPE { POSITION_TYPE_BUY = 0, POSITION_TYPE_SELL = 1 };
enum ENUM_ORDER_TYPE { ORDER_TYPE_BUY = 0, ORDER_TYPE_SELL = 1 };
enum ENUM_ACCOUNT_MARGIN_MODE { ACCOUNT_MARGIN_MODE_RETAIL_NETTING = 0, ACCOUNT_MARGIN_MODE_EXCHANGE = 1, ACCOUNT_MARGIN_MODE_RETAIL_HEDGING = 2 };
enum { INIT_SUCCEEDED = 0, INIT_FAILED = 1, INIT_PARAMETERS_INCORRECT = 2 };
const int INVALID_HANDLE = -1;
enum SID { SYMBOL_ASK, SYMBOL_BID, SYMBOL_VOLUME_MIN, SYMBOL_VOLUME_MAX, SYMBOL_VOLUME_STEP, SYMBOL_TRADE_TICK_VALUE, SYMBOL_TRADE_TICK_SIZE };
enum SII { SYMBOL_TRADE_STOPS_LEVEL, SYMBOL_TRADE_FREEZE_LEVEL, SYMBOL_TRADE_MODE };
const long SYMBOL_TRADE_MODE_FULL = 4;
enum AID { ACCOUNT_EQUITY, ACCOUNT_BALANCE, ACCOUNT_MARGIN_FREE };
enum AII { ACCOUNT_MARGIN_MODE, ACCOUNT_LEVERAGE, ACCOUNT_TRADE_ALLOWED, ACCOUNT_TRADE_EXPERT };
enum TII { TERMINAL_TRADE_ALLOWED, TERMINAL_CONNECTED };
long ALGO_ON = getenv("ALGO_OFF") ? 0 : 1;
enum MII { MQL_TRADE_ALLOWED };
enum PS { POSITION_SYMBOL };
enum PI { POSITION_MAGIC, POSITION_TYPE };
enum PD { POSITION_PRICE_OPEN, POSITION_SL, POSITION_TP, POSITION_VOLUME, POSITION_PROFIT, POSITION_SWAP };
enum { TRADE_RETCODE_REQUOTE = 10004, TRADE_RETCODE_PLACED = 10008, TRADE_RETCODE_DONE = 10009,
       TRADE_RETCODE_INVALID_STOPS = 10016, TRADE_RETCODE_PRICE_CHANGED = 10020, TRADE_RETCODE_PRICE_OFF = 10021,
       TRADE_RETCODE_NO_MONEY = 10019 };
enum OBJ { OBJ_TEXT };
enum OPS { OBJPROP_TEXT };
enum OPI { OBJPROP_COLOR, OBJPROP_FONTSIZE, OBJPROP_ANCHOR, OBJPROP_SELECTABLE };
enum OPD { OBJPROP_ANGLE };
enum { ANCHOR_UPPER, ANCHOR_LOWER };

struct MqlRates { datetime time; double open, high, low, close; long tick_volume; int spread; long real_volume; };
struct MqlTick  { datetime time; double bid, ask, last; ulong volume; };
struct MqlDateTime { int year, mon, day, hour, min, sec, day_of_week, day_of_year; };

// ---------------- market state ----------------
struct Bar { datetime t; double o, h, l, c; };
std::vector<Bar> M1, M5;
int    curBar = 0;                    // index of forming M1 bar
double curPrice = 0, curHigh = 0, curLow = 0;
datetime curTime = 0;
double SPREAD = 0.20;
double LEV = getenv("LEV") ? atof(getenv("LEV")) : 500.0;
const string _Symbol = "XAUUSD";
const double _Point = 0.01;
const int _Digits = 2;
double gBalance = 1000.0;
int    gMarginMode = 2;
long   SIM_STOPS_LEVEL = 0;

struct Pos { ulong ticket; int type; double vol, open, sl, tp; ulong magic; datetime t; };
std::vector<Pos> positions;
ulong nextTicket = 1;
int selected = -1;
// stats
struct Closed { int type; double profit; string reason; datetime t; datetime dur; };
std::vector<Closed> closedTrades;
int modifyCount = 0, maxOpen = 0, logLines = 0;
bool QUIET = true;

double Bid() { return curPrice; }
double Ask() { return curPrice + SPREAD; }
double MPU() { return 1.0 / 0.01; } // tickValue 1.0 / tickSize 0.01 => 100 $ per 1.00 per lot
double PosProfit(const Pos& p) { return p.type == 0 ? (Bid() - p.open) * MPU() * p.vol : (p.open - Ask()) * MPU() * p.vol; }
double Equity() { double e = gBalance; for(auto& p : positions) e += PosProfit(p); return e; }
double UsedMargin() { double m = 0; for(auto& p : positions) m += p.vol * 100 * p.open / LEV; return m; }

void ClosePosAt(size_t i, double price, const string& why) {
   Pos p = positions[i];
   double pr = p.type == 0 ? (price - p.open) * MPU() * p.vol : (p.open - price) * MPU() * p.vol;
   gBalance += pr;
   string w = why; if(w=="SL" && fabs(p.sl-p.open) < 0.05) w = "BE"; closedTrades.push_back({p.type, pr, w, curTime, curTime - p.t});
   positions.erase(positions.begin() + i);
}
// broker-side SL/TP check at current tick
void BrokerCheck() {
   for(int i = (int)positions.size() - 1; i >= 0; i--) {
      Pos& p = positions[i];
      if(p.type == 0) {
         if(p.sl > 0 && Bid() <= p.sl) { ClosePosAt(i, p.sl, "SL"); continue; }
         if(p.tp > 0 && Bid() >= p.tp) { ClosePosAt(i, p.tp, "TP"); continue; }
      } else {
         if(p.sl > 0 && Ask() >= p.sl) { ClosePosAt(i, p.sl, "SL"); continue; }
         if(p.tp > 0 && Ask() <= p.tp) { ClosePosAt(i, p.tp, "TP"); continue; }
      }
   }
}

// ---------------- indicators ----------------
struct Ind { int kind; int tf; int period; std::vector<double> v; }; // kind 0 EMA 1 RSI 2 ATR
std::vector<Ind> inds;
const std::vector<Bar>& Series(int tf) { return tf == 5 ? M5 : M1; }
void ComputeInd(Ind& d) {
   const auto& b = Series(d.tf); size_t n = b.size(); d.v.assign(n, 0);
   if(d.kind == 0) { double k = 2.0 / (d.period + 1); d.v[0] = b[0].c; for(size_t i = 1; i < n; i++) d.v[i] = b[i].c * k + d.v[i-1] * (1 - k); }
   if(d.kind == 1) { double ag = 0, al = 0; for(size_t i = 1; i < n; i++) { double ch = b[i].c - b[i-1].c; double g = ch > 0 ? ch : 0, l = ch < 0 ? -ch : 0;
         if(i <= (size_t)d.period) { ag += g / d.period; al += l / d.period; } else { ag = (ag * (d.period - 1) + g) / d.period; al = (al * (d.period - 1) + l) / d.period; }
         d.v[i] = al == 0 ? 100 : 100 - 100 / (1 + ag / al); } }
   if(d.kind == 2) { double a = 0; for(size_t i = 1; i < n; i++) { double tr = std::max(b[i].h, b[i-1].c) - std::min(b[i].l, b[i-1].c);
         a = i <= (size_t)d.period ? (a * (i - 1) + tr) / i : (a * (d.period - 1) + tr) / d.period; d.v[i] = a; } }
}
int iMA(string, ENUM_TIMEFRAMES tf, int p, int, ENUM_MA_METHOD, ENUM_APPLIED_PRICE) { inds.push_back({0, (int)tf, p, {}}); ComputeInd(inds.back()); return (int)inds.size() - 1; }
int iRSI(string, ENUM_TIMEFRAMES tf, int p, ENUM_APPLIED_PRICE) { inds.push_back({1, (int)tf, p, {}}); ComputeInd(inds.back()); return (int)inds.size() - 1; }
int iATR(string, ENUM_TIMEFRAMES tf, int p) { inds.push_back({2, (int)tf, p, {}}); ComputeInd(inds.back()); return (int)inds.size() - 1; }
bool IndicatorRelease(int) { return true; }
int CurIndex(int tf) { if(tf == 1) return curBar; return (int)(M1[curBar].t / 300 - M5[0].t / 300); }
int CopyBuffer(int h, int, int start, int count, Arr<double>& out) {
   Ind& d = inds[h]; int ci = CurIndex(d.tf); out.clear();
   for(int k = start; k < start + count; k++) { int idx = ci - k; if(idx < 0) return -1; out.push_back(d.v[idx]); }
   return count;
}
int CopyRates(string, ENUM_TIMEFRAMES tf, int start, int count, Arr<MqlRates>& out) {
   out.clear(); int ci = CurIndex(tf); const auto& b = Series(tf);
   for(int k = start; k < start + count; k++) { int idx = ci - k; if(idx < 0) return -1;
      MqlRates r{b[idx].t, b[idx].o, b[idx].h, b[idx].l, b[idx].c, 0, 0, 0};
      if(k == 0 && tf == 1) { r.high = curHigh; r.low = curLow; r.close = curPrice; }
      out.push_back(r); }
   return count;
}
datetime iTime(string, ENUM_TIMEFRAMES tf, int shift) { int i = CurIndex(tf) - shift; return i < 0 ? 0 : Series(tf)[i].t; }
double iClose(string, ENUM_TIMEFRAMES tf, int shift) { int i = CurIndex(tf) - shift; return i < 0 ? 0 : Series(tf)[i].c; }

// ---------------- environment functions ----------------
double SymbolInfoDouble(string, SID id) {
   switch(id) { case SYMBOL_ASK: return Ask(); case SYMBOL_BID: return Bid(); case SYMBOL_VOLUME_MIN: return 0.01; case SYMBOL_VOLUME_MAX: return 100;
      case SYMBOL_VOLUME_STEP: return 0.01; case SYMBOL_TRADE_TICK_VALUE: return 1.0; case SYMBOL_TRADE_TICK_SIZE: return 0.01; } return 0; }
long SymbolInfoInteger(string, SII id) { if(id == SYMBOL_TRADE_MODE) return SYMBOL_TRADE_MODE_FULL; return SIM_STOPS_LEVEL; }
bool SymbolInfoTick(string, MqlTick& t) { t.time = curTime; t.bid = Bid(); t.ask = Ask(); t.last = Bid(); t.volume = 1; return true; }
double AccountInfoDouble(AID id) { if(id == ACCOUNT_EQUITY) return Equity(); if(id == ACCOUNT_BALANCE) return gBalance; return Equity() - UsedMargin(); }
long AccountInfoInteger(AII id) { if(id == ACCOUNT_TRADE_ALLOWED || id == ACCOUNT_TRADE_EXPERT) return 1; return id == ACCOUNT_LEVERAGE ? (long)LEV : gMarginMode; }
long TerminalInfoInteger(TII id) { return id == TERMINAL_TRADE_ALLOWED ? ALGO_ON : 1; }
long MQLInfoInteger(MII) { return 1; }
bool OrderCalcMargin(ENUM_ORDER_TYPE, string, double lot, double price, double& m) { m = lot * 100 * price / LEV; return true; }
int PositionsTotal() { return (int)positions.size(); }
ulong PositionGetTicket(int i) { if(i < 0 || i >= (int)positions.size()) return 0; selected = i; return positions[i].ticket; }
string PositionGetString(PS) { return _Symbol; }
long PositionGetInteger(PI id) { auto& p = positions[selected]; return id == POSITION_MAGIC ? (long)p.magic : p.type; }
double PositionGetDouble(PD id) { auto& p = positions[selected];
   switch(id) { case POSITION_PRICE_OPEN: return p.open; case POSITION_SL: return p.sl; case POSITION_TP: return p.tp; case POSITION_VOLUME: return p.vol;
      case POSITION_PROFIT: return PosProfit(p); case POSITION_SWAP: return 0; } return 0; }
datetime TimeCurrent() { return curTime; }
bool TimeToStruct(datetime t, MqlDateTime& s) { time_t tt = (time_t)t; struct tm g; gmtime_r(&tt, &g);
   s.year = g.tm_year + 1900; s.mon = g.tm_mon + 1; s.day = g.tm_mday; s.hour = g.tm_hour; s.min = g.tm_min; s.sec = g.tm_sec; s.day_of_week = g.tm_wday; s.day_of_year = g.tm_yday; return true; }
std::map<string, double> gvars;
bool GlobalVariableCheck(string n) { return gvars.count(n) > 0; }
double GlobalVariableGet(string n) { return gvars[n]; }
datetime GlobalVariableSet(string n, double v) { gvars[n] = v; return curTime; }
bool ObjectCreate(long, string, OBJ, int, datetime, double) { return true; }
bool ObjectDelete(long, string) { return true; }
int ObjectsDeleteAll(long, string) { return 0; }
bool ObjectSetString(long, string, OPS, string) { return true; }
bool ObjectSetInteger(long, string, OPI, long) { return true; }
bool ObjectSetDouble(long, string, OPD, double) { return true; }
inline void _cat(std::ostringstream&) {}
template<class T, class... R> void _cat(std::ostringstream& o, const T& a, const R&... r) { o << a; _cat(o, r...); }
template<class... A> void Print(const A&... a) { std::ostringstream o; _cat(o, a...); if(!QUIET && logLines++ < 60) std::cout << "  [EA] " << o.str() << "\n"; }
template<class... A> void Alert(const A&... a) { std::ostringstream o; _cat(o, a...); std::cout << "  [ALERT] " << o.str() << "\n"; }
template<class... A> void Comment(const A&... a) { std::ostringstream o; _cat(o, a...); }
int GetLastError() { return 0; }
uint GetTickCount() { return (uint)(curTime * 1000); }
void Sleep(int) {}
enum { TIME_MINUTES = 2 };
string TimeToString(datetime t, int) { char b[32]; time_t tt=(time_t)t; struct tm g; gmtime_r(&tt,&g); strftime(b,32,"%Y.%m.%d %H:%M",&g); return b; }
bool StringToUpper(string& s) { for(auto& c : s) c = toupper(c); return true; }
int StringFind(const string& s, const string& f) { auto p = s.find(f); return p == string::npos ? -1 : (int)p; }
string IntegerToString(long v) { return std::to_string(v); }
string DoubleToString(double v, int d = 8) { char b[64]; snprintf(b, 64, "%.*f", d, v); return b; }
double NormalizeDouble(double v, int d) { double m = pow(10, d); return round(v * m) / m; }
double MathAbs(double v) { return fabs(v); }
double MathMax(double a, double b) { return a > b ? a : b; }
double MathMin(double a, double b) { return a < b ? a : b; }
double MathFloor(double v) { return floor(v); }
double MathCeil(double v) { return ceil(v); }
double MathLog10(double v) { return log10(v); }

class CTrade {
   ulong magic = 0; uint rc = 0;
   bool Open(int type, double lot, double price, double sl, double tp) {
      double b = Bid(), a = Ask(), lvl = SIM_STOPS_LEVEL * _Point;
      if(type == 0 && ((sl > 0 && sl >= b - lvl) || (tp > 0 && tp <= b + lvl))) { rc = TRADE_RETCODE_INVALID_STOPS; return false; }
      if(type == 1 && ((sl > 0 && sl <= a + lvl) || (tp > 0 && tp >= a - lvl))) { rc = TRADE_RETCODE_INVALID_STOPS; return false; }
      if(lot * 100 * price / LEV > Equity() - UsedMargin()) { rc = TRADE_RETCODE_NO_MONEY; return false; }
      if(gMarginMode != 2 && !positions.empty()) { /* netting: simplistic */ }
      positions.push_back({nextTicket++, type, lot, type == 0 ? a : b, sl, tp, magic, curTime});
      maxOpen = std::max(maxOpen, (int)positions.size());
      rc = TRADE_RETCODE_DONE; return true;
   }
public:
   void SetExpertMagicNumber(ulong m) { magic = m; }
   void SetDeviationInPoints(ulong) {}
   bool SetTypeFillingBySymbol(string) { return true; }
   bool Buy(double lot, string, double price, double sl, double tp, string) { return Open(0, lot, price, sl, tp); }
   bool Sell(double lot, string, double price, double sl, double tp, string) { return Open(1, lot, price, sl, tp); }
   bool PositionClose(ulong ticket) { for(size_t i = 0; i < positions.size(); i++) if(positions[i].ticket == ticket) {
         ClosePosAt(i, positions[i].type == 0 ? Bid() : Ask(), "EA"); rc = TRADE_RETCODE_DONE; return true; } rc = 10013; return false; }
   bool PositionModify(ulong ticket, double sl, double tp) { for(auto& p : positions) if(p.ticket == ticket) {
         if(p.type == 0 && sl >= Bid()) { rc = TRADE_RETCODE_INVALID_STOPS; return false; }
         if(p.type == 1 && sl <= Ask()) { rc = TRADE_RETCODE_INVALID_STOPS; return false; }
         p.sl = sl; p.tp = tp; modifyCount++; rc = TRADE_RETCODE_DONE; return true; } return false; }
   uint ResultRetcode() { return rc; }
   string ResultRetcodeDescription() { return "rc " + std::to_string(rc); }
};
