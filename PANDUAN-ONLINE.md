# Panduan: Kongsi rekod secara online (Google Sheets)

Dengan ciri ini, beberapa orang (contohnya ahli keluarga dan penjaga) boleh melihat dan
mengemas kini rekod pesakit yang sama dari telefon masing-masing. Semua data disimpan dalam
**Google Sheet milik anda sendiri**.

Ringkasan langkah:

1. **Pemilik** memasang skrip pada Google Sheet. Ini dibuat **sekali sahaja**.
2. Pemilik mencipta **bilik** dalam app dan mendapat **kod jemputan**.
3. Pengguna lain membuka **pautan jemputan** dan menekan **Sertai**.

---

## 1. Pasang skrip (pemilik, sekali sahaja, ~5 minit)

1. Buka <https://sheets.google.com> dan cipta **Spreadsheet kosong** baharu.
   Namakan, contohnya, `Rekod Kesihatan (jangan kongsi)`.
2. Dalam Sheet itu, pergi ke menu **Sambungan → Apps Script** (*Extensions → Apps Script*).
3. Padam semua kod contoh dalam `Code.gs`, kemudian **tampal seluruh isi fail
   [`apps-script/Code.gs`](apps-script/Code.gs)** daripada repositori ini. Tekan 💾 **Simpan**.
4. Tekan **Deploy → New deployment** (*Terapkan → Penerapan baharu*).
   - Klik ⚙️ di sebelah *Select type* dan pilih **Web app**.
   - **Execute as:** `Me` (akaun anda)
   - **Who has access:** `Anyone` (*Sesiapa sahaja*)
   - Tekan **Deploy**.
5. Google akan meminta kebenaran. Pilih akaun anda, kemudian **Advanced → Go to … (unsafe)**,
   dan tekan **Allow**. Amaran ini muncul kerana skrip ini anda sendiri yang buat, bukan
   daripada Google.
6. Salin **Web app URL** yang berakhir dengan `/exec`, contohnya:
   `https://script.google.com/macros/s/AKfy...../exec`

> "Anyone" diperlukan supaya app di telefon boleh menghantar data ke skrip ini. Orang lain
> **tidak** boleh membuka Sheet anda. Mereka hanya boleh membaca dan mengubah rekod melalui
> app jika mereka ada **kod jemputan** yang betul.

## 2. Cipta bilik (pemilik)

1. Buka app → tab **Pesakit** → kad **☁️ Kongsi online**.
2. Isi **Nama anda** (contohnya `Ibu`) dan tampal **URL Apps Script**.
3. Tekan **➕ Cipta bilik baharu**. Semua rekod yang sudah ada dalam telefon anda akan dimuat naik.
4. App memaparkan **kod jemputan** (contohnya `NK4D-E7MZ`). Tekan **🔗 Salin pautan jemputan**
   atau **📤 Kongsi** untuk menghantarnya melalui WhatsApp kepada ahli keluarga.

## 3. Sertai bilik (pengguna lain)

1. Buka **pautan jemputan** yang diterima. App akan terbuka dengan kod dan URL sudah diisi.
2. Isi **Nama anda**, kemudian tekan **🔑 Sertai dengan kod**.
3. Jika telefon anda sudah ada rekod, app akan bertanya sama ada mahu menggabungkannya ke dalam
   bilik atau membuangnya.

Tanpa pautan, anda juga boleh menampal URL Apps Script dan menaip kod jemputan sendiri.

### iPhone: app di Skrin Utama

Di iPhone, app yang ditambah ke **Skrin Utama** (*Add to Home Screen*) menyimpan data
**berasingan daripada Safari**. Jadi app itu akan bermula kosong dan tidak bersambung, walaupun
anda sudah menyertai atau mencipta bilik dalam Safari. Anda perlu menyambungnya **sekali** sahaja:

1. Dalam **Safari**, buka app → **Pesakit** → tekan **🔗 Salin pautan jemputan**.
2. Buka app dari **Skrin Utama** → **Pesakit** → **☁️ Kongsi online**.
3. Tekan **📋 Tampal**, atau tekan lama pada kotak *Pautan jemputan* dan pilih *Tampal*.
4. Isi nama anda dan tekan **🔑 Sertai dengan kod**. **Jangan** tekan *Cipta bilik baharu*,
   kerana itu akan membuat bilik lain yang berasingan.

Selepas itu, data dalam app Skrin Utama akan sentiasa bersambung. Anda boleh terus menggunakan
app Skrin Utama sahaja.

---

## Cara ia berfungsi

- Rekod baharu, rekod yang dipadam dan perubahan butiran pesakit **dihantar secara automatik**
  dalam beberapa saat.
- Data daripada pengguna lain diambil **setiap 30 saat** semasa app dibuka, dan setiap kali app
  dibuka semula.
- App **masih berfungsi tanpa internet**. Perubahan disimpan dalam telefon dan dihantar apabila
  talian kembali. Ikon di bahagian atas menunjukkan status:
  - ☁️ = sudah disegerak
  - ☁️3 = 3 perubahan menunggu untuk dihantar
  - ⚠️ = ada masalah sambungan (tekan ikon untuk butiran)
- Dalam Google Sheet anda akan nampak tab **Bilik**, **Rekod** dan **Profil**. Tab **Rekod**
  menunjukkan masa, jenis, ringkasan dan siapa yang mengemas kini setiap rekod. Rekod yang
  dipadam ditanda `dipadam = TRUE`; ia tidak dibuang terus supaya masih boleh dipulihkan.
- Jika dua orang menukar **butiran pesakit** pada masa yang hampir sama, perubahan yang terakhir
  dihantar akan digunakan.

## Keselamatan

- **Sesiapa yang ada kod jemputan boleh membaca dan mengubah rekod.** Kongsi kod hanya dengan
  orang yang dipercayai.
- Jika kod terdedah kepada orang lain, cipta bilik baharu dengan kod baharu. Untuk menutup bilik
  lama, padam baris kodnya dalam tab **Bilik** di Sheet.
- Jangan kongsi Google Sheet itu sendiri kecuali dengan orang yang perlu melihat semua data.
- Untuk menghentikan semua perkongsian: dalam Apps Script, pergi ke **Deploy → Manage
  deployments → Archive**.

## Kemas kini skrip pada masa hadapan

Jika `Code.gs` dikemas kini dalam repositori ini, tampal versi baharu dalam Apps Script, kemudian
pergi ke **Deploy → Manage deployments → ✏️ Edit → Version: New version → Deploy**. URL kekal
sama, jadi pengguna tidak perlu menyertai semula.

## Masalah biasa

| Mesej | Penyelesaian |
|---|---|
| *Jawapan pelayan tidak sah — semak URL Apps Script* | Pastikan URL berakhir dengan `/exec` dan **Who has access** ialah `Anyone`. |
| *Kod jemputan tidak sah* | Semak kod (8 aksara). Kod mungkin telah dipadam daripada tab **Bilik**. |
| *iPhone: app Skrin Utama kosong / tidak bersambung* | Storan app Skrin Utama berasingan daripada Safari. Ikut langkah **iPhone: app di Skrin Utama** di atas. |
| *Tiada sambungan* | Tiada internet. Perubahan akan dihantar secara automatik kemudian. |

**Nota:** App perlu dibuka daripada alamat web yang sama oleh semua pengguna (contohnya
GitHub Pages) supaya pautan jemputan berfungsi.
