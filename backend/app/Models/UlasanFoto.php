<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class UlasanFoto extends Model
{
    use HasFactory;

    protected $table = 'ulasan_fotos';

    protected $fillable = [
        'ulasan_produk_id',
        'path',
    ];

    protected $appends = ['url'];

    public function getUrlAttribute(): string
    {
        return asset('storage/' . ltrim($this->path, '/'));
    }

    public function ulasan(): BelongsTo
    {
        return $this->belongsTo(UlasanProduk::class, 'ulasan_produk_id', 'id');
    }
}
