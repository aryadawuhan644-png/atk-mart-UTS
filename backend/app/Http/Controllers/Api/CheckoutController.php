<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AlamatPengiriman;
use App\Models\Keranjang;
use App\Models\KunciIdempoten;
use App\Models\MetodePembayaran;
use App\Models\Pembayaran;
use App\Models\Pesanan;
use App\Models\PesananDetail;
use App\Models\Produk;
use App\Models\RiwayatPembayaran;
use App\Models\RiwayatStatusPesanan;
use App\Models\StoreSetting;
use App\Models\TarifKurir;
use App\Models\WilayahAntar;
use App\Services\StoreLocationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CheckoutController extends Controller
{
    /**
     * Endpoint 11: POST /api/checkout
     * Melakukan transaksi checkout yang atomik dengan idempotency key,
     * perhitungan harga grosir, verifikasi stok, dan pencatatan snapshot pesanan.
     */
    public function store(Request $request): JsonResponse
    {
        $kunci = $request->header('X-Kunci-Idempoten');

        if (!$kunci || trim($kunci) === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Header X-Kunci-Idempoten wajib disertakan',
                'errors' => [
                    'X-Kunci-Idempoten' => ['Header X-Kunci-Idempoten wajib disertakan.'],
                ],
            ], 422);
        }

        $validated = $request->validate([
            'nama_penerima' => 'required|string|max:255',
            'alamat' => 'required|string|max:500',
            'kota' => 'required|string|max:100',
            'wilayah_id' => 'nullable|integer|exists:wilayah_antar,id',
            'kurir_id' => 'nullable|integer|exists:kurir,id',
            'metode_pembayaran' => 'required|string|max:50',
            'alamat_id' => 'required|integer|exists:alamat_pengiriman,id',
            'quoted_alamat_id' => 'nullable|integer',
            'quote_token' => 'nullable|string|max:200',
            'rajaongkir_courier' => 'required|string|max:50',
            'rajaongkir_service' => 'required|string|max:100',
            'item_ids' => 'nullable|array',
            'item_ids.*' => 'integer|exists:keranjang,id',
            'kode_voucher' => 'nullable|string|max:50',
        ]);

        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));

        if (!empty($validated['alamat_id'])) {
            $alamatDipilih = AlamatPengiriman::where('id', (int) $validated['alamat_id'])
                ->where('pelanggan_id', $pelangganId)
                ->first();
            if (!$alamatDipilih) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '404',
                    'message' => 'Alamat pengiriman tidak ditemukan atau bukan milik Anda',
                    'data' => null,
                ], 404);
            }
            if (
                array_key_exists('quoted_alamat_id', $validated)
                && $validated['quoted_alamat_id'] !== null
                && (int) $validated['quoted_alamat_id'] !== (int) $alamatDipilih->id
            ) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '422',
                    'message' => 'Alamat pengiriman berbeda dari alamat saat perhitungan ongkir. Silakan hitung ulang ongkir untuk alamat terbaru.',
                    'errors' => [
                        'alamat_id' => ['Alamat pengiriman berubah setelah perhitungan ongkir.'],
                    ],
                ], 422);
            }
            $validated['nama_penerima'] = $alamatDipilih->nama_penerima;
            $validated['alamat'] = $alamatDipilih->alamat_lengkap . ', ' . $alamatDipilih->kecamatan . ' ' . $alamatDipilih->kode_pos;
            $validated['kota'] = $alamatDipilih->kota;
        }

        // 1. Normalisasi payload untuk verifikasi hash idempoten
        $payloadToHash = [
            'nama_penerima' => $validated['nama_penerima'],
            'alamat' => $validated['alamat'],
            'kota' => $validated['kota'],
            'alamat_id' => (int) $validated['alamat_id'],
            'rajaongkir_courier' => strtolower((string) $validated['rajaongkir_courier']),
            'rajaongkir_service' => strtoupper((string) $validated['rajaongkir_service']),
            'metode_pembayaran' => (string) $validated['metode_pembayaran'],
        ];
        if (isset($validated['item_ids'])) {
            $payloadToHash['item_ids'] = array_values($validated['item_ids']);
        }
        $kodeVoucher = isset($validated['kode_voucher']) ? strtoupper(trim((string) $validated['kode_voucher'])) : '';
        if ($kodeVoucher !== '') {
            $payloadToHash['kode_voucher'] = $kodeVoucher;
        }
        $hashPermintaan = hash('sha256', json_encode($payloadToHash));

        // 2. Cek apakah kunci idempoten sudah pernah digunakan
        if ($idempotentResp = $this->resolveIdempotentOrderResponse($pelangganId, $kunci, $hashPermintaan)) {
            return $idempotentResp;
        }

        // 3. Validasi wilayah Malang (Aturan domain TIM T3 / Section 14)
        if (stripos($validated['kota'], 'Malang') === false) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Pengiriman di luar wilayah Kota Malang tidak didukung',
                'errors' => [
                    'alamat_id' => ['Wilayah pengiriman di luar cakupan Kota Malang.'],
                ],
            ], 422);
        }

        // 3b. Validasi jarak Haversine terhadap batas maksimal pengiriman toko (Stage 8F)
        $deliveryRange = app(StoreLocationService::class)->validateDeliveryRange($alamatDipilih);
        if (!$deliveryRange['in_range']) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => $deliveryRange['message'],
                'errors' => [
                    'alamat_id' => [$deliveryRange['message']],
                ],
                'data' => [
                    'delivery_range' => $deliveryRange,
                ],
            ], 422);
        }

        // 4. Hitung ulang ongkir dari RajaOngkir (tanpa fallback ke tarif manual, nominal dari klien diabaikan)
        $storeSetting = StoreSetting::current();
        $rajaOngkir = app(\App\Services\RajaOngkirService::class);
        $courierCode = strtolower(trim((string) $validated['rajaongkir_courier']));
        $serviceCode = strtoupper(trim((string) $validated['rajaongkir_service']));
        try {
            $cartForQuote = Keranjang::with('produk')->where('pelanggan_id', $pelangganId);
            if (!empty($validated['item_ids'])) {
                $cartForQuote->whereIn('id', $validated['item_ids']);
            }
            $cartItemsForQuote = $cartForQuote->get();
            if ($cartItemsForQuote->isEmpty()) {
                if ($idempotentResp = $this->resolveIdempotentOrderResponse($pelangganId, $kunci, $hashPermintaan)) {
                    return $idempotentResp;
                }
            }
            $beratTotal = $rajaOngkir->cartWeightGrams($cartItemsForQuote);
            $originId = $rajaOngkir->resolveStoreOriginId($storeSetting);
            $destinationId = $rajaOngkir->ensureDestinationId($alamatDipilih);

            if (
                !empty($validated['quote_token'])
                && !\App\Services\RajaOngkirService::verifyQuoteToken(
                    (string) $validated['quote_token'],
                    $pelangganId,
                    $alamatDipilih,
                    $originId,
                    $destinationId,
                    $beratTotal
                )
            ) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '422',
                    'message' => 'Data alamat pengiriman atau lokasi asal toko telah berubah setelah perhitungan ongkir. Silakan hitung ulang ongkir.',
                    'errors' => [
                        'alamat_id' => ['Ongkir harus dihitung ulang setelah perubahan alamat.'],
                    ],
                ], 422);
            }

            $services = $rajaOngkir->calculateDomesticCost(
                $originId,
                $destinationId,
                $beratTotal,
                $courierCode
            );
        } catch (\RuntimeException $e) {
            $isConfigOrInput = str_contains($e->getMessage(), 'belum lengkap')
                || str_contains($e->getMessage(), 'belum dikonfigurasi')
                || str_contains($e->getMessage(), 'belum diisi');
            $errCode = $isConfigOrInput ? 422 : 502;
            return response()->json([
                'status' => 'gagal',
                'code' => (string) $errCode,
                'message' => 'Ongkir tidak dapat dihitung: ' . $e->getMessage(),
                'data' => null,
            ], $errCode);
        }

        $layanan = $rajaOngkir->findService($services, $courierCode, $serviceCode);
        if (!$layanan) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Layanan pengiriman yang dipilih tidak tersedia untuk alamat dan berat saat ini. Silakan pilih ulang layanan.',
                'errors' => [
                    'rajaongkir_service' => ['Layanan tidak ditemukan pada hasil RajaOngkir.'],
                ],
            ], 422);
        }

        $ongkosKirim = (int) ($layanan['cost'] ?? 0);
        $estimasiPengiriman = isset($layanan['etd']) ? (string) $layanan['etd'] : null;

        // 5. Validasi metode pembayaran
        $metode = MetodePembayaran::where('kode', $validated['metode_pembayaran'])->first();
        if (!$metode) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Metode pembayaran tidak valid',
                'errors' => [
                    'metode_pembayaran' => ['Metode pembayaran tidak ditemukan.'],
                ],
            ], 422);
        }

        $voucherService = app(\App\Services\VoucherService::class);

        // 6. Transaksi Checkout Atomik
        try {
            $result = DB::transaction(function () use ($pelangganId, $validated, $alamatDipilih, $storeSetting, $originId, $destinationId, $metode, $ongkosKirim, $courierCode, $serviceCode, $estimasiPengiriman, $beratTotal, $kunci, $hashPermintaan, $kodeVoucher, $voucherService) {
                // Re-cek kunci idempoten di dalam transaksi agar request paralel tidak gagal "Keranjang kosong"
                // ketika worker lain baru saja commit dan mengosongkan keranjang.
                $existingIdempotency = KunciIdempoten::where('pelanggan_id', $pelangganId)
                    ->where('kunci', $kunci)
                    ->lockForUpdate()
                    ->first();

                if ($existingIdempotency) {
                    if ($existingIdempotency->hash_permintaan !== $hashPermintaan) {
                        throw new \DomainException('Kunci idempoten sudah digunakan dengan data permintaan berbeda', 409);
                    }
                    $existingOrder = Pesanan::find($existingIdempotency->pesanan_id);
                    if ($existingOrder) {
                        return ['pesanan' => $existingOrder, 'idempotent' => true];
                    }
                }

                // Kunci baris keranjang (hanya item_ids jika dipilih, atau semua jika tidak ditentukan)
                $cartQuery = Keranjang::where('pelanggan_id', $pelangganId);
                if (!empty($validated['item_ids'])) {
                    $cartQuery->whereIn('id', $validated['item_ids']);
                }
                $cartItems = $cartQuery->lockForUpdate()->get();

                if ($cartItems->isEmpty()) {
                    throw new \DomainException('Keranjang belanja kosong', 422);
                }

                // Urutkan ID produk untuk mencegah potensi deadlock database
                $productIds = $cartItems->pluck('produk_id')->sort()->values();
                $products = Produk::with('hargaGrosir')->whereIn('id', $productIds)->lockForUpdate()->get()->keyBy('id');

                $subtotal = 0;
                $hasPreorderWaiting = false;
                $detailsData = [];

                foreach ($cartItems as $item) {
                    $prod = $products->get($item->produk_id);
                    if (!$prod) {
                        throw new \DomainException('Produk tidak ditemukan', 404);
                    }

                    // BR-01: Produk tersedia=false ditolak
                    if (!$prod->tersedia) {
                        throw new \DomainException("Produk '{$prod->nama}' saat ini tidak tersedia", 409);
                    }

                    // BR-02: Non-preorder melebihi stok ditolak
                    if (!$prod->pre_order && $item->jumlah > $prod->stok) {
                        throw new \DomainException("Stok produk '{$prod->nama}' tidak mencukupi (tersedia: {$prod->stok})", 409);
                    }

                    // Hitung harga satuan berdasarkan aturan grosir
                    $hargaSatuan = KeranjangController::hitungHargaSatuan($prod, $item->jumlah);
                    $itemSubtotal = $hargaSatuan * $item->jumlah;
                    $subtotal += $itemSubtotal;

                    $menungguStok = false;
                    $stokDikurangi = 0;

                    if (!$prod->pre_order) {
                        $prod->stok -= $item->jumlah;
                        $prod->save();
                        $stokDikurangi = $item->jumlah;
                    } else {
                        // Pre-order: kurangi stok tersedia tanpa membuat stok negatif
                        if ($item->jumlah <= $prod->stok) {
                            $prod->stok -= $item->jumlah;
                            $prod->save();
                            $stokDikurangi = $item->jumlah;
                        } else {
                            $stokDikurangi = max(0, (int) $prod->stok);
                            $prod->stok = 0;
                            $prod->save();
                            $menungguStok = true;
                            $hasPreorderWaiting = true;
                        }
                    }

                    $detailsData[] = [
                        'produk_id' => $prod->id,
                        'nama_produk' => $prod->nama,
                        'harga_normal' => (int) $prod->harga,
                        'harga_satuan' => (int) $hargaSatuan,
                        'jumlah' => (int) $item->jumlah,
                        'subtotal' => (int) $itemSubtotal,
                        'menunggu_stok' => $menungguStok,
                        'stok_dikurangi' => $stokDikurangi,
                    ];
                }

                // Pisahkan status awal COD vs Transfer Manual:
                // Pre-order butuh stok -> menunggu_stok
                // COD normal -> langsung menunggu_konfirmasi (konfirmasi pesanan oleh toko tanpa bayar di muka)
                // Transfer normal -> menunggu_pembayaran
                $isCod = ($metode->kode === 'tunai_di_tempat');
                if ($hasPreorderWaiting) {
                    $initialStatus = 'menunggu_stok';
                    $catatanAwal = 'Pesanan memuat produk pre-order, menunggu pasokan fisik dari pemasok';
                } else {
                    $initialStatus = $isCod ? 'menunggu_konfirmasi' : 'menunggu_pembayaran';
                    $catatanAwal = $isCod
                        ? 'Pesanan COD berhasil dibuat, menunggu konfirmasi pesanan oleh toko'
                        : 'Pesanan berhasil dibuat melalui checkout, menunggu pembayaran';
                }

                $voucher = null;
                $diskonVoucher = 0;
                if ($kodeVoucher !== '') {
                    $voucherResult = $voucherService->validateVoucher($kodeVoucher, $pelangganId, (int) $subtotal, true);
                    $voucher = $voucherResult['voucher'];
                    $diskonVoucher = (int) $voucherResult['diskon'];
                }

                $total = max(0, $subtotal - $diskonVoucher) + $ongkosKirim;

                // Buat nomor pesanan sementara yang unik, lalu finalisasi dengan auto-increment ID
                // agar tidak terjadi duplicate entry pada pesanan_nomor_pesanan_unique saat concurrency tinggi.
                $tempNomor = 'TMP-' . bin2hex(random_bytes(8));

                $pesanan = Pesanan::create([
                    'nomor_pesanan' => $tempNomor,
                    'pelanggan_id' => $pelangganId,
                    'nama_penerima' => $validated['nama_penerima'],
                    'alamat' => $validated['alamat'],
                    'kota' => $validated['kota'],
                    'origin_alamat' => $storeSetting?->alamat_lengkap,
                    'origin_kota' => $storeSetting?->city_name,
                    'wilayah_id' => null,
                    'kurir_id' => null,
                    'metode_pembayaran_id' => $metode->id,
                    'voucher_id' => $voucher?->id,
                    'kode_voucher' => $voucher?->kode,
                    'subtotal' => $subtotal,
                    'diskon_voucher' => $diskonVoucher,
                    'ongkos_kirim' => $ongkosKirim,
                    'rajaongkir_origin_id' => $originId,
                    'rajaongkir_destination_id' => $destinationId,
                    'total' => $total,
                    'rajaongkir_courier' => $courierCode,
                    'rajaongkir_service' => $serviceCode,
                    'estimasi_pengiriman' => $estimasiPengiriman,
                    'berat_total' => $beratTotal,
                    'latitude' => $alamatDipilih->latitude,
                    'longitude' => $alamatDipilih->longitude,
                    'status' => $initialStatus,
                    'status_pembayaran' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                ]);

                $nomorPesanan = 'ATK-' . date('Ymd') . '-' . str_pad((string) $pesanan->id, 5, '0', STR_PAD_LEFT);
                $pesanan->forceFill(['nomor_pesanan' => $nomorPesanan])->save();

                $pembayaran = Pembayaran::create([
                    'pesanan_id' => $pesanan->id,
                    'metode_pembayaran_id' => $metode->id,
                    'referensi_transaksi' => 'PAY-' . $nomorPesanan,
                    'kunci_idempoten' => $kunci,
                    'nominal' => $total,
                    'status' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                    'jumlah_percobaan' => 0,
                    'terkunci' => false,
                ]);

                RiwayatPembayaran::create([
                    'pembayaran_id' => $pembayaran->id,
                    'pesanan_id' => $pesanan->id,
                    'percobaan_ke' => 0,
                    'aksi' => 'inisiasi',
                    'status_lama' => null,
                    'status_baru' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
                    'aktor' => 'sistem',
                    'catatan' => 'Inisiasi pembayaran untuk pesanan ' . $nomorPesanan,
                ]);

                foreach ($detailsData as $detail) {
                    $detail['pesanan_id'] = $pesanan->id;
                    PesananDetail::create($detail);
                }

                if ($voucher !== null) {
                    $voucherService->recordUsage($voucher, $pelangganId, $pesanan, $diskonVoucher);
                }

                RiwayatStatusPesanan::create([
                    'pesanan_id' => $pesanan->id,
                    'status_lama' => null,
                    'status_baru' => $initialStatus,
                    'aktor' => 'sistem',
                    'catatan' => $catatanAwal,
                ]);

                KunciIdempoten::create([
                    'pelanggan_id' => $pelangganId,
                    'kunci' => $kunci,
                    'hash_permintaan' => $hashPermintaan,
                    'pesanan_id' => $pesanan->id,
                ]);

                // Hapus hanya item yang di-checkout dari keranjang, pertahankan item lainnya
                Keranjang::where('pelanggan_id', $pelangganId)
                    ->whereIn('id', $cartItems->pluck('id'))
                    ->delete();

                $orderEvent = new \App\Events\OrderCreated(
                    pesananId: (int) $pesanan->id,
                    nomorPesanan: (string) $pesanan->nomor_pesanan,
                    pelangganId: (int) $pesanan->pelanggan_id,
                    subtotal: (int) $pesanan->subtotal,
                    ongkosKirim: (int) $pesanan->ongkos_kirim,
                    total: (int) $pesanan->total,
                    status: (string) $pesanan->status,
                    metodePembayaran: (string) $metode->kode,
                );
                event($orderEvent);

                return ['pesanan' => $pesanan, 'idempotent' => false];
            }, 3);

            $pesanan = $result['pesanan'];
            $isIdempotent = $result['idempotent'];

            return response()->json([
                'status' => 'sukses',
                'code' => $isIdempotent ? '200' : '201',
                'message' => $isIdempotent ? 'Pesanan lama dikembalikan (idempoten)' : 'Pesanan berhasil dibuat',
                'data' => [
                    'pesanan_id' => (int) $pesanan->id,
                    'nomor_pesanan' => (string) $pesanan->nomor_pesanan,
                    'status' => (string) $pesanan->status,
                    'subtotal' => (int) $pesanan->subtotal,
                    'diskon_voucher' => (int) ($pesanan->diskon_voucher ?? 0),
                    'kode_voucher' => $pesanan->kode_voucher,
                    'ongkos_kirim' => (int) $pesanan->ongkos_kirim,
                    'total' => (int) $pesanan->total,
                ],
            ], $isIdempotent ? 200 : 201);
        } catch (\DomainException $e) {
            $code = $e->getCode() ?: 409;
            return response()->json([
                'status' => 'gagal',
                'code' => (string) $code,
                'message' => $e->getMessage(),
                'data' => null,
            ], $code);
        } catch (\Illuminate\Database\QueryException $e) {
            // Tangani race condition / duplicate entry pada kunci_idempoten (PRD Bagian 12.4)
            if (isset($e->errorInfo[1]) && $e->errorInfo[1] == 1062 || str_contains($e->getMessage(), 'Duplicate entry') || str_contains($e->getMessage(), 'Integrity constraint violation')) {
                $retryRecord = null;
                for ($attempt = 0; $attempt < 5; $attempt++) {
                    $retryRecord = KunciIdempoten::where('pelanggan_id', $pelangganId)
                        ->where('kunci', $kunci)
                        ->first();

                    if ($retryRecord && $retryRecord->pesanan_id) {
                        break;
                    }
                    usleep(30000); // 30ms
                }

                if ($retryRecord) {
                    if ($retryRecord->hash_permintaan !== $hashPermintaan) {
                        return response()->json([
                            'status' => 'gagal',
                            'code' => '409',
                            'message' => 'Kunci idempoten sudah digunakan dengan data permintaan berbeda',
                            'data' => null,
                        ], 409);
                    }

                    $pesananLama = Pesanan::find($retryRecord->pesanan_id);
                    if ($pesananLama) {
                        return response()->json([
                            'status' => 'sukses',
                            'code' => '200',
                            'message' => 'Pesanan berhasil ditemukan (idempoten)',
                            'data' => [
                                'pesanan_id' => (int) $pesananLama->id,
                                'nomor_pesanan' => (string) $pesananLama->nomor_pesanan,
                                'status' => (string) $pesananLama->status,
                                'subtotal' => (int) $pesananLama->subtotal,
                                'diskon_voucher' => (int) ($pesananLama->diskon_voucher ?? 0),
                                'kode_voucher' => $pesananLama->kode_voucher,
                                'ongkos_kirim' => (int) $pesananLama->ongkos_kirim,
                                'total' => (int) $pesananLama->total,
                            ],
                        ], 200);
                    }
                }
            }

            throw $e;
        }
    }

    private function resolveIdempotentOrderResponse(int $pelangganId, string $kunci, string $hashPermintaan): ?JsonResponse
    {
        $kunciRecord = KunciIdempoten::where('pelanggan_id', $pelangganId)
            ->where('kunci', $kunci)
            ->first();

        if (!$kunciRecord) {
            return null;
        }

        if ($kunciRecord->hash_permintaan !== $hashPermintaan) {
            return response()->json([
                'status' => 'gagal',
                'code' => '409',
                'message' => 'Kunci idempoten sudah digunakan dengan data permintaan berbeda',
                'data' => null,
            ], 409);
        }

        $pesananLama = Pesanan::find($kunciRecord->pesanan_id);
        if (!$pesananLama) {
            return null;
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Pesanan lama dikembalikan (idempoten)',
            'data' => [
                'pesanan_id' => (int) $pesananLama->id,
                'nomor_pesanan' => (string) $pesananLama->nomor_pesanan,
                'status' => (string) $pesananLama->status,
                'subtotal' => (int) $pesananLama->subtotal,
                'diskon_voucher' => (int) ($pesananLama->diskon_voucher ?? 0),
                'kode_voucher' => $pesananLama->kode_voucher,
                'ongkos_kirim' => (int) $pesananLama->ongkos_kirim,
                'total' => (int) $pesananLama->total,
            ],
        ], 200);
    }
}
