<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\Kurir;
use App\Models\Pembayaran;
use App\Models\Pesanan;
use App\Models\Produk;
use App\Models\Refund;
use App\Models\RiwayatPembayaran;
use App\Models\RiwayatStatusPesanan;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Storage;
use App\Services\Payment\QrisGatewayInterface;
use App\Services\RajaOngkirService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\View\View;

class AdminOrderController extends Controller
{
    public function pesanan(Request $request): View
    {
        $q = trim((string) $request->query('q', ''));
        $status = trim((string) $request->query('status', ''));

        $query = Pesanan::with(['metodePembayaran', 'pembayaran', 'kurir'])->orderByDesc('created_at');
        if ($q !== '') {
            $query->where(function ($sub) use ($q) {
                $sub->where('nomor_pesanan', 'like', "%{$q}%")
                    ->orWhere('nama_penerima', 'like', "%{$q}%");
            });
        }
        if ($status !== '') {
            $query->where('status', $status);
        }

        $pesanan = $query->paginate(15)->withQueryString();

        return view('admin.pesanan.index', compact('pesanan', 'q', 'status'));
    }

    public function detailPesanan(int $id): View
    {
        $pesanan = Pesanan::with([
            'pelanggan', 'wilayah', 'kurir', 'metodePembayaran',
            'detail', 'riwayatStatus', 'pembayaran.riwayat',
        ])->findOrFail($id);

        return view('admin.pesanan.show', compact('pesanan'));
    }

    public function updateStatusPesanan(Request $request, int $id): RedirectResponse
    {
        $data = $request->validate([
            'status' => ['required', 'in:menunggu_konfirmasi,diproses,dikirim,selesai,dibatalkan'],
            'catatan' => ['nullable', 'string', 'max:500'],
        ]);

        return DB::transaction(function () use ($id, $data) {
            $pesanan = Pesanan::with('metodePembayaran')->where('id', $id)->lockForUpdate()->firstOrFail();
            $statusLama = $pesanan->status;
            $statusBaru = $data['status'];

            if ($statusLama === 'selesai' || $statusLama === 'dibatalkan') {
                return back()->withErrors(['status' => 'Pesanan yang sudah selesai/dibatalkan tidak dapat diubah.']);
            }

            $kodeMetode = $pesanan->metodePembayaran?->kode ?? '';
            $isCod = in_array($kodeMetode, ['cod', 'tunai_di_tempat'], true);
            if (!$isCod && in_array($statusBaru, ['diproses', 'dikirim', 'selesai'], true) && $pesanan->status_pembayaran !== Pembayaran::STATUS_DIBAYAR) {
                return back()->withErrors(['status' => 'Pesanan belum dibayar. Status pengiriman tidak dapat diperbarui.']);
            }

            $allowedTransitions = [
                'menunggu_pembayaran' => ['menunggu_konfirmasi', 'dibatalkan'],
                'menunggu_konfirmasi' => ['diproses', 'dibatalkan'],
                'diproses' => ['dikirim', 'dibatalkan'],
                'dikirim' => ['selesai'],
            ];

            if (!in_array($statusBaru, $allowedTransitions[$statusLama] ?? [], true)) {
                return back()->withErrors(['status' => "Transisi status dari {$statusLama} ke {$statusBaru} tidak diperbolehkan."]);
            }

            if ($statusBaru === 'dibatalkan') {
                $pesanan->loadMissing(['detail', 'pembayaran']);
                if ($pesanan->pembayaran && !empty($pesanan->pembayaran->referensi_transaksi)) {
                    try {
                        $gateway = app(QrisGatewayInterface::class);
                        $cancelled = $gateway->cancelTransaction($pesanan->pembayaran->referensi_transaksi);
                        if (!$cancelled) {
                            $mtStatus = $gateway->getTransactionStatus($pesanan->pembayaran->referensi_transaksi);
                            $txState = strtolower((string) ($mtStatus['transaction_status'] ?? ''));
                            if (in_array($txState, ['settlement', 'capture'], true)) {
                                $pesanan->pembayaran->update(['status' => Pembayaran::STATUS_DIBAYAR, 'paid_at' => now()]);
                                $pesanan->update(['status_pembayaran' => Pembayaran::STATUS_DIBAYAR]);
                                return back()->withErrors(['status' => 'Pembayaran sudah diterima oleh Midtrans. Pesanan tidak dapat dibatalkan.']);
                            }
                        }
                    } catch (\Throwable) {
                        // Tetap lanjutkan pembatalan lokal jika transaksi Midtrans belum dibuat / sudah kedaluwarsa
                    }
                    $pesanan->pembayaran->update(['status' => 'gagal', 'terkunci' => true]);
                    $pesanan->update(['status_pembayaran' => 'gagal']);
                }
                foreach ($pesanan->detail as $detail) {
                    if ($detail->produk_id && !$detail->menunggu_stok) {
                        Produk::where('id', $detail->produk_id)->lockForUpdate()->increment('stok', (int) $detail->jumlah);
                    }
                }
                app(\App\Services\VoucherService::class)->releaseUsageForOrder($pesanan);
            }

            $pesanan->update(['status' => $statusBaru]);

            $catatanStatus = $data['catatan'] ?? "Status diperbarui oleh pengelola menjadi {$statusBaru}.";
            RiwayatStatusPesanan::create([
                'pesanan_id' => $pesanan->id,
                'status_lama' => $statusLama,
                'status_baru' => $statusBaru,
                'aktor' => 'pengelola',
                'catatan' => $catatanStatus,
            ]);

            if ($statusLama !== $statusBaru) {
                $statusEvent = new \App\Events\OrderStatusChanged(
                    pesananId: (int) $pesanan->id,
                    nomorPesanan: (string) $pesanan->nomor_pesanan,
                    pelangganId: (int) $pesanan->pelanggan_id,
                    statusLama: (string) $statusLama,
                    statusBaru: (string) $statusBaru,
                    aktor: 'pengelola',
                    catatan: $catatanStatus,
                );
                event($statusEvent);
            }

            return back()->with('success', "Status pesanan diperbarui menjadi {$statusBaru}.");
        });
    }

