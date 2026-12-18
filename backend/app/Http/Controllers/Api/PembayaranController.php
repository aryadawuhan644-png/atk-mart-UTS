<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Pembayaran;
use App\Models\Pesanan;
use App\Models\Refund;
use App\Models\RiwayatPembayaran;
use App\Models\RiwayatStatusPesanan;
use App\Services\Payment\QrisGatewayInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Storage;
use RuntimeException;
use Symfony\Component\HttpFoundation\StreamedResponse;

class PembayaranController extends Controller
{
    public function __construct(
        private readonly QrisGatewayInterface $qrisGateway
    ) {
    }

    public static function formatPembayaran(Pembayaran $pembayaran, bool $withHistory = true): array
    {
        $data = [
            'id' => (int) $pembayaran->id,
            'pesanan_id' => (int) $pembayaran->pesanan_id,
            'nomor_pesanan' => $pembayaran->pesanan ? (string) $pembayaran->pesanan->nomor_pesanan : null,
            'status_pesanan' => $pembayaran->pesanan ? (string) $pembayaran->pesanan->status : null,
            'status_refund' => $pembayaran->status_refund,
            'refund' => $pembayaran->relationLoaded('refund') && $pembayaran->refund ? [
                'id' => (int) $pembayaran->refund->id,
                'nominal' => (int) $pembayaran->refund->nominal,
                'bank_tujuan' => (string) $pembayaran->refund->bank_tujuan,
                'nomor_rekening' => (string) $pembayaran->refund->nomor_rekening,
                'atas_nama' => (string) $pembayaran->refund->atas_nama,
                'alasan' => (string) $pembayaran->refund->alasan,
                'status' => (string) $pembayaran->refund->status,
                'alasan_penolakan' => $pembayaran->refund->alasan_penolakan,
                'referensi_transfer' => $pembayaran->refund->referensi_transfer,
                'created_at' => $pembayaran->refund->created_at?->toIso8601String(),
                'selesai_at' => $pembayaran->refund->selesai_at?->toIso8601String(),
            ] : null,
            'metode_pembayaran' => $pembayaran->metodePembayaran ? [
                'id' => (int) $pembayaran->metodePembayaran->id,
                'kode' => (string) $pembayaran->metodePembayaran->kode,
                'nama' => match ($pembayaran->metodePembayaran->kode) {
                    'transfer_manual', 'va' => 'Virtual Account',
                    'qris' => 'QRIS',
                    'cod', 'tunai_di_tempat' => 'COD',
                    default => (string) $pembayaran->metodePembayaran->nama,
                },
            ] : null,
            'referensi_transaksi' => (string) $pembayaran->referensi_transaksi,
            'midtrans_transaction_id' => $pembayaran->midtrans_transaction_id,
            'nominal' => (int) $pembayaran->nominal,
            'status' => (string) $pembayaran->status,
            'jumlah_percobaan' => (int) $pembayaran->jumlah_percobaan,
            'maksimal_percobaan' => Pembayaran::MAX_ATTEMPTS,
            'sisa_percobaan' => $pembayaran->sisaPercobaan(),
            'terkunci' => (bool) $pembayaran->terkunci,
            'ada_bukti_transfer' => !empty($pembayaran->bukti_transfer_path),
            'catatan_pembeli' => $pembayaran->catatan_pembeli,
            'alasan_penolakan' => $pembayaran->alasan_penolakan,
            'qris_payload' => $pembayaran->qris_payload,
            'qris_url' => $pembayaran->qris_url,
            'qris_expired_at' => $pembayaran->qris_expired_at?->toIso8601String(),
            'va_bank' => $pembayaran->va_bank,
            'va_number' => $pembayaran->va_number,
            'va_expired_at' => $pembayaran->va_expired_at?->toIso8601String(),
            'available_va_banks' => ['bca', 'bni', 'bri', 'cimb', 'permata'],
            'verified_at' => $pembayaran->verified_at?->toIso8601String(),
            'paid_at' => $pembayaran->paid_at?->toIso8601String(),
            'created_at' => $pembayaran->created_at?->toIso8601String(),
        ];

        if ($withHistory) {
            $data['riwayat'] = $pembayaran->riwayat->map(fn (RiwayatPembayaran $r) => [
                'id' => (int) $r->id,
                'percobaan_ke' => (int) $r->percobaan_ke,
                'aksi' => (string) $r->aksi,
                'status_lama' => $r->status_lama,
                'status_baru' => (string) $r->status_baru,
                'aktor' => (string) $r->aktor,
                'catatan' => $r->catatan,
                'created_at' => $r->created_at?->toIso8601String(),
            ])->values()->all();
        }

        return $data;
    }

    public function rekening(): JsonResponse
    {
        return response()->json([
            'status' => 'sukses',
            'data' => [
                'rekening' => config('payment.bank_accounts', []),
                'qris_configured' => $this->qrisGateway->isConfigured(),
            ],
        ]);
    }

    public function show(Request $request, int $pesananId): JsonResponse
    {
        $pesanan = $this->findAuthorizedPesanan($request, $pesananId);
        if ($pesanan instanceof JsonResponse) {
            return $pesanan;
        }

        $pembayaran = Pembayaran::with(['metodePembayaran', 'pesanan', 'riwayat', 'refund'])
            ->where('pesanan_id', $pesanan->id)
            ->first();

        if (!$pembayaran) {
            return response()->json(['status' => 'gagal', 'message' => 'Data pembayaran tidak ditemukan.'], 404);
        }

        return response()->json([
            'status' => 'sukses',
            'data' => self::formatPembayaran($pembayaran),
        ]);
    }

