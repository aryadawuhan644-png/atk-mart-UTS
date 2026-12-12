<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class UlasanProduk extends Model
{
    use HasFactory;

    public const STATUS_DISETUJUI = 'disetujui';
    public const STATUS_DISEMBUNYIKAN = 'disembunyikan';

    protected $table = 'ulasan_produks';

    protected $fillable = [
        'produk_id',
        'pelanggan_id',
        'pesanan_id',
        'pesanan_detail_id',
        'rating',
        'komentar',
        'status_moderasi',
    ];

    protected function casts(): array
    {
        return [
            'produk_id' => 'integer',
            'pelanggan_id' => 'integer',
            'pesanan_id' => 'integer',
            'pesanan_detail_id' => 'integer',
            'rating' => 'integer',
        ];
    }

    public function produk(): BelongsTo
    {
        return $this->belongsTo(Produk::class, 'produk_id', 'id');
    }

    public function pelanggan(): BelongsTo
    {
        return $this->belongsTo(Pelanggan::class, 'pelanggan_id', 'id');
    }

    public function pesanan(): BelongsTo
    {
        return $this->belongsTo(Pesanan::class, 'pesanan_id', 'id');
    }

    public function pesananDetail(): BelongsTo
    {
        return $this->belongsTo(PesananDetail::class, 'pesanan_detail_id', 'id');
    }

    public function fotos(): HasMany
    {
        return $this->hasMany(UlasanFoto::class, 'ulasan_produk_id', 'id');
    }
}
