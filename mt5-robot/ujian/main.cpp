#include "ea.cpp"
#include <random>
std::vector<std::vector<double>> ticks; // micro path per bar
double VOLMULT = 1.0;
void GenData(int bars, unsigned seed) {
   std::mt19937 rng(seed); std::normal_distribution<double> N(0, 1); std::uniform_real_distribution<double> U(0, 1);
   double p = 2650.0, mu = 0; int regimeLeft = 0; datetime t0 = 1767571200; // 2026-01-05 00:00 UTC
   for(int k = 0; k < bars; k++) {
      if(regimeLeft-- <= 0) { regimeLeft = 30 + (int)(U(rng) * 240); mu = (U(rng) - 0.5) * 0.08; }
      double vol = VOLMULT * 0.17 * (0.6 + U(rng));
      std::vector<double> path; path.push_back(p);
      for(int j = 0; j < 10; j++) { p += mu + vol * N(rng); p = round(p * 100) / 100; path.push_back(p); }
      double h = *std::max_element(path.begin(), path.end()), l = *std::min_element(path.begin(), path.end());
      M1.push_back({t0 + (datetime)k * 60, path.front(), h, l, path.back()});
      ticks.push_back(path);
   }
   for(size_t k = 0; k < M1.size(); k += 5) {
      Bar b = M1[k]; for(size_t j = k + 1; j < k + 5 && j < M1.size(); j++) { b.h = std::max(b.h, M1[j].h); b.l = std::min(b.l, M1[j].l); b.c = M1[j].c; }
      M5.push_back(b);
   }
}
int main(int argc, char** argv) {
   // args: mode lot riskPct netting stopsLevel seed days
   InpMode = (ENUM_AGGR_MODE)atoi(argv[1]); InpFixedLot = atof(argv[2]); InpUseRiskPercent = atoi(argv[3]) != 0;
   gMarginMode = atoi(argv[4]) ? 0 : 2; SIM_STOPS_LEVEL = atol(argv[5]); unsigned seed = atoi(argv[6]); int days = atoi(argv[7]);
   if(argc > 8) VOLMULT = atof(argv[8]); if(argc > 9) QUIET = false;
   if(getenv("BAL")) gBalance = atof(getenv("BAL"));
   GenData(days * 1440, seed);
   curBar = 300; curPrice = M1[300].o; curHigh = curLow = curPrice; curTime = M1[300].t;
   if(OnInit() != INIT_SUCCEEDED) { printf("OnInit FAILED\n"); return 1; }
   std::map<int, double> dayStart, dayMin; int violPos = 0; double minEq = 1e9;
   for(int k = 300; k < (int)M1.size(); k++) {
      curBar = k; curHigh = curLow = M1[k].o;
      for(size_t j = 0; j < ticks[k].size(); j++) {
         curPrice = ticks[k][j]; curHigh = std::max(curHigh, curPrice); curLow = std::min(curLow, curPrice);
         curTime = M1[k].t + (datetime)j * 5;
         BrokerCheck();
         OnTick();
         if((int)positions.size() > gMaxPos) violPos++;
         int d = (int)(curTime / 86400); double e = Equity();
         if(!dayStart.count(d)) { dayStart[d] = e; dayMin[d] = e; }
         dayMin[d] = std::min(dayMin[d], e); minEq = std::min(minEq, e);
      }
   }
   OnDeinit(0);
   // close remaining at market for accounting
   while(!positions.empty()) ClosePosAt(0, positions[0].type == 0 ? Bid() : Ask(), "END");
   int w = 0, l = 0, be = 0; double gw = 0, gl = 0, minTP = 1e9, maxTP = -1e9, worst = 0, maxWin = 0;
   std::map<string, int> why; int buys = 0, sells = 0;
   for(auto& c : closedTrades) { why[c.reason]++; (c.type == 0 ? buys : sells)++;
      if(c.reason == "TP") { minTP = std::min(minTP, c.profit); maxTP = std::max(maxTP, c.profit); }
      if(c.profit > 0.05) { w++; gw += c.profit; maxWin = std::max(maxWin, c.profit); } else if(c.profit < -0.05) { l++; gl += c.profit; } else be++;
      worst = std::min(worst, c.profit); }
   { std::map<string, std::vector<double>> d; for(auto& c : closedTrades) { d[c.reason].push_back(c.dur); d["SEMUA"].push_back(c.dur); }
     for(auto& [k, v] : d) { std::sort(v.begin(), v.end()); double avg = 0; for(double x : v) avg += x; avg /= v.size();
        printf("   %-6s %5zu trade (%4.1f%%) | median %4.0fs | purata %4.0fs | profit purata $%.2f\n", k.c_str(), v.size(), 100.0 * v.size() / closedTrades.size(), v[v.size()/2], avg,
          [&]{ double s=0; int n=0; for(auto& c: closedTrades) if(c.reason==k || k=="SEMUA") { s+=c.profit; n++; } return n? s/n:0; }()); } }
   double worstDay = 0; for(auto& [d, s] : dayStart) worstDay = std::min(worstDay, (dayMin[d] - s) / s * 100);
   printf("Mod %s | lot %.2f | trade %zu (BUY %d / SELL %d) | menang %d kalah %d BE %d | win rate %.1f%%\n",
          gModeName.c_str(), InpFixedLot, closedTrades.size(), buys, sells, w, l, be, closedTrades.empty() ? 0 : 100.0 * w / closedTrades.size());
   printf("   TP profit min/max: $%.2f / $%.2f | untung terbesar $%.2f | rugi terburuk $%.2f | purata menang $%.2f kalah $%.2f\n",
          minTP, maxTP, maxWin, worst, w ? gw / w : 0, l ? gl / l : 0);
   printf("   Tutup oleh: TP %d, SL %d, EA %d, END %d | modify(BE) %d | maks posisi serentak %d (had %d, langgar %d)\n",
          why["TP"], why["SL"], why["EA"], why["END"], modifyCount, maxOpen, gMaxPos, violPos);
   printf("   Baki akhir $%.2f | ekuiti terendah $%.2f | hari terburuk %.2f%% (had %.1f%%)\n", gBalance, minEq, worstDay, InpMaxDailyLossPct);
}
