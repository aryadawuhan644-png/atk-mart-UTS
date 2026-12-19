<?php

namespace App\Services;

use App\Models\Pesanan;
use App\Models\Voucher;
use App\Models\VoucherUsage;
use DomainException;

class VoucherService
{
    public function normalizeCode(string $kode): string
    {
        return strtoupper(trim($kode));
    }

    public function calculateDiscount(Voucher $voucher, int $subtotal): int
    {
        if ($subtotal <= 0) {
            return 0;
        }

        if ($voucher->jenis_diskon === Voucher::JENIS_PERSENTASE) {
            $diskon = (int) floor(($subtotal * (int) $voucher->nilai_diskon) / 100);
            if ($voucher->maksimal_potongan !== null && $voucher->maksimal_potongan > 0) {
                $diskon = min($diskon, (int) $voucher->maksimal_potongan);
            }
        } else {
            $diskon = (int) $voucher->nilai_diskon;
        }

        return max(0, min($diskon, $subtotal));
    }

    /**
     * Validasi voucher untuk preview (tanpa lock) atau di dalam transaksi checkout (dengan lockForUpdate).
     *
     * @return array{voucher: Voucher, diskon: int}
     */
    public function validateVoucher(string $kode, int $pelangganId, int $subtotal, bool $lockForUpdate = false): array
    {
        $normalized = $this->normalizeCode($kode);
        if ($normalized === '') {
            throw new DomainException('Kode voucher tidak boleh kosong.', 422);
        }

        $query = Voucher::where('kode', $normalized);
        if ($lockForUpdate) {
            $query->lockForUpdate();
        }
        $voucher = $query->first();

        if (!$voucher) {
            throw new DomainException('Kode voucher tidak ditemukan.', 422);
        }

        if (!$voucher->aktif) {
            throw new DomainException('Voucher sedang tidak aktif.', 422);
        }

        $now = now();
        if ($voucher->tanggal_mulai !== null && $now->lt($voucher->tanggal_mulai)) {
            throw new DomainException('Voucher belum berlaku.', 422);
        }

        if ($voucher->tanggal_berakhir !== null && $now->gt($voucher->tanggal_berakhir)) {
            throw new DomainException('Voucher sudah kedaluwarsa.', 422);
        }

        if ($subtotal < (int) $voucher->minimum_pembelian) {
            $minFormatted = number_format((int) $voucher->minimum_pembelian, 0, ',', '.');
            throw new DomainException("Minimum pembelian untuk voucher ini adalah Rp {$minFormatted}.", 422);
        }

        if ($voucher->kuota_total !== null && (int) $voucher->kuota_terpakai >= (int) $voucher->kuota_total) {
            throw new DomainException('Kuota voucher sudah habis.', 409);
        }

        $usageQuery = VoucherUsage::where('voucher_id', $voucher->id)
            ->where('pelanggan_id', $pelangganId)
            ->where('status', VoucherUsage::STATUS_DIGUNAKAN);
        if ($lockForUpdate) {
            $usageQuery->lockForUpdate();
        }
        $usedByBuyer = $usageQuery->count();

        if ($usedByBuyer >= (int) $voucher->batas_per_pembeli) {
            throw new DomainException('Anda sudah mencapai batas penggunaan voucher ini.', 409);
        }

        $diskon = $this->calculateDiscount($voucher, $subtotal);

        return [
            'voucher' => $voucher,
            'diskon' => $diskon,
        ];
    }

    public function recordUsage(Voucher $voucher, int $pelangganId, Pesanan $pesanan, int $diskon): VoucherUsage
    {
        $voucher->increment('kuota_terpakai');

        return VoucherUsage::create([
            'voucher_id' => $voucher->id,
            'pelanggan_id' => $pelangganId,
            'pesanan_id' => $pesanan->id,
            'kode_voucher' => $voucher->kode,
            'nilai_diskon' => $diskon,
            'status' => VoucherUsage::STATUS_DIGUNAKAN,
        ]);
    }

    public function releaseUsageForOrder(Pesanan $pesanan): void
    {
        $usage = VoucherUsage::where('pesanan_id', $pesanan->id)
            ->where('status', VoucherUsage::STATUS_DIGUNAKAN)
            ->lockForUpdate()
            ->first();

        if (!$usage) {
            return;
        }

        $usage->forceFill(['status' => VoucherUsage::STATUS_DIBATALKAN])->save();

        $voucher = Voucher::where('id', $usage->voucher_id)->lockForUpdate()->first();
        if ($voucher && (int) $voucher->kuota_terpakai > 0) {
            $voucher->decrement('kuota_terpakai');
        }
    }
}
