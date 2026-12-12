<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Voucher extends Model
{
    use HasFactory;

    public const JENIS_NOMINAL = 'nominal';
    public const JENIS_PERSENTASE = 'persentase';

    protected $fillable = [
        'kode',
        'nama',
        'deskripsi',
        'jenis_diskon',
        'nilai_diskon',
        'maksimal_potongan',
        'minimum_pembelian',
        'kuota_total',
        'kuota_terpakai',
        'batas_per_pembeli',
        'tanggal_mulai',
        'tanggal_berakhir',
        'aktif',
    ];

    protected function casts(): array
    {
        return [
            'nilai_diskon' => 'integer',
            'maksimal_potongan' => 'integer',
            'minimum_pembelian' => 'integer',
            'kuota_total' => 'integer',
            'kuota_terpakai' => 'integer',
            'batas_per_pembeli' => 'integer',
            'tanggal_mulai' => 'datetime',
            'tanggal_berakhir' => 'datetime',
            'aktif' => 'boolean',
        ];
    }

    public function usages(): HasMany
    {
        return $this->hasMany(VoucherUsage::class);
    }

    public function scopeAvailableForBuyer($query)
    {
        $now = now();

        return $query->where('aktif', true)
            ->where(function ($q) use ($now) {
                $q->whereNull('tanggal_mulai')->orWhere('tanggal_mulai', '<=', $now);
            })
            ->where(function ($q) use ($now) {
                $q->whereNull('tanggal_berakhir')->orWhere('tanggal_berakhir', '>=', $now);
            })
            ->where(function ($q) {
                $q->whereNull('kuota_total')->orWhereColumn('kuota_terpakai', '<', 'kuota_total');
            });
    }
}
