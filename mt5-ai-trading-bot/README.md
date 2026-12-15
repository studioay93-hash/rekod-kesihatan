# AI Trend Candle EA — Robot Trading MetaTrader 5 (PC)

Expert Advisor (EA) untuk MT5 yang **auto BUY dan SELL** berdasarkan:

1. **Analisis candle**: Engulfing, Hammer/Pin Bar, Shooting Star, Morning/Evening Star, Marubozu, 3 Soldiers/Crows, Doji
2. **Trend terkini**: EMA 20/50, EMA 200, trend di timeframe besar (H4), kekuatan ADX dan momentum RSI
3. **Anggaran harga**: regresi linear yang mengunjurkan harga beberapa candle ke depan (berserta nilai R² sebagai ukuran kebolehpercayaan), julat dijangka (ATR), serta sasaran TP dan SL
4. **Sistem skor keputusan**: setiap faktor diberi mata. EA hanya masuk trade apabila skor bersih dan % keyakinan melepasi had yang anda tetapkan

## Cara Pasang

1. Buka **MetaTrader 5**, kemudian **File → Open Data Folder**
2. Masuk ke folder `MQL5\Experts\` dan salin fail `AI_TrendCandle_EA.mq5` ke situ
3. Buka **MetaEditor** (tekan F4), buka fail tersebut, kemudian tekan **Compile** (F7). Pastikan 0 errors
4. Kembali ke MT5, tekan **Refresh** di panel Navigator (Expert Advisors)
5. Seret EA ke carta (contoh: EURUSD M15 atau XAUUSD M15)
6. Tandakan **Allow Algo Trading**, dan pastikan butang **Algo Trading** di toolbar berwarna hijau

## Cara Uji (WAJIB sebelum guna duit sebenar)

1. **View → Strategy Tester** (Ctrl+R)
2. Pilih `AI_TrendCandle_EA`, simbol, timeframe dan tempoh (contoh: 1–2 tahun)
3. Modelling: **Every tick based on real ticks**
4. Tekan **Start** dan semak tab *Backtest* (Profit Factor, Drawdown, Win rate)
5. Gunakan **Optimization** untuk mencari tetapan terbaik bagi setiap pair
6. Jalankan di **akaun DEMO** sekurang-kurangnya 1 bulan

## Tetapan Penting

| Input | Default | Maksud |
|---|---|---|
| InpHTF | H4 | Timeframe besar untuk menapis trend |
| InpMinScore | 6 | Skor bersih minimum (BUY − SELL) untuk masuk. Makin tinggi, makin sedikit tetapi lebih ketat |
| InpMinConfidence | 65% | Had keyakinan minimum |
| InpRiskPercent | 1% | Risiko setiap trade daripada baki akaun |
| InpSL_ATR / InpTP_ATR | 1.5 / 3.0 | SL dan TP berdasarkan ATR (nisbah risiko:ganjaran 1:2) |
| InpBE_ATR | 1.0 | Pindah SL ke harga masuk (breakeven) selepas untung 1×ATR |
| InpTrail_ATR | 1.5 | Trailing stop |
| InpMaxDailyLoss | 3% | EA berhenti trade jika rugi harian melebihi had ini |
| InpMaxSpread | 30 | Tidak trade ketika spread tinggi |

## Cara Skor Dikira

| Faktor | Mata |
|---|---|
| EMA20 vs EMA50 | 2 |
| Harga vs EMA200 | 1 |
| Trend timeframe besar | 2 |
| ADX ≥ 20 dan arah DI | 1 |
| RSI (50–70 bull / 30–50 bear, penalti jika melampau) | 1 |
| Corak candle | sehingga 3 |
| Regresi linear (R² ≥ 0.5) | 1 |

Keyakinan dikira dengan formula `50% + 50% × (|skor BUY − skor SELL| / 11)`.

## Paparan pada Carta

Di penjuru kiri atas carta, EA memaparkan skor BUY/SELL, keputusan, % keyakinan, corak candle, sebab keputusan, anggaran harga beberapa candle ke depan, sasaran TP/SL, untung hari ini dan statistik menang/kalah. Garis putus-putus hijau atau merah pada carta menunjukkan unjuran harga.

## ⚠️ Amaran Penting

- **Tiada robot atau AI yang boleh meramal pasaran dengan tepat 100%.** "Anggaran" dan "keyakinan" ialah ukuran statistik daripada data lepas, bukan jaminan
- Trading forex atau emas berisiko tinggi, dan anda boleh kehilangan modal
- Mulakan dengan akaun demo dan risiko kecil (0.5–1% setiap trade)
- Gunakan VPS jika mahu EA berjalan 24 jam tanpa PC dibiarkan terbuka
