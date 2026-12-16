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

## Modal kecil (contoh $10)

Bila baki akaun di bawah **$100**, robot automatik masuk **Mod Modal Kecil**:

| Perlindungan | Nilai untuk modal $10 |
|---|---|
| Posisi serentak | 1 sahaja |
| Rugi maksimum setiap trade | 20% baki = **$2** (bukan $5) |
| Had rugi harian | 30% = **$3**, kemudian robot berhenti hingga esok |
| Trade tidak dibuka jika rugi maksimumnya boleh melepasi had harian | Ya |
| Berhenti buka trade jika ekuiti di bawah | **$3** (supaya baki tidak habis) |
| Kualiti signal | Hanya signal kuat (skor ≥ 6, corak candle kekuatan ≥ 2), walaupun mod Agresif dipilih |
| Semakan margin semasa mula | Alert jika margin lot 0.01 melebihi separuh modal |

Mod ini terpadam sendiri apabila baki melebihi $100. Semua nilai boleh diubah dalam kumpulan **"Modal Kecil"** pada tab Inputs.

**Fakta penting untuk modal $10:**
- Lot paling kecil ialah 0.01. Pada gold, harga bergerak $1 = untung/rugi **$1 = 10% modal**. Untung $1–$5 bermakna setiap trade mempertaruhkan 10–50% modal.
- **Margin**: lot 0.01 gold memerlukan 1 oz × harga gold ÷ leverage. Contohnya pada harga $2,700 dan 1:500, margin ialah **$5.40**. Bila modal jatuh bawah ~$6, robot tidak boleh buka trade lagi. Guna leverage **1:1000 atau lebih tinggi**.
- Beberapa kerugian berturut-turut sudah cukup untuk menghabiskan sebahagian besar modal. Dalam simulasi dengan data tiruan, kebanyakan akaun $10 mencapai had berhenti $3 dalam beberapa hari. Ini bukan ramalan, tetapi ia menunjukkan betapa sedikit ruang untuk silap.
- Cadangan: mula dengan **akaun demo $10** atau **akaun cent**. Akaun cent membolehkan lot jauh lebih kecil, jadi sasaran dan risiko boleh ditetapkan dalam sen (contohnya untung 10–50 sen setiap trade) dan modal bertahan lebih lama.

## Mod Agresif

Pilih dalam tetapan `InpMode` (tab **Inputs** semasa pasang robot):

| Mod | Skor minimum | Maks posisi | Tunggu selepas entry | Had RSI (BUY/SELL) | Corak minimum | Sifat |
|---|---|---|---|---|---|---|
| **Normal** | 6 | 2 | 3 candle | 70 / 30 | 2 | Lebih selektif, kurang trade |
| **Agresif** (default) | 5 | 3 | 1 candle | 75 / 25 | 1 | Kerap trade semasa trend |
| **Sangat Agresif** | 3 | 5 | 0 (boleh masuk setiap candle) | 80 / 20 | 1 | Sangat kerap, lebih banyak signal palsu |
| **Custom** | ikut `InpMinScore` | ikut `InpMaxPositions` | ikut `InpCooldownBars` | ikut `InpRsiBuyMax` / `InpRsiSellMin` | ikut `InpMinPatternWeight` | Tetapan manual anda |

Mod **tidak mengubah saiz lot atau sasaran $1–$5**. Tetapan wang tetap dikawal oleh `InpFixedLot`, `InpTpMinMoney`, `InpTpMaxMoney` dan `InpMaxLossMoney`.
Dalam mod Sangat Agresif dengan 5 posisi, kerugian serentak boleh mencapai 5 × `InpMaxLossMoney` (default $25), jadi pastikan had rugi harian sesuai dengan saiz akaun.

## Corak candle yang dibaca (26 corak)

Robot membaca candle yang sudah tutup sahaja, dan **mengambil kira konteks**: corak pembalikan BUY hanya dikira selepas harga turun, dan corak SELL hanya selepas harga naik.

| Jenis | Corak BUY | Corak SELL | Kekuatan |
|---|---|---|---|
| 1 candle | Hammer | Shooting Star | 2 |
| 1 candle | Inverted Hammer, Dragonfly Doji | Hanging Man, Gravestone Doji | 1 |
| 1 candle | Bullish Marubozu | Bearish Marubozu | 2 |
| 1 candle | Bull Momentum | Bear Momentum | 1 |
| 2 candle | Bullish Engulfing | Bearish Engulfing | 2 (3 selepas trend berlawanan) |
| 2 candle | Piercing Line | Dark Cloud Cover | 2 |
| 2 candle | Bullish Harami / Harami Cross | Bearish Harami / Harami Cross | 1 / 2 |
| 2 candle | Tweezer Bottom | Tweezer Top | 2 |
| 2 candle | Bullish Kicker | Bearish Kicker | 3 |
| 3 candle | Morning Star / Morning Doji Star | Evening Star / Evening Doji Star | 3 |
| 3 candle | Three White Soldiers | Three Black Crows | 3 |
| 3 candle | Three Inside Up | Three Inside Down | 3 |
| 3 candle | Three Outside Up | Three Outside Down | 3 |
| 5 candle | Rising Three Methods | Falling Three Methods | 3 |
| Neutral | Doji, Long-legged Doji, Spinning Top: tanda ragu-ragu, tiada mata | | |

