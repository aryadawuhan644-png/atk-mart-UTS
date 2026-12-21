<?php

namespace Database\Seeders;

use App\Models\MetodePembayaran;
use Illuminate\Database\Seeder;

class MetodePembayaranSeeder extends Seeder
{
    /**
     * Run the database seeds.
     */
    public function run(): void
    {
        $metodeList = [
            [
                'kode' => 'tunai_di_tempat',
                'nama' => 'Tunai di Tempat (COD)',
            ],
            [
                'kode' => 'transfer_manual',
                'nama' => 'Transfer Bank Manual',
            ],
            [
                'kode' => 'qris',
                'nama' => 'QRIS (Midtrans)',
            ],
        ];

        foreach ($metodeList as $item) {
            MetodePembayaran::updateOrCreate(
                ['kode' => $item['kode']],
                ['nama' => $item['nama']]
            );
        }
    }
}
