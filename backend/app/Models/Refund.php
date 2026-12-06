<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Refund extends Model
{
    use HasFactory;

    public const STATUS_BELUM_DIAJUKAN = 'belum_diajukan';
    public const STATUS_MENUNGGU_PERSETUJUAN = 'menunggu_persetujuan';
    public const STATUS_DIPROSES = 'diproses';
    public const STATUS_BERHASIL = 'berhasil';
    public const STATUS_DITOLAK = 'ditolak';

    protected $table = 'refunds';

    protected $fillable = [
        'pembayaran_id',
        'pesanan_id',
        'pelanggan_id',
        'nominal',
        'bank_tujuan',
        'nomor_rekening',
        'atas_nama',
        'alasan',
        'status',
        'alasan_penolakan',
        'referensi_transfer',
        'bukti_transfer_path',
        'diproses_oleh',
        'diproses_at',
        'selesai_at',
    ];

    protected $casts = [
        'nominal' => 'integer',
        'diproses_at' => 'datetime',
        'selesai_at' => 'datetime',
    ];

    public function pembayaran(): BelongsTo
    {
        return $this->belongsTo(Pembayaran::class, 'pembayaran_id', 'id');
    }

    public function pesanan(): BelongsTo
    {
        return $this->belongsTo(Pesanan::class, 'pesanan_id', 'id');
    }

    public function pelanggan(): BelongsTo
    {
        return $this->belongsTo(Pelanggan::class, 'pelanggan_id', 'id');
    }
}
