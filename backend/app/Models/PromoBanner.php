<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class PromoBanner extends Model
{
    use HasFactory;

    protected $table = 'promo_banners';

    protected $fillable = [
        'judul',
        'deskripsi',
        'gambar',
        'urutan',
        'aktif',
    ];

    protected $appends = ['gambar_url'];

    protected function casts(): array
    {
        return [
            'urutan' => 'integer',
            'aktif' => 'boolean',
        ];
    }

    public function getGambarUrlAttribute(): string
    {
        return asset('storage/' . ltrim((string) $this->gambar, '/'));
    }
}
