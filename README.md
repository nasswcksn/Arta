# Arta

Aplikasi keuangan pribadi offline-first berbahasa Indonesia dengan buku kas
SQLite lokal (semua nominal Rupiah disimpan sebagai `INTEGER`).

## Migrasi Riwayat Keuangan (Spreadsheet / Catatan Kertas / App Lain)

Arta bisa memindahkan riwayat transaksi lama dari file JSON `arta_import_v1`,
file CSV hasil **Ekspor CSV** Arta, atau catatan bebas yang dikonversi lewat AI.
Buka **Dompet → menu tiga titik → Migrasi / Impor Riwayat**, atau dari layar
awal pilih **Punya catatan lama? Impor riwayat**.

Alurnya tiga langkah:

1. **Konversi dengan AI (Opsional)** — salin prompt di bawah ke AI chat,
   tempel catatan lamamu, lalu salin hasil JSON-nya.
2. **Masukkan Data** — pilih file `.json` / `.csv` atau tempel JSON langsung.
3. **Pratinjau & Konfirmasi** — periksa ringkasan, petakan dompet/kategori
   baru ke yang sudah ada atau buat baru, pilih salah satu mode saldo:
   - **Hitung dari Riwayat** — saldo dihitung dari `opening_balance` (opsional)
     lalu seluruh transaksi diimpor secara kronologis.
   - **Cocokkan Saldo Fisik Akhir** — transaksi diimpor untuk riwayat/analitik,
     lalu selisih dengan `current_balance` (dari JSON atau diisi di layar)
     dicatat sebagai transaksi `adjustment` agar saldo akhir cocok dengan uang
     sebenarnya tanpa mengganggu grafik pengeluaran.

Duplikat dideteksi dari tanggal, tipe, nominal, biaya admin, dompet, dan
catatan. Baris yang rusak dilewati dan dilaporkan tanpa menggagalkan seluruh
impor. Impor terakhir bisa dibatalkan lewat **Dompet → menu → Batalkan Impor
Terakhir**; saldo dompet kembali ke kondisi sebelum impor.

### Prompt AI Siap Salin

```text
Kamu adalah asisten konversi data keuangan pribadi.
Ubah catatan keuangan berikut menjadi JSON valid dengan format "arta_import_v1".

Aturan:
- Keluarkan HANYA JSON valid (boleh dibungkus ```json ... ```), tanpa penjelasan lain.
- Semua nominal adalah bilangan bulat Rupiah tanpa titik/koma/desimal, contoh 25000.
- Tanggal memakai ISO 8601: YYYY-MM-DD atau YYYY-MM-DDTHH:MM:SS.
- Tipe transaksi: expense, income, transfer, reimburse_out, reimburse_in, adjustment.
- expense = pengeluaran, income = pemasukan, transfer = pindah antar dompet.
- transfer wajib memiliki to_wallet dan tidak memakai category.
- admin_fee berisi biaya admin (0 jika tidak ada); hanya untuk expense, transfer, reimburse_out.
- reimburse_out wajib memiliki counterparty dan reimburse_status ("pending" atau "settled"); amount tidak dihitung sebagai pengeluaran.
- reimburse_in hanya untuk penerimaan penggantian reimburse (amount positif, admin_fee 0).
- adjustment hanya untuk penyesuaian saldo (amount boleh negatif, admin_fee 0, tanpa category).
- Kategori pemasukan memakai type "income"; kategori pengeluaran memakai type "expense".
- Nama dompet "Cash" atau "Tunai" boleh dipetakan ke "Dompet".
- wallets, categories, opening_balance, current_balance, dan ai_warnings bersifat opsional.
- opening_balance = saldo sebelum transaksi pertama; current_balance = saldo nyata saat ini.
- Jika ada data yang meragukan, tetap sertakan transaksi yang jelas dan catat asumsinya di ai_warnings.

Contoh skema:
{
  "format": "arta_import_v1",
  "wallets": [
    {"name": "Dompet", "group": "cash", "opening_balance": 500000, "current_balance": 750000},
    {"name": "BCA", "group": "bank", "opening_balance": 2000000, "current_balance": 1850000}
  ],
  "categories": [
    {"name": "Makan & Minum", "type": "expense"},
    {"name": "Gaji", "type": "income"}
  ],
  "transactions": [
    {"date": "2025-01-05T12:30:00", "type": "expense", "amount": 25000, "admin_fee": 0, "wallet": "Dompet", "category": "Makan & Minum", "note": "Makan siang"},
    {"date": "2025-01-06T09:00:00", "type": "transfer", "amount": 100000, "admin_fee": 2500, "wallet": "BCA", "to_wallet": "Dompet", "note": "Tarik tunai"},
    {"date": "2025-01-07T10:00:00", "type": "reimburse_out", "amount": 50000, "admin_fee": 0, "wallet": "Dompet", "category": "Transportasi", "counterparty": "Raka", "reimburse_status": "pending", "note": "Taksi bersama"},
    {"date": "2025-01-10T08:00:00", "type": "income", "amount": 5000000, "admin_fee": 0, "wallet": "BCA", "category": "Gaji", "note": "Gaji Januari"}
  ],
  "ai_warnings": ["Contoh: satu baris tidak mencantumkan tahun sehingga diasumsikan 2025."]
}

Data yang perlu dikonversi:
"""
<tempel catatan keuanganmu di sini>
"""
```

### Skema `arta_import_v1`

| Field | Wajib | Keterangan |
| --- | --- | --- |
| `format` | tidak | Harus `arta_import_v1` jika diisi. |
| `wallets` | tidak | Daftar nama atau objek `{name, group, opening_balance, current_balance}`. `group`: `cash`, `ewallet`, atau `bank`. |
| `categories` | tidak | Daftar nama atau objek `{name, type}` dengan `type`: `expense` atau `income`. |
| `transactions` | ya | Daftar transaksi. |
| `ai_warnings` | tidak | Daftar catatan/asumsi dari AI yang ditampilkan di pratinjau. |

Field transaksi:

| Field | Wajib | Keterangan |
| --- | --- | --- |
| `date` | ya | ISO 8601 (`YYYY-MM-DD` / `YYYY-MM-DDTHH:MM:SS`) atau `DD/MM/YYYY`. |
| `type` | ya | `expense`, `income`, `transfer`, `reimburse_out`, `reimburse_in`, atau `adjustment`. |
| `amount` | ya | Bilangan bulat Rupiah. Positif kecuali `adjustment` (boleh negatif). |
| `wallet` | ya | Nama dompet sumber. `Cash`/`Tunai` dipetakan ke `Dompet`. |
| `to_wallet` | transfer | Wajib untuk `transfer`. |
| `category` | tidak | Nama kategori; tidak dipakai untuk `transfer` dan `adjustment`. |
| `admin_fee` | tidak | Bilangan bulat >= 0; hanya untuk `expense`, `transfer`, `reimburse_out`. |
| `note` | tidak | Catatan bebas. |
| `counterparty` | reimburse_out | Nama pihak yang di-reimburse. |
| `reimburse_status` | tidak | `pending` (default) atau `settled` untuk `reimburse_out`. |

CSV yang didukung memakai kolom hasil ekspor Arta:
`Tanggal,Tipe,Dompet,Dompet Tujuan,Kategori,Jumlah,Biaya Admin,Catatan,Status Reimburse`.
