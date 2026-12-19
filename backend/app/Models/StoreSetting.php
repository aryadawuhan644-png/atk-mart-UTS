<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class StoreSetting extends Model
{
    protected $table = 'store_settings';

    protected $fillable = [
        'nama_toko',
        'province_code',
        'province_name',
        'city_code',
        'city_name',
        'district_code',
        'district_name',
        'village_code',
        'village_name',
        'kode_pos',
        'alamat_jalan',
        'nomor_rumah',
        'rt_rw',
        'patokan',
        'alamat_lengkap',
        'latitude',
        'longitude',
        'max_delivery_distance_km',
        'rajaongkir_origin_id',
        'updated_by',
    ];

    protected $casts = [
        'latitude' => 'float',
        'longitude' => 'float',
        'max_delivery_distance_km' => 'float',
        'rajaongkir_origin_id' => 'integer',
    ];

    public function updater(): BelongsTo
    {
        return $this->belongsTo(User::class, 'updated_by');
    }

    /**
     * Ambil konfigurasi lokasi toko aktif (singleton record pertama).
     */
    public static function current(): ?self
    {
        return self::query()->orderBy('id')->first();
    }
}
