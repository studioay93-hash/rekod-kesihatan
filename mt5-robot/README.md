# AI Scalper M1 – Robot (Expert Advisor) MetaTrader 5

Robot scalping agresif untuk timeframe **M1**. Ia auto BUY/SELL berdasarkan analisis candle dan trend semasa.

> ⚠️ **AMARAN:** Scalping M1 yang agresif ialah strategi berisiko sangat tinggi. Tiada robot yang menjamin untung.
> Uji di **akaun DEMO** dan **Strategy Tester** dahulu, sekurang-kurangnya 2–4 minggu, sebelum guna wang sebenar.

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

Robot masuk trade jika skor ≥ `InpMinScore` (default 5) dan arah EMA 9/21 selari.
**Nilai lebih rendah = lebih agresif** (lebih banyak trade, lebih banyak signal palsu).

## Ciri-ciri
- SL & TP automatik berdasarkan ATR (ikut volatiliti semasa)
- Lot automatik ikut % risiko ekuiti, dengan semakan margin
- Breakeven dan trailing stop
- Tutup posisi lawan bila signal berbalik
- Had rugi harian (default 5%): robot tutup semua trade dan berhenti hingga esok
- Sasaran untung harian (pilihan)
- Penapis spread maksimum dan penapis waktu
- Panel status di carta (skor, corak candle, P/L harian)

## Cara pasang
1. Buka MT5 → **File → Open Data Folder** → masuk `MQL5/Experts/`.
2. Salin fail `AI_Scalper_M1.mq5` ke folder itu.
3. Buka **MetaEditor** (tekan F4 dalam MT5), buka fail tersebut, tekan **F7 (Compile)**. Pastikan tiada error.
4. Dalam MT5, buka carta pair (contoh EURUSD / XAUUSD), tukar ke **M1**.
5. Seret **AI_Scalper_M1** dari Navigator ke carta, tandakan **Allow Algo Trading**.
6. Tekan butang **Algo Trading** di toolbar sehingga hijau.

## Cara backtest
**View → Strategy Tester** → pilih `AI_Scalper_M1`, simbol, timeframe M1, model **"Every tick based on real ticks"**.
Cuba optimize `InpMinScore`, `InpSlAtrMult`, `InpTpAtrMult` dan `InpRiskPercent` untuk pair anda.

## Tetapan disyorkan untuk bermula
| Tetapan | Cadangan |
|---|---|
| `InpRiskPercent` | 0.5 – 1.0% |
| `InpMinScore` | 5 (agresif) / 6–7 (lebih selamat) |
| `InpMaxSpreadPoints` | EURUSD: 15–20, XAUUSD: 30–50 |
| `InpMaxDailyLossPct` | 3 – 5% |
| Broker | Akaun ECN / Raw spread (spread rendah penting untuk M1) |

## Nota
- Jika lot ikut risiko lebih kecil daripada lot minimum broker, robot akan guna lot minimum (risiko sebenar mungkin lebih tinggi daripada yang ditetapkan).
- Elak berita besar (NFP, CPI, FOMC); spread melebar dan slippage tinggi pada M1.
- Gunakan VPS supaya robot berjalan 24 jam tanpa terputus.
