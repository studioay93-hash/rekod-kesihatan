# Simulator ujian (Linux/macOS)

Menjalankan logik `AI_Scalper_M1.mq5` di luar MT5 dengan data harga gold **tiruan**, untuk menyemak mekanisme
(buka trade, TP $1–$5, breakeven, had posisi, had rugi harian, stops level broker). Keputusan untung/rugi daripada
data tiruan **tidak** menggambarkan prestasi sebenar.

```bash
python3 convert.py ../AI_Scalper_M1.mq5 > ea.cpp
g++ -std=c++17 -O2 -o sim main.cpp
# ./sim <mod 0-3> <lot> <risk% 0/1> <netting 0/1> <stops level points> <seed> <hari> [volatiliti] [v=log]
./sim 1 0.01 0 0 0 7 20
```
