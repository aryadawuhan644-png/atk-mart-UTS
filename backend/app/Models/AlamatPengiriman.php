<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AlamatPengiriman extends Model
{
    use HasFactory;

    protected $table = 'alamat_pengiriman';

    protected $fillable = [
        'pelanggan_id',
        'label',
        'nama_penerima',
        'no_hp',
        'alamat_lengkap',
        'alamat_jalan',
        'nomor_rumah',
        'rt_rw',
        'patokan',
        'provinsi',
        'kode_provinsi',
        'kota',
        'kode_kota',
        'kecamatan',
        'kelurahan',
        'kode_kecamatan',
        'kode_kelurahan',
        'kode_pos',
        'rajaongkir_destination_id',
        'latitude',
        'longitude',
        'is_default',
    ];

    protected function casts(): array
    {
        return [
            'latitude' => 'float',
            'longitude' => 'float',
            'is_default' => 'boolean',
        ];
    }

    public function pelanggan(): BelongsTo
    {
        return $this->belongsTo(Pelanggan::class, 'pelanggan_id');
    }
}
