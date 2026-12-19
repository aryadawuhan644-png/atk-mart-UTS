<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Pesanan extends Model
{
    use HasFactory;

    protected $table = 'pesanan';

    protected $fillable = [
        'nomor_pesanan',
        'pelanggan_id',
        'nama_penerima',
        'alamat',
        'kota',
        'origin_alamat',
        'origin_kota',
        'wilayah_id',
        'kurir_id',
        'metode_pembayaran_id',
        'voucher_id',
        'kode_voucher',
        'subtotal',
        'diskon_voucher',
        'ongkos_kirim',
        'rajaongkir_origin_id',
        'rajaongkir_destination_id',
        'rajaongkir_courier',
        'rajaongkir_service',
        'estimasi_pengiriman',
        'berat_total',
        'latitude',
        'longitude',
        'total',
        'status',
        'status_pembayaran',
    ];

    protected $casts = [
        'subtotal' => 'integer',
        'diskon_voucher' => 'integer',
        'ongkos_kirim' => 'integer',
        'total' => 'integer',
    ];

    public function pelanggan(): BelongsTo
    {
        return $this->belongsTo(Pelanggan::class, 'pelanggan_id', 'id');
    }

    public function wilayah(): BelongsTo
    {
        return $this->belongsTo(WilayahAntar::class, 'wilayah_id', 'id');
    }

    public function wilayahAntar(): BelongsTo
    {
        return $this->wilayah();
    }

    public function kurir(): BelongsTo
    {
        return $this->belongsTo(Kurir::class, 'kurir_id', 'id');
    }

    public function metodePembayaran(): BelongsTo
    {
        return $this->belongsTo(MetodePembayaran::class, 'metode_pembayaran_id', 'id');
    }

    public function voucher(): BelongsTo
    {
        return $this->belongsTo(Voucher::class, 'voucher_id', 'id');
    }

    public function voucherUsage(): HasOne
    {
        return $this->hasOne(VoucherUsage::class, 'pesanan_id', 'id');
    }

    public function detail(): HasMany
    {
        return $this->hasMany(PesananDetail::class, 'pesanan_id', 'id');
    }

    public function riwayatStatus(): HasMany
    {
        return $this->hasMany(RiwayatStatusPesanan::class, 'pesanan_id', 'id')->orderBy('created_at', 'asc');
    }

    public function kunciIdempoten(): HasOne
    {
        return $this->hasOne(KunciIdempoten::class, 'pesanan_id', 'id');
    }

    public function pembayaran(): HasOne
    {
        return $this->hasOne(Pembayaran::class, 'pesanan_id', 'id');
    }

    public function riwayatPembayaran(): HasMany
    {
        return $this->hasMany(RiwayatPembayaran::class, 'pesanan_id', 'id')->orderBy('created_at', 'desc');
    }
}