    public function pembayaran(Request $request): View
    {
        $status = trim((string) $request->query('status', ''));
        $query = Pembayaran::with(['pesanan', 'metodePembayaran', 'riwayat'])->orderByDesc('updated_at');

        if ($status !== '') {
            $query->where('status', $status);
        }

        $pembayaran = $query->paginate(15)->withQueryString();

        return view('admin.pembayaran.index', compact('pembayaran', 'status'));
    }

    public function konfirmasiCod(Request $request, int $id): RedirectResponse
    {
        $data = $request->validate([
            'status' => ['required', 'in:dibayar,gagal'],
            'catatan' => ['nullable', 'string', 'max:500'],
        ]);

        return DB::transaction(function () use ($id, $data) {
            $pembayaran = Pembayaran::with(['metodePembayaran', 'pesanan'])->where('id', $id)->lockForUpdate()->firstOrFail();
            $kode = $pembayaran->metodePembayaran?->kode ?? '';

            if (!in_array($kode, ['cod', 'tunai_di_tempat'], true)) {
                return back()->withErrors(['pembayaran' => 'Hanya pembayaran COD yang dapat dikonfirmasi manual. QRIS dan VA hanya melalui webhook Midtrans.']);
            }

            $statusLama = $pembayaran->status;
            $statusBaru = $data['status'];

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
                'catatan' => $data['catatan'] ?? "Status COD diperbarui menjadi {$statusBaru}.",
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

            return back()->with('success', "Status pembayaran COD diperbarui menjadi {$statusBaru}.");
        });
    }