Jumlah kekuatan semua corak yang dikesan pada satu candle (maksimum 4 mata) ditambah ke skor.
Nama corak dipaparkan pada carta (hijau = BUY, merah = SELL) dan di panel status.

**Penapis corak:**
- Entry **wajib** disokong corak candle searah, dengan kekuatan minimum ikut mod (Normal = 2, Agresif / Sangat Agresif = 1).
- Jika ada corak kuat (kekuatan 2 atau lebih) dalam arah bertentangan, entry dibatalkan (`InpBlockOpposite`).

## Cara robot membuat keputusan

Setiap kali candle M1 ditutup, robot mengira **skor BUY** dan **skor SELL**:

| Faktor | Mata |
|---|---|
| Harga di atas/bawah EMA 200 dan EMA 200 condong ke arah sama | +1 |
| Trend timeframe tinggi (M5 EMA 50) selari | +1 |
| EMA 9 di atas/bawah EMA 21 | +1 |
| EMA 9 baru silang EMA 21 | +2 |
| Corak candle (jumlah kekuatan, maks 4) | +1 hingga +4 |
| Tutup melepasi high/low candle sebelumnya | +1 |
| RSI menyokong (bukan overbought/oversold) | +1 |

Robot masuk trade jika: skor ≥ skor minimum mod, arah EMA 9/21 selari, corak candle menyokong, dan tiada corak kuat bertentangan.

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

## Penyelesaian masalah

| Masalah | Sebab / penyelesaian |
|---|---|
| Robot tidak trade langsung | Lihat baris **"Sebab/info"** pada panel di carta, atau tab **Experts** (mesej "Status: ..."). Ia menunjukkan sebab sebenar |
| "Butang Algo Trading OFF" | Tekan butang **Algo Trading** di toolbar atas sehingga hijau. Semak juga **Tools → Options → Expert Advisors → Allow algorithmic trading** |
| "Allow Algo Trading tidak ditanda" | Klik dua kali robot di carta (atau F7 pada carta) → tab **Common** → tanda **Allow Algo Trading** |
| "Akaun tidak benarkan trade" | Anda login dengan **investor password** (baca sahaja). Login semula dengan password utama |
| "Broker TIDAK benarkan robot" | Sesetengah jenis akaun tidak benarkan EA. Hubungi broker atau tukar jenis akaun |
| "Spread terlalu besar" | Spread gold broker anda melebihi `InpMaxSpreadPrice` (0.40). Naikkan kepada 0.60–0.80 untuk akaun Standard |
| "Pasaran gold TUTUP" | Hujung minggu, cuti, atau waktu rehat harian broker |
| Robot hilang dari carta + Alert "hanya untuk GOLD" | Robot dipasang pada carta selain XAUUSD/GOLD |
| "Tiada signal cukup kuat" | Ini normal. Robot sedang menunggu setup yang memenuhi syarat |
| Alert "lot terlalu besar" | Sasaran $5 dengan lot besar = pergerakan harga terlalu kecil (kurang daripada spread). Kecilkan lot atau naikkan `InpTpMaxMoney` |
| Mesej "Langkau trade" dalam tab Experts | Broker ada stops level / spread besar. Robot sudah cuba besarkan TP sehingga had $; jika masih tak cukup, kecilkan lot |
| Hanya 1 posisi dibuka | Akaun jenis **Netting**. Robot automatik hadkan kepada 1 posisi. Guna akaun Hedging untuk banyak posisi |
| Akaun **cent** (USC) | Semua nilai $ dalam tetapan dibaca dalam mata wang akaun, iaitu USC (1 USC = $0.01). Contohnya `InpTpMinMoney` = 10 dan `InpTpMaxMoney` = 50 bermakna untung 10–50 sen sebenar. Tetapkan juga `InpSmallAcctLimit` dalam USC (cth 10000 = $100) |
| Rugi harian lebih sedikit daripada had | Robot tidak membuka trade yang boleh melepasi had harian, tetapi slippage semasa harga melonjak boleh menyebabkan sedikit lebihan |
| Mesej "Margin tidak cukup" | Modal terlalu kecil untuk margin lot 0.01. Tambah modal atau naikkan leverage |

## Nota
- Untung kecil ($1–$5) bermaksud **spread dan komisen memberi kesan besar**. Spread gold $0.30 dengan lot 0.01 = kos $0.30 setiap trade.
- Rugi maksimum ($5) boleh lebih besar daripada untung ($1–$5), jadi kadar menang perlu tinggi. Semak hasil backtest dengan teliti.
- Jika lot terlalu besar sehingga jarak TP lebih kecil daripada spread, robot akan langkau trade itu (mesej dalam tab Experts).
- Elak berita besar (NFP, CPI, FOMC); spread melebar dan slippage tinggi pada M1.
- Gunakan VPS supaya robot berjalan 24 jam tanpa terputus.
