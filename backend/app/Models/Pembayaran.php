<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Pembayaran extends Model
{
    use HasFactory;

    public const MAX_ATTEMPTS = 3;

    public const STATUS_BELUM_DIBAYAR = 'belum_dibayar';
    public const STATUS_MENUNGGU_PEMBAYARAN = 'menunggu_pembayaran';
    public const STATUS_MENUNGGU_KONFIRMASI = 'menunggu_konfirmasi';
    public const STATUS_DIBAYAR = 'dibayar';
    public const STATUS_DITOLAK = 'ditolak';
    public const STATUS_KEDALUWARSA = 'kedaluwarsa';
    public const STATUS_GAGAL = 'gagal';

    protected $table = 'pembayaran';

    protected $fillable = [
        'pesanan_id',
        'metode_pembayaran_id',
        'referensi_transaksi',
        'midtrans_transaction_id',
        'kunci_idempoten',
        'nominal',
        'status',
        'jumlah_percobaan',
        'terkunci',
        'status_refund',
        'catatan_refund',
        'bukti_transfer_path',
        'catatan_pembeli',
        'alasan_penolakan',
        'qris_payload',
        'qris_url',
        'qris_expired_at',
        'va_bank',
        'va_number',
        'va_expired_at',
        'verified_by',
        'verified_at',
        'paid_at',
    ];

    protected $casts = [
        'nominal' => 'integer',
        'jumlah_percobaan' => 'integer',
        'terkunci' => 'boolean',
        'qris_expired_at' => 'datetime',
        'va_expired_at' => 'datetime',
        'verified_at' => 'datetime',
        'paid_at' => 'datetime',
    ];

    public function pesanan(): BelongsTo
    {
        return $this->belongsTo(Pesanan::class, 'pesanan_id', 'id');
    }

    public function metodePembayaran(): BelongsTo
    {
        return $this->belongsTo(MetodePembayaran::class, 'metode_pembayaran_id', 'id');
    }

    public function riwayat(): HasMany
    {
        return $this->hasMany(RiwayatPembayaran::class, 'pembayaran_id', 'id')->orderBy('created_at', 'desc');
    }

    public function refund(): HasOne
    {
        return $this->hasOne(Refund::class, 'pembayaran_id', 'id')->latestOfMany();
    }

    public function sisaPercobaan(): int
    {
        return max(0, self::MAX_ATTEMPTS - (int) $this->jumlah_percobaan);
    }
}
