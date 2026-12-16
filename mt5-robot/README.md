# AI Scalper M1 (GOLD) – Robot (Expert Advisor) MetaTrader 5

Robot scalping agresif untuk **GOLD (XAUUSD) sahaja** di timeframe **M1**. Ia auto BUY/SELL berdasarkan analisis candle dan trend semasa.
Setiap trade ditutup dengan **untung antara $1 hingga $5**.

## Sasaran untung $1 – $5
- Saiz sasaran dikira daripada ATR (volatiliti semasa), kemudian dihadkan antara `InpTpMinMoney` ($1) dan `InpTpMaxMoney` ($5).
  Pasaran perlahan → sasaran hampir $1. Pasaran laju → sasaran sehingga $5.
- TP diletakkan pada harga yang menghasilkan untung tersebut, dan robot juga tutup sendiri jika untung terapung sudah capai sasaran.
- Rugi setiap trade dihadkan oleh `InpMaxLossMoney` (default $5).
- Breakeven: bila untung capai 60% sasaran, SL dipindah ke harga masuk.
- Robot **hanya berjalan pada simbol yang mengandungi "XAU" atau "GOLD"** (cth XAUUSD, XAUUSDm, GOLD). Pada pair lain ia akan menolak untuk dimulakan.

**Contoh lot 0.01 (kontrak 100 oz):** harga gold naik $1.00 = untung $1. Jadi sasaran $1–$5 = pergerakan harga $1–$5.
Kalau lot dinaikkan ke 0.05, sasaran $5 dicapai hanya dengan pergerakan $1.00.

> ⚠️ **AMARAN:** Scalping M1 yang agresif ialah strategi berisiko sangat tinggi. Tiada robot yang menjamin untung.
> Uji di **akaun DEMO** dan **Strategy Tester** dahulu, sekurang-kurangnya 2–4 minggu, sebelum guna wang sebenar.

## Mod Agresif

Pilih dalam tetapan `InpMode` (tab **Inputs** semasa pasang robot):

| Mod | Skor minimum | Maks posisi | Tunggu selepas entry | Had RSI (BUY/SELL) | Sifat |
|---|---|---|---|---|---|
| **Normal** | 6 | 2 | 3 candle | 70 / 30 | Lebih selektif, kurang trade |
| **Agresif** (default) | 5 | 3 | 1 candle | 75 / 25 | Kerap trade semasa trend |
| **Sangat Agresif** | 3 | 5 | 0 (boleh masuk setiap candle) | 80 / 20 | Sangat kerap, lebih banyak signal palsu |
| **Custom** | ikut `InpMinScore` | ikut `InpMaxPositions` | ikut `InpCooldownBars` | ikut `InpRsiBuyMax` / `InpRsiSellMin` | Tetapan manual anda |

Mod **tidak mengubah saiz lot atau sasaran $1–$5**. Tetapan wang tetap dikawal oleh `InpFixedLot`, `InpTpMinMoney`, `InpTpMaxMoney` dan `InpMaxLossMoney`.
Dalam mod Sangat Agresif dengan 5 posisi, kerugian serentak boleh mencapai 5 × `InpMaxLossMoney` (default $25), jadi pastikan had rugi harian sesuai dengan saiz akaun.

## Cara robot membuat keputusan

Setiap kali candle M1 ditutup, robot mengira **skor BUY** dan **skor SELL**:

| Faktor | Mata |
|---|---|
| Harga di atas/bawah EMA 200 dan EMA 200 condong ke arah sama | +1 |
| Trend timeframe tinggi (M5 EMA 50) selari | +1 |
| EMA 9 di atas/bawah EMA 21 | +1 |
| EMA 9 baru silang EMA 21 | +2 |
| Bullish / Bearish Engulfing | +2 |
| Hammer / Shooting Star yang searah trend | +2 |
| Candle momentum kuat (body besar) | +1 |
| Tutup melepasi high/low candle sebelumnya | +1 |
| RSI menyokong (bukan overbought/oversold) | +1 |

Robot masuk trade jika skor ≥ skor minimum mod yang dipilih (Agresif = 5) dan arah EMA 9/21 selari.
**Nilai lebih rendah = lebih agresif** (lebih banyak trade, lebih banyak signal palsu).

## Ciri-ciri
- TP dalam dolar ($1–$5) dan SL berdasarkan ATR dengan had rugi dalam dolar
- Lot tetap (default 0.01) atau lot ikut % risiko, dengan semakan margin
- Breakeven automatik
- Tutup posisi lawan bila signal berbalik
- Had rugi harian (default 5%): robot tutup semua trade dan berhenti hingga esok
- Sasaran untung harian (pilihan)
- Penapis spread maksimum (dalam harga gold, default $0.40) dan penapis waktu
- Panel status di carta (skor, corak candle, P/L harian)

## Cara pasang
1. Buka MT5 → **File → Open Data Folder** → masuk `MQL5/Experts/`.
2. Salin fail `AI_Scalper_M1.mq5` ke folder itu.
3. Buka **MetaEditor** (tekan F4 dalam MT5), buka fail tersebut, tekan **F7 (Compile)**. Pastikan tiada error.
4. Dalam MT5, buka carta **XAUUSD**, tukar ke **M1**.
5. Seret **AI_Scalper_M1** dari Navigator ke carta, tandakan **Allow Algo Trading**.
6. Tekan butang **Algo Trading** di toolbar sehingga hijau.

## Cara backtest
**View → Strategy Tester** → pilih `AI_Scalper_M1`, simbol, timeframe M1, model **"Every tick based on real ticks"**.
Cuba optimize `InpMinScore`, `InpSlAtrMult`, `InpTpAtrMult` dan `InpRiskPercent` untuk pair anda.

## Tetapan disyorkan untuk bermula
| Tetapan | Cadangan |
|---|---|
| `InpFixedLot` | 0.01 untuk akaun $100–$500; 0.02–0.05 untuk akaun lebih besar |
| `InpTpMinMoney` / `InpTpMaxMoney` | $1 / $5 |
| `InpMaxLossMoney` | $3 – $5 |
| `InpMinScore` | 5 (agresif) / 6–7 (lebih selamat) |
| `InpMaxSpreadPrice` | 0.30 – 0.50 |
| `InpMaxDailyLossPct` | 3 – 5% |
| Broker | Akaun ECN / Raw spread (spread rendah penting untuk M1) |

## Nota
- Untung kecil ($1–$5) bermaksud **spread dan komisen memberi kesan besar**. Spread gold $0.30 dengan lot 0.01 = kos $0.30 setiap trade.
- Rugi maksimum ($5) boleh lebih besar daripada untung ($1–$5), jadi kadar menang perlu tinggi. Semak hasil backtest dengan teliti.
- Jika lot terlalu besar sehingga jarak TP lebih kecil daripada spread, robot akan langkau trade itu (mesej dalam tab Experts).
- Elak berita besar (NFP, CPI, FOMC); spread melebar dan slippage tinggi pada M1.
- Gunakan VPS supaya robot berjalan 24 jam tanpa terputus.
