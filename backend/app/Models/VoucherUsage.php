<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class VoucherUsage extends Model
{
    use HasFactory;

    public const STATUS_DIGUNAKAN = 'digunakan';
    public const STATUS_DIBATALKAN = 'dibatalkan';

    protected $fillable = [
        'voucher_id',
        'pelanggan_id',
        'pesanan_id',
        'kode_voucher',
        'nilai_diskon',
        'status',
    ];

    protected function casts(): array
    {
        return [
            'voucher_id' => 'integer',
            'pelanggan_id' => 'integer',
            'pesanan_id' => 'integer',
            'nilai_diskon' => 'integer',
        ];
    }

    public function voucher(): BelongsTo
    {
        return $this->belongsTo(Voucher::class);
    }

    public function pelanggan(): BelongsTo
    {
        return $this->belongsTo(Pelanggan::class);
    }

    public function pesanan(): BelongsTo
    {
        return $this->belongsTo(Pesanan::class);
    }
}
