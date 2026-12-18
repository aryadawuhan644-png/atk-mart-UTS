<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Api\KatalogPromosiController;
use App\Http\Controllers\Controller;
use App\Models\Voucher;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Validation\Rule;
use Illuminate\View\View;

class AdminVoucherController extends Controller
{
    public function index(): View
    {
        $vouchers = Voucher::orderByDesc('id')->paginate(15);
        $now = now();
        $stats = [
            'total' => Voucher::count(),
            'aktif' => Voucher::where('aktif', true)->count(),
            'nonaktif' => Voucher::where('aktif', false)->count(),
            'kedaluwarsa' => Voucher::whereNotNull('tanggal_berakhir')
                ->where('tanggal_berakhir', '<', $now)
                ->count(),
        ];

        return view('admin.vouchers.index', compact('vouchers', 'stats'));
    }

    public function create(): View
    {
        return view('admin.vouchers.form', ['voucher' => null]);
    }

    public function store(Request $request): RedirectResponse
    {
        $data = $this->validatePayload($request);
        Voucher::create($data);
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.vouchers.index')
            ->with('success', 'Voucher berhasil ditambahkan.');
    }

    public function show(Voucher $voucher): View
    {
        $usages = $voucher->usages()->with(['pelanggan', 'pesanan'])->latest('id')->paginate(20);

        return view('admin.vouchers.show', compact('voucher', 'usages'));
    }

    public function edit(Voucher $voucher): View
    {
        return view('admin.vouchers.form', compact('voucher'));
    }

    public function update(Request $request, Voucher $voucher): RedirectResponse
    {
        $data = $this->validatePayload($request, $voucher);
        $voucher->update($data);
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.vouchers.index')
            ->with('success', 'Voucher berhasil diperbarui.');
    }

    public function toggle(Voucher $voucher): RedirectResponse
    {
        $voucher->update(['aktif' => !$voucher->aktif]);
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return back()->with('success', 'Status voucher berhasil diperbarui.');
    }

    private function validatePayload(Request $request, ?Voucher $voucher = null): array
    {
        $validated = $request->validate([
            'kode' => [
                'required',
                'string',
                'max:50',
                Rule::unique('vouchers', 'kode')->ignore($voucher?->id),
            ],
            'nama' => 'required|string|max:150',
            'deskripsi' => 'nullable|string|max:1000',
            'jenis_diskon' => 'required|in:nominal,persentase',
            'nilai_diskon' => 'required|integer|min:1',
            'maksimal_potongan' => 'nullable|integer|min:1',
            'minimum_pembelian' => 'nullable|integer|min:0',
            'kuota_total' => 'nullable|integer|min:1',
            'batas_per_pembeli' => 'required|integer|min:1',
            'tanggal_mulai' => 'nullable|date',
            'tanggal_berakhir' => 'nullable|date|after_or_equal:tanggal_mulai',
            'aktif' => 'nullable|boolean',
        ]);

        if ($validated['jenis_diskon'] === 'persentase' && (int) $validated['nilai_diskon'] > 100) {
            throw \Illuminate\Validation\ValidationException::withMessages([
                'nilai_diskon' => ['Nilai diskon persentase maksimal 100%.'],
            ]);
        }

        return [
            'kode' => strtoupper(trim((string) $validated['kode'])),
            'nama' => $validated['nama'],
            'deskripsi' => $validated['deskripsi'] ?? null,
            'jenis_diskon' => $validated['jenis_diskon'],
            'nilai_diskon' => (int) $validated['nilai_diskon'],
            'maksimal_potongan' => $validated['jenis_diskon'] === 'persentase'
                ? ($validated['maksimal_potongan'] !== null ? (int) $validated['maksimal_potongan'] : null)
                : null,
            'minimum_pembelian' => (int) ($validated['minimum_pembelian'] ?? 0),
            'kuota_total' => $validated['kuota_total'] !== null ? (int) $validated['kuota_total'] : null,
            'batas_per_pembeli' => (int) $validated['batas_per_pembeli'],
            'tanggal_mulai' => $validated['tanggal_mulai'] ?? null,
            'tanggal_berakhir' => $validated['tanggal_berakhir'] ?? null,
            'aktif' => $request->boolean('aktif', true),
        ];
    }
}