    public function pulihkanPembayaran(Request $request, int $id): RedirectResponse
    {
        $data = $request->validate([
            'catatan' => ['required', 'string', 'max:500'],
        ]);

        return DB::transaction(function () use ($id, $data) {
            $pembayaran = Pembayaran::with('pesanan')->where('id', $id)->lockForUpdate()->firstOrFail();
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
                'catatan' => $data['catatan'],
            ]);

            return back()->with('success', 'Pembayaran berhasil dipulihkan.');
        });
    }

    public function pengiriman(): View
    {
        $originId = config('services.rajaongkir.origin_id');
        $baseUrl = config('services.rajaongkir.base_url');
        $rajaOngkirConfigured = trim((string) config('services.rajaongkir.api_key', '')) !== '';
        $pesananPengiriman = Pesanan::with(['kurir', 'wilayah'])
            ->orderByDesc('created_at')
            ->limit(20)
            ->get();

        return view('admin.pengiriman.index', compact('originId', 'baseUrl', 'rajaOngkirConfigured', 'pesananPengiriman'));
    }

    public function refunds(): View
    {
        $refunds = Refund::with(['pesanan', 'pelanggan', 'pembayaran.metodePembayaran'])
            ->orderByDesc('created_at')
            ->paginate(15);

        return view('admin.refund.index', compact('refunds'));
    }

    public function prosesRefund(int $id): RedirectResponse
    {
        return DB::transaction(function () use ($id) {
            $refund = Refund::with(['pembayaran', 'pesanan'])->where('id', $id)->lockForUpdate()->firstOrFail();
            if ($refund->status !== Refund::STATUS_MENUNGGU_PERSETUJUAN) {
                return back()->withErrors(['refund' => 'Pengajuan refund tidak dalam status menunggu persetujuan.']);
            }
            $statusLama = $refund->status;
            $refund->update([
                'status' => Refund::STATUS_DIPROSES,
                'diproses_oleh' => Auth::id(),
                'diproses_at' => now(),
            ]);
            $refund->pembayaran?->update(['status_refund' => Refund::STATUS_DIPROSES]);
            $refundEvent = new \App\Events\RefundStatusChanged(
                refundId: (int) $refund->id,
                pembayaranId: (int) $refund->pembayaran_id,
                pesananId: (int) $refund->pesanan_id,
                nomorPesanan: (string) ($refund->pesanan?->nomor_pesanan ?? ''),
                pelangganId: (int) $refund->pelanggan_id,
                nominal: (int) $refund->nominal,
                statusLama: (string) $statusLama,
                statusBaru: Refund::STATUS_DIPROSES,
                aktor: 'pengelola',
                catatan: 'Pengajuan refund disetujui dan sedang diproses.',
            );
            event($refundEvent);
            return back()->with('success', 'Pengajuan refund disetujui dan sedang diproses.');
        });
    }

    public function tolakRefund(Request $request, int $id): RedirectResponse
    {
        $data = $request->validate(['alasan_penolakan' => ['required', 'string', 'max:500']]);
        return DB::transaction(function () use ($id, $data) {
            $refund = Refund::with(['pembayaran', 'pesanan'])->where('id', $id)->lockForUpdate()->firstOrFail();
            if (!in_array($refund->status, [Refund::STATUS_MENUNGGU_PERSETUJUAN, Refund::STATUS_DIPROSES], true)) {
                return back()->withErrors(['refund' => 'Pengajuan refund tidak dapat ditolak pada status ini.']);
            }
            $statusLama = $refund->status;
            $refund->update([
                'status' => Refund::STATUS_DITOLAK,
                'alasan_penolakan' => $data['alasan_penolakan'],
                'diproses_oleh' => Auth::id(),
                'diproses_at' => now(),
            ]);
            $refund->pembayaran?->update(['status_refund' => Refund::STATUS_DITOLAK]);
            $refundEvent = new \App\Events\RefundStatusChanged(
                refundId: (int) $refund->id,
                pembayaranId: (int) $refund->pembayaran_id,
                pesananId: (int) $refund->pesanan_id,
                nomorPesanan: (string) ($refund->pesanan?->nomor_pesanan ?? ''),
                pelangganId: (int) $refund->pelanggan_id,
                nominal: (int) $refund->nominal,
                statusLama: (string) $statusLama,
                statusBaru: Refund::STATUS_DITOLAK,
                aktor: 'pengelola',
                catatan: (string) $data['alasan_penolakan'],
            );
            event($refundEvent);
            return back()->with('success', 'Pengajuan refund ditolak.');
        });
    }

    public function selesaikanRefund(Request $request, int $id): RedirectResponse
    {
        $data = $request->validate([
            'referensi_transfer' => ['required', 'string', 'max:120'],
            'bukti_transfer' => ['required', 'file', 'mimes:jpg,jpeg,png,webp,pdf', 'max:2048'],
        ]);

        return DB::transaction(function () use ($request, $id, $data) {
            $refund = Refund::with(['pembayaran.pesanan', 'pesanan'])->where('id', $id)->lockForUpdate()->firstOrFail();
            if ($refund->status !== Refund::STATUS_DIPROSES) {
                return back()->withErrors(['refund' => 'Refund harus berstatus diproses sebelum dikonfirmasi selesai.']);
            }
            $statusLama = $refund->status;
            $path = Storage::disk('local')->putFile('bukti_refund', $request->file('bukti_transfer'));
            $refund->update([
                'status' => Refund::STATUS_BERHASIL,
                'referensi_transfer' => $data['referensi_transfer'],
                'bukti_transfer_path' => $path,
                'selesai_at' => now(),
            ]);
            $refund->pembayaran?->update([
                'status' => 'direfund',
                'status_refund' => Refund::STATUS_BERHASIL,
            ]);
            $refund->pembayaran?->pesanan?->update(['status_pembayaran' => 'direfund']);
            $refundEvent = new \App\Events\RefundStatusChanged(
                refundId: (int) $refund->id,
                pembayaranId: (int) $refund->pembayaran_id,
                pesananId: (int) $refund->pesanan_id,
                nomorPesanan: (string) ($refund->pesanan?->nomor_pesanan ?? ''),
                pelangganId: (int) $refund->pelanggan_id,
                nominal: (int) $refund->nominal,
                statusLama: (string) $statusLama,
                statusBaru: Refund::STATUS_BERHASIL,
                aktor: 'pengelola',
                catatan: 'Pengembalian dana dikonfirmasi berhasil.',
            );
            event($refundEvent);
            return back()->with('success', 'Pengembalian dana dikonfirmasi berhasil.');
        });
    }
}