    public function uploadBukti(Request $request, int $pesananId): JsonResponse
    {
        $pesanan = $this->findAuthorizedPesanan($request, $pesananId);
        if ($pesanan instanceof JsonResponse) {
            return $pesanan;
        }

        $request->validate([
            'bukti' => ['required', 'file', 'mimes:jpg,jpeg,png,webp,pdf', 'max:2048'],
            'catatan' => ['nullable', 'string', 'max:500'],
        ]);

        return DB::transaction(function () use ($request, $pesanan) {
            $pembayaran = Pembayaran::where('pesanan_id', $pesanan->id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Data pembayaran tidak ditemukan.'], 404);
            }

            if ($pesanan->status === 'dibatalkan') {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pesanan sudah dibatalkan dan tidak dapat dibayar.',
                ], 422);
            }

            if ($pembayaran->terkunci || $pembayaran->jumlah_percobaan >= Pembayaran::MAX_ATTEMPTS) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pembayaran terkunci karena telah mencapai batas maksimal 3 kali percobaan.',
                ], 423);
            }

            if ($pembayaran->status === Pembayaran::STATUS_DIBAYAR) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pesanan ini sudah dibayar.',
                ], 422);
            }

            $path = Storage::disk('local')->putFile('bukti_transfer', $request->file('bukti'));
            $statusLama = $pembayaran->status;

            $pembayaran->update([
                'bukti_transfer_path' => $path,
                'catatan_pembeli' => $request->input('catatan', $pembayaran->catatan_pembeli),
                'alasan_penolakan' => null,
            ]);

            RiwayatPembayaran::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pesanan->id,
                'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                'aksi' => 'upload_bukti',
                'status_lama' => $statusLama,
                'status_baru' => $pembayaran->status,
                'aktor' => 'pembeli',
                'catatan' => 'Pembeli mengunggah bukti transfer.',
            ]);

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'message' => 'Bukti transfer berhasil diunggah.',
                'data' => self::formatPembayaran($pembayaran),
            ]);
        });
    }

    public function konfirmasi(Request $request, int $pesananId): JsonResponse
    {
        $pesanan = $this->findAuthorizedPesanan($request, $pesananId);
        if ($pesanan instanceof JsonResponse) {
            return $pesanan;
        }

        return DB::transaction(function () use ($request, $pesanan) {
            $pembayaran = Pembayaran::where('pesanan_id', $pesanan->id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Data pembayaran tidak ditemukan.'], 404);
            }

            if ($pesanan->status === 'dibatalkan') {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pesanan sudah dibatalkan dan tidak dapat dibayar.',
                ], 422);
            }

            if ($pembayaran->terkunci || $pembayaran->jumlah_percobaan >= Pembayaran::MAX_ATTEMPTS) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pembayaran terkunci karena telah mencapai batas maksimal 3 kali percobaan.',
                ], 423);
            }

            if ($pembayaran->status === Pembayaran::STATUS_DIBAYAR) {
                return response()->json(['status' => 'gagal', 'message' => 'Pesanan sudah dibayar.'], 422);
            }

            if ($pembayaran->status === Pembayaran::STATUS_MENUNGGU_KONFIRMASI) {
                return response()->json(['status' => 'gagal', 'message' => 'Pembayaran sedang menunggu konfirmasi pengelola.'], 422);
            }

            if (empty($pembayaran->bukti_transfer_path)) {
                return response()->json(['status' => 'gagal', 'message' => 'Unggah bukti transfer terlebih dahulu.'], 422);
            }

            $statusLama = $pembayaran->status;
            $pembayaran->update([
                'status' => Pembayaran::STATUS_MENUNGGU_KONFIRMASI,
                'catatan_pembeli' => $request->input('catatan', $pembayaran->catatan_pembeli),
            ]);

            $pesanan->update(['status_pembayaran' => Pembayaran::STATUS_MENUNGGU_KONFIRMASI]);

            RiwayatPembayaran::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pesanan->id,
                'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                'aksi' => 'konfirmasi',
                'status_lama' => $statusLama,
                'status_baru' => Pembayaran::STATUS_MENUNGGU_KONFIRMASI,
                'aktor' => 'pembeli',
                'catatan' => $request->input('catatan', 'Pembeli mengonfirmasi pembayaran transfer manual.'),
            ]);

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'message' => 'Konfirmasi pembayaran dikirim. Menunggu verifikasi pengelola.',
                'data' => self::formatPembayaran($pembayaran),
            ]);
        });
    }

    public function createQris(Request $request, int $pesananId): JsonResponse
    {
        $pesanan = $this->findAuthorizedPesanan($request, $pesananId);
        if ($pesanan instanceof JsonResponse) {
            return $pesanan;
        }

        if (!$this->qrisGateway->isConfigured()) {
            return response()->json([
                'status' => 'gagal',
                'message' => 'Kredensial QRIS payment gateway belum dikonfigurasi pada server.',
            ], 503);
        }

        $idempotencyKey = trim((string) $request->header('X-Kunci-Idempoten', ''));

        return DB::transaction(function () use ($pesanan, $idempotencyKey) {
            $pembayaran = Pembayaran::where('pesanan_id', $pesanan->id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Data pembayaran tidak ditemukan.'], 404);
            }

            if ($pesanan->status === 'dibatalkan') {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pesanan sudah dibatalkan dan tidak dapat dibayar.',
                ], 422);
            }

            if ($pembayaran->terkunci || $pembayaran->jumlah_percobaan >= Pembayaran::MAX_ATTEMPTS) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pembayaran terkunci karena telah mencapai batas maksimal 3 kali percobaan.',
                ], 423);
            }

            if ($pembayaran->status === Pembayaran::STATUS_DIBAYAR) {
                return response()->json(['status' => 'gagal', 'message' => 'Pesanan sudah dibayar.'], 422);
            }

            if ($idempotencyKey !== '' && $pembayaran->kunci_idempoten === $idempotencyKey && !empty($pembayaran->qris_payload)
                && (!$pembayaran->qris_expired_at || $pembayaran->qris_expired_at->isFuture())) {
                $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat', 'refund']);
                return response()->json([
                    'status' => 'sukses',
                    'data' => self::formatPembayaran($pembayaran),
                ]);
            }

            $attemptOrderId = $pesanan->nomor_pesanan . '-QR' . ((int) $pembayaran->jumlah_percobaan + 1);
            if ($pembayaran->referensi_transaksi === $attemptOrderId && $pembayaran->qris_expired_at && $pembayaran->qris_expired_at->isPast()) {
                $attemptOrderId .= '-' . time();
            }

            try {
                $qris = $this->qrisGateway->createQrisCharge(
                    $attemptOrderId,
                    (int) $pembayaran->nominal,
                    ['name' => $pesanan->nama_penerima]
                );
            } catch (RuntimeException $e) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => $e->getMessage(),
                ], 503);
            }

            $statusLama = $pembayaran->status;
            $pembayaran->update([
                'referensi_transaksi' => $qris['referensi_transaksi'],
                'midtrans_transaction_id' => $qris['midtrans_transaction_id'] ?? $pembayaran->midtrans_transaction_id,
                'kunci_idempoten' => $idempotencyKey !== '' ? $idempotencyKey : $pembayaran->kunci_idempoten,
                'status' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                'qris_payload' => $qris['qris_payload'],
                'qris_url' => $qris['qris_url'],
                'qris_expired_at' => $qris['expired_at'],
            ]);

            $pesanan->update(['status_pembayaran' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN]);

            RiwayatPembayaran::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pesanan->id,
                'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                'aksi' => 'qris_dibuat',
                'status_lama' => $statusLama,
                'status_baru' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                'aktor' => 'sistem',
                'catatan' => 'Transaksi QRIS dibuat dengan referensi ' . $qris['referensi_transaksi'],
            ]);

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'data' => self::formatPembayaran($pembayaran),
            ]);
        });
    }

    public function createVa(Request $request, int $pesananId): JsonResponse
    {
        $pesanan = $this->findAuthorizedPesanan($request, $pesananId);
        if ($pesanan instanceof JsonResponse) {
            return $pesanan;
        }

        $request->validate([
            'bank' => ['required', 'in:bca,bni,bri,cimb,permata'],
        ]);

        if (!$this->qrisGateway->isConfigured()) {
            return response()->json([
                'status' => 'gagal',
                'message' => 'Kredensial Midtrans belum dikonfigurasi pada server.',
            ], 503);
        }

        $bank = strtolower((string) $request->input('bank'));
        $idempotencyKey = trim((string) $request->header('X-Kunci-Idempoten', ''));

        return DB::transaction(function () use ($pesanan, $bank, $idempotencyKey) {
            $pembayaran = Pembayaran::where('pesanan_id', $pesanan->id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Data pembayaran tidak ditemukan.'], 404);
            }

            if ($pesanan->status === 'dibatalkan') {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pesanan sudah dibatalkan dan tidak dapat dibayar.',
                ], 422);
            }

            if ($pembayaran->terkunci || $pembayaran->jumlah_percobaan >= Pembayaran::MAX_ATTEMPTS) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pembayaran terkunci karena telah mencapai batas maksimal 3 kali percobaan.',
                ], 423);
            }

            if ($pembayaran->status === Pembayaran::STATUS_DIBAYAR) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pesanan sudah dibayar.',
                ], 422);
            }

            if ($idempotencyKey !== '' && $pembayaran->kunci_idempoten === $idempotencyKey && !empty($pembayaran->va_number)) {
                $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);
                return response()->json([
                    'status' => 'sukses',
                    'data' => self::formatPembayaran($pembayaran),
                ]);
            }

            $attemptOrderId = $pesanan->nomor_pesanan . '-VA' . ((int) $pembayaran->jumlah_percobaan + 1);

            try {
                $va = $this->qrisGateway->createVaCharge(
                    $attemptOrderId,
                    (int) $pembayaran->nominal,
                    $bank,
                    ['name' => $pesanan->nama_penerima]
                );
            } catch (RuntimeException $e) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => $e->getMessage(),
                ], 503);
            }

            $statusLama = $pembayaran->status;
            $pembayaran->update([
                'referensi_transaksi' => $va['referensi_transaksi'],
                'midtrans_transaction_id' => $va['midtrans_transaction_id'],
                'kunci_idempoten' => $idempotencyKey !== '' ? $idempotencyKey : $pembayaran->kunci_idempoten,
                'status' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                'va_bank' => $va['va_bank'],
                'va_number' => $va['va_number'],
                'va_expired_at' => $va['expired_at'],
            ]);

            $pesanan->update(['status_pembayaran' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN]);

            RiwayatPembayaran::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pesanan->id,
                'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                'aksi' => 'va_dibuat',
                'status_lama' => $statusLama,
                'status_baru' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                'aktor' => 'sistem',
                'catatan' => "Virtual Account {$va['va_bank']} dibuat ({$va['va_number']}).",
            ]);

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'data' => self::formatPembayaran($pembayaran),
            ]);
        });
    }

    public function syncStatus(Request $request, int $pesananId): JsonResponse
    {
        $pesanan = $this->findAuthorizedPesanan($request, $pesananId);
        if ($pesanan instanceof JsonResponse) {
            return $pesanan;
        }

        if (!$this->qrisGateway->isConfigured()) {
            return response()->json([
                'status' => 'gagal',
                'message' => 'Kredensial Midtrans belum dikonfigurasi pada server.',
            ], 503);
        }

        $pembayaran = Pembayaran::where('pesanan_id', $pesanan->id)->first();
        if (!$pembayaran || empty($pembayaran->referensi_transaksi)) {
            return response()->json(['status' => 'gagal', 'message' => 'Referensi transaksi tidak ditemukan.'], 404);
        }

        try {
            $statusData = $this->qrisGateway->getTransactionStatus($pembayaran->referensi_transaksi);
        } catch (RuntimeException $e) {
            return response()->json(['status' => 'gagal', 'message' => $e->getMessage()], 503);
        }

        $transactionStatus = strtolower((string) ($statusData['transaction_status'] ?? ''));
        $grossAmount = (int) round((float) ($statusData['gross_amount'] ?? 0));
        $orderId = (string) ($statusData['order_id'] ?? $pembayaran->referensi_transaksi);

        if ($orderId !== $pembayaran->referensi_transaksi) {
            return response()->json(['status' => 'gagal', 'message' => 'Order ID tidak sesuai.'], 422);
        }

        if ((int) $pembayaran->nominal !== $grossAmount) {
            return response()->json(['status' => 'gagal', 'message' => 'Nominal pembayaran tidak sesuai.'], 422);
        }

        if (!empty($pembayaran->midtrans_transaction_id) && !empty($statusData['transaction_id'])
            && $pembayaran->midtrans_transaction_id !== (string) $statusData['transaction_id']) {
            return response()->json(['status' => 'gagal', 'message' => 'Transaction ID tidak sesuai.'], 422);
        }

        return DB::transaction(function () use ($pembayaran, $transactionStatus, $statusData) {
            $locked = Pembayaran::with('pesanan')->where('id', $pembayaran->id)->lockForUpdate()->firstOrFail();
            if ($locked->status === Pembayaran::STATUS_DIBAYAR) {
                if ($locked->pesanan && $locked->pesanan->status === 'menunggu_pembayaran') {
                    $locked->pesanan->update([
                        'status' => 'menunggu_konfirmasi',
                        'status_pembayaran' => Pembayaran::STATUS_DIBAYAR,
                    ]);
                    RiwayatStatusPesanan::create([
                        'pesanan_id' => $locked->pesanan->id,
                        'status_lama' => 'menunggu_pembayaran',
                        'status_baru' => 'menunggu_konfirmasi',
                        'aktor' => 'sistem',
                        'catatan' => 'Rekonsiliasi status pesanan setelah pembayaran Midtrans terverifikasi.',
                    ]);
                }
                $locked->load(['metodePembayaran', 'pesanan', 'riwayat']);
                return response()->json(['status' => 'sukses', 'data' => self::formatPembayaran($locked)]);
            }

            $statusLama = $locked->status;
            if (in_array($transactionStatus, ['settlement', 'capture'], true)) {
                $locked->update([
                    'status' => Pembayaran::STATUS_DIBAYAR,
                    'paid_at' => now(),
                ]);
                if ($locked->pesanan) {
                    $pesananUpdates = ['status_pembayaran' => Pembayaran::STATUS_DIBAYAR];
                    if ($locked->pesanan->status === 'menunggu_pembayaran') {
                        $pesananUpdates['status'] = 'menunggu_konfirmasi';
                        RiwayatStatusPesanan::create([
                            'pesanan_id' => $locked->pesanan->id,
                            'status_lama' => 'menunggu_pembayaran',
                            'status_baru' => 'menunggu_konfirmasi',
                            'aktor' => 'sistem',
                            'catatan' => 'Pembayaran Midtrans berhasil diverifikasi.',
                        ]);
                    }
                    $locked->pesanan->update($pesananUpdates);
                }

                RiwayatPembayaran::create([
                    'pembayaran_id' => $locked->id,
                    'pesanan_id' => $locked->pesanan_id,
                    'percobaan_ke' => (int) $locked->jumlah_percobaan + 1,
                    'aksi' => 'sync_dibayar',
                    'status_lama' => $statusLama,
                    'status_baru' => Pembayaran::STATUS_DIBAYAR,
                    'aktor' => 'sistem',
                    'catatan' => 'Status pembayaran disinkronkan dari Midtrans Get Status API.',
                    'metadata' => $statusData,
                ]);

                if ($statusLama !== Pembayaran::STATUS_DIBAYAR && $locked->pesanan) {
                    $payEvent = new \App\Events\PaymentConfirmed(
                        pembayaranId: (int) $locked->id,
                        pesananId: (int) $locked->pesanan_id,
                        nomorPesanan: (string) $locked->pesanan->nomor_pesanan,
                        pelangganId: (int) $locked->pesanan->pelanggan_id,
                        nominal: (int) $locked->nominal,
                        metodePembayaran: (string) ($locked->metodePembayaran?->kode ?? 'qris'),
                        aktor: 'sistem',
                    );
                    event($payEvent);
                    if (isset($pesananUpdates['status']) && $pesananUpdates['status'] === 'menunggu_konfirmasi') {
                        $statusEvent = new \App\Events\OrderStatusChanged(
                            pesananId: (int) $locked->pesanan->id,
                            nomorPesanan: (string) $locked->pesanan->nomor_pesanan,
                            pelangganId: (int) $locked->pesanan->pelanggan_id,
                            statusLama: 'menunggu_pembayaran',
                            statusBaru: 'menunggu_konfirmasi',
                            aktor: 'sistem',
                            catatan: 'Pembayaran Midtrans berhasil diverifikasi.',
                        );
                        event($statusEvent);
                    }
                }
            } elseif (in_array($transactionStatus, ['expire', 'deny', 'cancel', 'failure'], true)) {
                $percobaanBaru = (int) $locked->jumlah_percobaan + 1;
                $terkunci = $percobaanBaru >= Pembayaran::MAX_ATTEMPTS;
                $statusBaru = $terkunci
                    ? Pembayaran::STATUS_GAGAL
                    : ($transactionStatus === 'expire' ? Pembayaran::STATUS_KEDALUWARSA : Pembayaran::STATUS_DITOLAK);

                $locked->update([
                    'jumlah_percobaan' => $percobaanBaru,
                    'terkunci' => $terkunci,
                    'status' => $statusBaru,
                ]);
                $locked->pesanan?->update(['status_pembayaran' => $statusBaru]);

                RiwayatPembayaran::create([
                    'pembayaran_id' => $locked->id,
                    'pesanan_id' => $locked->pesanan_id,
                    'percobaan_ke' => $percobaanBaru,
                    'aksi' => "sync_{$transactionStatus}",
                    'status_lama' => $statusLama,
                    'status_baru' => $statusBaru,
                    'aktor' => 'sistem',
                    'catatan' => "Sinkronisasi Midtrans status {$transactionStatus}.",
                    'metadata' => $statusData,
                ]);
            }

            $locked->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'data' => self::formatPembayaran($locked),
            ]);
        });
    }

    public function webhookQris(Request $request): JsonResponse
    {
        $payload = $request->all();
        $headerSignature = $request->header('X-Signature');
        $orderId = (string) ($payload['order_id'] ?? '');
        $transactionStatus = strtolower((string) ($payload['transaction_status'] ?? ''));
        $fraudStatus = strtolower((string) ($payload['fraud_status'] ?? ''));
        $grossAmount = (int) round((float) ($payload['gross_amount'] ?? 0));

        $signatureValid = $this->qrisGateway->verifyWebhookSignature($payload, $headerSignature);
        Log::info('Midtrans webhook received', [
            'order_id' => $orderId,
            'transaction_status' => $transactionStatus,
            'fraud_status' => $fraudStatus !== '' ? $fraudStatus : null,
            'gross_amount' => $grossAmount,
            'payment_type' => $payload['payment_type'] ?? null,
            'signature_valid' => $signatureValid,
        ]);

        if (!$signatureValid) {
            return response()->json(['status' => 'gagal', 'message' => 'Signature webhook tidak valid.'], 401);
        }

        if ($orderId === '' || $transactionStatus === '') {
            return response()->json(['status' => 'gagal', 'message' => 'Payload webhook tidak lengkap.'], 422);
        }

        return DB::transaction(function () use ($orderId, $transactionStatus, $fraudStatus, $grossAmount, $payload) {
            $pembayaran = Pembayaran::where('referensi_transaksi', $orderId)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Referensi transaksi tidak ditemukan.'], 404);
            }

            if ((int) $pembayaran->nominal !== $grossAmount) {
                return response()->json(['status' => 'gagal', 'message' => 'Nominal pembayaran tidak sesuai.'], 422);
            }

            // Idempotency: cegah webhook duplikat menghitung percobaan ulang
            $effectiveStatus = $transactionStatus;
            if ($transactionStatus === 'capture' && $fraudStatus === 'challenge') {
                $effectiveStatus = 'challenge';
            } elseif ($fraudStatus === 'deny' && in_array($transactionStatus, ['capture', 'settlement'], true)) {
                $effectiveStatus = 'deny';
            }

            $webhookKey = $fraudStatus !== ''
                ? "webhook:{$orderId}:{$transactionStatus}:{$fraudStatus}"
                : "webhook:{$orderId}:{$transactionStatus}";
            $alreadyProcessed = RiwayatPembayaran::where('pembayaran_id', $pembayaran->id)
                ->where('aksi', $webhookKey)
                ->exists();

            if ($alreadyProcessed || $pembayaran->status === Pembayaran::STATUS_DIBAYAR) {
                return response()->json(['status' => 'sukses', 'message' => 'Webhook sudah diproses sebelumnya.']);
            }

            $statusLama = $pembayaran->status;
            $pesanan = $pembayaran->pesanan;

            if (in_array($effectiveStatus, ['settlement', 'capture'], true)) {
                if ($pesanan && $pesanan->status === 'dibatalkan') {
                    $pembayaran->update([
                        'status' => Pembayaran::STATUS_DIBAYAR,
                        'paid_at' => now(),
                        'status_refund' => $pembayaran->status_refund ?? Refund::STATUS_BELUM_DIAJUKAN,
                        'catatan_refund' => 'Pembayaran terlambat diterima setelah pesanan dibatalkan.',
                    ]);
                    $pesanan->update(['status_pembayaran' => Pembayaran::STATUS_DIBAYAR]);

                    RiwayatPembayaran::create([
                        'pembayaran_id' => $pembayaran->id,
                        'pesanan_id' => $pembayaran->pesanan_id,
                        'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                        'aksi' => $webhookKey,
                        'status_lama' => $statusLama,
                        'status_baru' => Pembayaran::STATUS_DIBAYAR,
                        'aktor' => 'webhook',
                        'catatan' => 'Pembayaran terlambat diterima pada pesanan DIBATALKAN. Menunggu refund.',
                        'metadata' => $payload,
                    ]);

                    return response()->json(['status' => 'sukses']);
                }

                $pembayaran->update([
                    'status' => Pembayaran::STATUS_DIBAYAR,
                    'paid_at' => now(),
                ]);
                if ($pesanan) {
                    $pesananUpdates = ['status_pembayaran' => Pembayaran::STATUS_DIBAYAR];
                    if ($pesanan->status === 'menunggu_pembayaran') {
                        $pesananUpdates['status'] = 'menunggu_konfirmasi';
                        RiwayatStatusPesanan::create([
                            'pesanan_id' => $pesanan->id,
                            'status_lama' => 'menunggu_pembayaran',
                            'status_baru' => 'menunggu_konfirmasi',
                            'aktor' => 'webhook',
                            'catatan' => 'Pembayaran Midtrans berhasil diverifikasi.',
                        ]);
                    }
                    $pesanan->update($pesananUpdates);
                }

                RiwayatPembayaran::create([
                    'pembayaran_id' => $pembayaran->id,
                    'pesanan_id' => $pembayaran->pesanan_id,
                    'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                    'aksi' => $webhookKey,
                    'status_lama' => $statusLama,
                    'status_baru' => Pembayaran::STATUS_DIBAYAR,
                    'aktor' => 'webhook',
                    'catatan' => 'Pembayaran QRIS berhasil diverifikasi.',
                    'metadata' => $payload,
                ]);

                if ($statusLama !== Pembayaran::STATUS_DIBAYAR && $pesanan) {
                    $payEvent = new \App\Events\PaymentConfirmed(
                        pembayaranId: (int) $pembayaran->id,
                        pesananId: (int) $pembayaran->pesanan_id,
                        nomorPesanan: (string) $pesanan->nomor_pesanan,
                        pelangganId: (int) $pesanan->pelanggan_id,
                        nominal: (int) $pembayaran->nominal,
                        metodePembayaran: (string) ($pembayaran->metodePembayaran?->kode ?? 'qris'),
                        aktor: 'webhook',
                    );
                    event($payEvent);
                    if (isset($pesananUpdates['status']) && $pesananUpdates['status'] === 'menunggu_konfirmasi') {
                        $statusEvent = new \App\Events\OrderStatusChanged(
                            pesananId: (int) $pesanan->id,
                            nomorPesanan: (string) $pesanan->nomor_pesanan,
                            pelangganId: (int) $pesanan->pelanggan_id,
                            statusLama: 'menunggu_pembayaran',
                            statusBaru: 'menunggu_konfirmasi',
                            aktor: 'webhook',
                            catatan: 'Pembayaran Midtrans berhasil diverifikasi.',
                        );
                        event($statusEvent);
                    }
                }
            } elseif (in_array($effectiveStatus, ['pending', 'challenge'], true)) {
                RiwayatPembayaran::create([
                    'pembayaran_id' => $pembayaran->id,
                    'pesanan_id' => $pembayaran->pesanan_id,
                    'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                    'aksi' => $webhookKey,
                    'status_lama' => $statusLama,
                    'status_baru' => $pembayaran->status,
                    'aktor' => 'webhook',
                    'catatan' => $effectiveStatus === 'challenge'
                        ? 'Transaksi Midtrans dalam status fraud challenge (menunggu review).'
                        : 'Notifikasi Midtrans status pending diterima.',
                    'metadata' => $payload,
                ]);
            } elseif (in_array($effectiveStatus, ['expire', 'deny', 'cancel', 'failure'], true)) {
                $percobaanBaru = (int) $pembayaran->jumlah_percobaan + 1;
                $terkunci = $percobaanBaru >= Pembayaran::MAX_ATTEMPTS;
                $statusBaru = $terkunci
                    ? Pembayaran::STATUS_GAGAL
                    : ($effectiveStatus === 'expire' ? Pembayaran::STATUS_KEDALUWARSA : Pembayaran::STATUS_DITOLAK);

                $pembayaran->update([
                    'jumlah_percobaan' => $percobaanBaru,
                    'terkunci' => $terkunci,
                    'status' => $statusBaru,
                    'alasan_penolakan' => $effectiveStatus === 'expire' ? 'QRIS kedaluwarsa.' : 'Pembayaran QRIS gagal/dibatalkan.',
                ]);
                $pesanan?->update(['status_pembayaran' => $statusBaru]);

                RiwayatPembayaran::create([
                    'pembayaran_id' => $pembayaran->id,
                    'pesanan_id' => $pembayaran->pesanan_id,
                    'percobaan_ke' => $percobaanBaru,
                    'aksi' => $webhookKey,
                    'status_lama' => $statusLama,
                    'status_baru' => $statusBaru,
                    'aktor' => 'webhook',
                    'catatan' => $terkunci
                        ? 'Pembayaran dikunci setelah 3 kali kegagalan.'
                        : "Webhook QRIS status {$effectiveStatus}.",
                    'metadata' => $payload,
                ]);
            }

            return response()->json(['status' => 'sukses']);
        });
    }

    public function adminIndex(Request $request): JsonResponse
    {
        if ((string) $request->attributes->get('auth_role', 'pembeli') !== 'pengelola') {
            return response()->json(['status' => 'gagal', 'message' => 'Akses khusus pengelola.'], 403);
        }

        $query = Pembayaran::with(['metodePembayaran', 'pesanan', 'riwayat'])
            ->orderBy('updated_at', 'desc');

        if ($request->filled('status')) {
            $query->where('status', (string) $request->query('status'));
        }

        $items = $query->get()->map(fn (Pembayaran $p) => self::formatPembayaran($p))->values()->all();

        return response()->json([
            'status' => 'sukses',
            'data' => $items,
        ]);
    }

    public function verifikasi(Request $request, int $id): JsonResponse
    {
        if ((string) $request->attributes->get('auth_role', 'pembeli') !== 'pengelola') {
            return response()->json(['status' => 'gagal', 'message' => 'Akses khusus pengelola.'], 403);
        }

        $request->validate([
            'aksi' => ['required', 'in:setuju,tolak'],
            'alasan' => ['required_if:aksi,tolak', 'nullable', 'string', 'max:500'],
        ]);

        $adminId = (int) $request->attributes->get('pelanggan_id', 0);

        return DB::transaction(function () use ($request, $id, $adminId) {
            $pembayaran = Pembayaran::with('pesanan')->where('id', $id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Pembayaran tidak ditemukan.'], 404);
            }

            if ($pembayaran->status === Pembayaran::STATUS_DIBAYAR) {
                return response()->json(['status' => 'gagal', 'message' => 'Pembayaran sudah disetujui sebelumnya.'], 422);
            }

            $statusLama = $pembayaran->status;
            $aksi = (string) $request->input('aksi');

            if ($aksi === 'setuju') {
                $pembayaran->update([
                    'status' => Pembayaran::STATUS_DIBAYAR,
                    'alasan_penolakan' => null,
                    'verified_by' => $adminId ?: null,
                    'verified_at' => now(),
                    'paid_at' => now(),
                ]);
                $pembayaran->pesanan?->update(['status_pembayaran' => Pembayaran::STATUS_DIBAYAR]);

                RiwayatPembayaran::create([
                    'pembayaran_id' => $pembayaran->id,
                    'pesanan_id' => $pembayaran->pesanan_id,
                    'percobaan_ke' => (int) $pembayaran->jumlah_percobaan + 1,
                    'aksi' => 'disetujui',
                    'status_lama' => $statusLama,
                    'status_baru' => Pembayaran::STATUS_DIBAYAR,
                    'aktor' => 'pengelola',
                    'catatan' => 'Bukti transfer disetujui oleh pengelola.',
                ]);

                if ($statusLama !== Pembayaran::STATUS_DIBAYAR && $pembayaran->pesanan) {
                    $payEvent = new \App\Events\PaymentConfirmed(
                        pembayaranId: (int) $pembayaran->id,
                        pesananId: (int) $pembayaran->pesanan_id,
                        nomorPesanan: (string) $pembayaran->pesanan->nomor_pesanan,
                        pelangganId: (int) $pembayaran->pesanan->pelanggan_id,
                        nominal: (int) $pembayaran->nominal,
                        metodePembayaran: (string) ($pembayaran->metodePembayaran?->kode ?? 'transfer_manual'),
                        aktor: 'pengelola',
                    );
                    event($payEvent);
                }
            } else {
                $percobaanBaru = (int) $pembayaran->jumlah_percobaan + 1;
                $terkunci = $percobaanBaru >= Pembayaran::MAX_ATTEMPTS;
                $statusBaru = $terkunci ? Pembayaran::STATUS_GAGAL : Pembayaran::STATUS_DITOLAK;

                $pembayaran->update([
                    'jumlah_percobaan' => $percobaanBaru,
                    'terkunci' => $terkunci,
                    'status' => $statusBaru,
                    'alasan_penolakan' => (string) $request->input('alasan'),
                    'verified_by' => $adminId ?: null,
                    'verified_at' => now(),
                ]);
                $pembayaran->pesanan?->update(['status_pembayaran' => $statusBaru]);

                RiwayatPembayaran::create([
                    'pembayaran_id' => $pembayaran->id,
                    'pesanan_id' => $pembayaran->pesanan_id,
                    'percobaan_ke' => $percobaanBaru,
                    'aksi' => $terkunci ? 'terkunci' : 'ditolak',
                    'status_lama' => $statusLama,
                    'status_baru' => $statusBaru,
                    'aktor' => 'pengelola',
                    'catatan' => (string) $request->input('alasan'),
                ]);
            }

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'data' => self::formatPembayaran($pembayaran),
            ]);
        });
    }

    public function pulihkan(Request $request, int $id): JsonResponse
    {
        if ((string) $request->attributes->get('auth_role', 'pembeli') !== 'pengelola') {
            return response()->json(['status' => 'gagal', 'message' => 'Akses khusus pengelola.'], 403);
        }

        $request->validate([
            'catatan' => ['required', 'string', 'max:500'],
        ]);

        return DB::transaction(function () use ($request, $id) {
            $pembayaran = Pembayaran::with('pesanan')->where('id', $id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Pembayaran tidak ditemukan.'], 404);
            }

            $statusLama = $pembayaran->status;
            $pembayaran->update([
                'terkunci' => false,
                'jumlah_percobaan' => 0,
                'status' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                'alasan_penolakan' => null,
            ]);
            $pembayaran->pesanan?->update(['status_pembayaran' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN]);

            RiwayatPembayaran::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pembayaran->pesanan_id,
                'percobaan_ke' => 0,
                'aksi' => 'pemulihan_admin',
                'status_lama' => $statusLama,
                'status_baru' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                'aktor' => 'pengelola',
                'catatan' => (string) $request->input('catatan'),
            ]);

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'message' => 'Pembayaran berhasil dipulihkan.',
                'data' => self::formatPembayaran($pembayaran),
            ]);
        });
    }

    public function updateCodStatus(Request $request, int $id): JsonResponse
    {
        if ((string) $request->attributes->get('auth_role', 'pembeli') !== 'pengelola') {
            return response()->json(['status' => 'gagal', 'message' => 'Akses khusus pengelola.'], 403);
        }

        $request->validate([
            'status' => ['required', 'in:dibayar,gagal'],
            'catatan' => ['nullable', 'string', 'max:500'],
        ]);

        return DB::transaction(function () use ($request, $id) {
            $pembayaran = Pembayaran::with(['metodePembayaran', 'pesanan'])->where('id', $id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Pembayaran tidak ditemukan.'], 404);
            }

            $statusBaru = (string) $request->input('status');
            $statusLama = $pembayaran->status;

            $pembayaran->update([
                'status' => $statusBaru,
                'paid_at' => $statusBaru === Pembayaran::STATUS_DIBAYAR ? now() : null,
            ]);
            $pembayaran->pesanan?->update(['status_pembayaran' => $statusBaru]);

            RiwayatPembayaran::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pembayaran->pesanan_id,
                'percobaan_ke' => (int) $pembayaran->jumlah_percobaan,
                'aksi' => $statusBaru === Pembayaran::STATUS_DIBAYAR ? 'cod_dibayar' : 'cod_gagal',
                'status_lama' => $statusLama,
                'status_baru' => $statusBaru,
                'aktor' => 'pengelola',
                'catatan' => $request->input('catatan', "Status COD diperbarui menjadi {$statusBaru}."),
            ]);

            if ($statusLama !== Pembayaran::STATUS_DIBAYAR && $statusBaru === Pembayaran::STATUS_DIBAYAR && $pembayaran->pesanan) {
                $payEvent = new \App\Events\PaymentConfirmed(
                    pembayaranId: (int) $pembayaran->id,
                    pesananId: (int) $pembayaran->pesanan_id,
                    nomorPesanan: (string) $pembayaran->pesanan->nomor_pesanan,
                    pelangganId: (int) $pembayaran->pesanan->pelanggan_id,
                    nominal: (int) $pembayaran->nominal,
                    metodePembayaran: (string) ($pembayaran->metodePembayaran?->kode ?? 'tunai_di_tempat'),
                    aktor: 'pengelola',
                );
                event($payEvent);
            }

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat']);

            return response()->json([
                'status' => 'sukses',
                'data' => self::formatPembayaran($pembayaran),
            ]);
        });
    }

    public function ajukanRefund(Request $request, int $pesananId): JsonResponse
    {
        $pesanan = $this->findAuthorizedPesanan($request, $pesananId);
        if ($pesanan instanceof JsonResponse) {
            return $pesanan;
        }

        $data = $request->validate([
            'bank_tujuan' => ['required', 'string', 'max:60'],
            'nomor_rekening' => ['required', 'string', 'max:60'],
            'atas_nama' => ['required', 'string', 'max:120'],
            'alasan' => ['required', 'string', 'max:500'],
        ]);

        return DB::transaction(function () use ($pesanan, $data) {
            $pembayaran = Pembayaran::where('pesanan_id', $pesanan->id)->lockForUpdate()->first();
            if (!$pembayaran) {
                return response()->json(['status' => 'gagal', 'message' => 'Data pembayaran tidak ditemukan.'], 404);
            }

            if ($pembayaran->status !== Pembayaran::STATUS_DIBAYAR || $pesanan->status === 'selesai') {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pengajuan pengembalian dana hanya berlaku untuk pesanan yang sudah dibayar dan belum selesai.',
                ], 422);
            }

            $existing = Refund::where('pembayaran_id', $pembayaran->id)
                ->whereIn('status', [Refund::STATUS_MENUNGGU_PERSETUJUAN, Refund::STATUS_DIPROSES, Refund::STATUS_BERHASIL])
                ->exists();
            if ($existing) {
                return response()->json([
                    'status' => 'gagal',
                    'message' => 'Pengajuan pengembalian dana untuk transaksi ini sudah ada.',
                ], 422);
            }

            $refund = Refund::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pesanan->id,
                'pelanggan_id' => $pesanan->pelanggan_id,
                'nominal' => (int) $pembayaran->nominal,
                'bank_tujuan' => $data['bank_tujuan'],
                'nomor_rekening' => $data['nomor_rekening'],
                'atas_nama' => $data['atas_nama'],
                'alasan' => $data['alasan'],
                'status' => Refund::STATUS_MENUNGGU_PERSETUJUAN,
            ]);

            $pembayaran->update(['status_refund' => Refund::STATUS_MENUNGGU_PERSETUJUAN]);

            $refundEvent = new \App\Events\RefundStatusChanged(
                refundId: (int) $refund->id,
                pembayaranId: (int) $pembayaran->id,
                pesananId: (int) $pesanan->id,
                nomorPesanan: (string) $pesanan->nomor_pesanan,
                pelangganId: (int) $pesanan->pelanggan_id,
                nominal: (int) $pembayaran->nominal,
                statusLama: null,
                statusBaru: Refund::STATUS_MENUNGGU_PERSETUJUAN,
                aktor: 'pembeli',
                catatan: (string) $data['alasan'],
            );
            event($refundEvent);

            RiwayatPembayaran::create([
                'pembayaran_id' => $pembayaran->id,
                'pesanan_id' => $pesanan->id,
                'percobaan_ke' => (int) $pembayaran->jumlah_percobaan,
                'aksi' => 'refund_diajukan',
                'status_lama' => $pembayaran->status,
                'status_baru' => $pembayaran->status,
                'aktor' => 'pembeli',
                'catatan' => "Pembeli mengajukan refund ke {$data['bank_tujuan']} ({$data['nomor_rekening']}).",
            ]);

            $pembayaran->load(['metodePembayaran', 'pesanan', 'riwayat', 'refund']);

            return response()->json([
                'status' => 'sukses',
                'message' => 'Pengajuan refund berhasil dikirim dan sedang menunggu persetujuan pengelola.',
                'data' => self::formatPembayaran($pembayaran),
            ], 201);
        });
    }

    public function downloadBukti(Request $request, int $id): StreamedResponse|JsonResponse
    {
        $pembayaran = Pembayaran::with('pesanan')->find($id);
        if (!$pembayaran || empty($pembayaran->bukti_transfer_path)) {
            return response()->json(['status' => 'gagal', 'message' => 'Bukti transfer tidak ditemukan.'], 404);
        }

        $role = (string) $request->attributes->get('auth_role', 'pembeli');
        $pelangganId = (int) $request->attributes->get('pelanggan_id', 0);

        if ($role !== 'pengelola' && (int) $pembayaran->pesanan?->pelanggan_id !== $pelangganId) {
            return response()->json(['status' => 'gagal', 'message' => 'Akses ditolak.'], 403);
        }

        if (!Storage::disk('local')->exists($pembayaran->bukti_transfer_path)) {
            return response()->json(['status' => 'gagal', 'message' => 'File bukti tidak ditemukan di penyimpanan.'], 404);
        }

        return Storage::disk('local')->response($pembayaran->bukti_transfer_path);
    }

    private function findAuthorizedPesanan(Request $request, int $pesananId): Pesanan|JsonResponse
    {
        $pesanan = Pesanan::find($pesananId);
        if (!$pesanan) {
            return response()->json(['status' => 'gagal', 'message' => 'Pesanan tidak ditemukan.'], 404);
        }

        $role = (string) $request->attributes->get('auth_role', 'pembeli');
        $pelangganId = (int) $request->attributes->get('pelanggan_id', 0);

        if ($role !== 'pengelola' && (int) $pesanan->pelanggan_id !== $pelangganId) {
            return response()->json(['status' => 'gagal', 'message' => 'Anda tidak memiliki akses ke pesanan ini.'], 403);
        }

        return $pesanan;
    }
}
