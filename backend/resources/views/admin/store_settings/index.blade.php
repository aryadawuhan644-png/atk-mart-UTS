@extends('admin.layout')
@section('title', 'Pengaturan Lokasi Toko')

@push('styles')
<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css"
      integrity="sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY="
      crossorigin=""/>
<style>
    #store-map {
        height: 420px;
        width: 100%;
        z-index: 1;
    }
</style>
@endpush

@section('content')
@php
    $initialProvince = old('province_code', $setting->province_code ?? '');
    $initialCity = old('city_code', $setting->city_code ?? '');
    $initialDistrict = old('district_code', $setting->district_code ?? '');
    $initialVillage = old('village_code', $setting->village_code ?? '');
    $initialLat = old('latitude', $setting?->latitude !== null ? number_format((float) $setting->latitude, 7, '.', '') : '');
    $initialLng = old('longitude', $setting?->longitude !== null ? number_format((float) $setting->longitude, 7, '.', '') : '');
@endphp

<div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
    <!-- Form Pengaturan Toko -->
    <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 p-6">
        <div class="flex items-start justify-between gap-4 mb-5">
            <div>
                <h3 class="text-base font-semibold text-slate-900">Informasi & Alamat Lokasi Toko</h3>
                <p class="text-xs text-slate-500 mt-1">
                    Lokasi ini akan menjadi titik asal pengiriman ATK Mart. Pilih wilayah bertingkat lalu tentukan titik presisi pada peta.
                </p>
            </div>
            @if ($setting)
                <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-medium bg-emerald-50 text-emerald-700 border border-emerald-200">
                    Tersimpan
                </span>
            @else
                <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-medium bg-amber-50 text-amber-700 border border-amber-200">
                    Belum Diatur
                </span>
            @endif
        </div>

        <div id="wilayah-status" class="hidden mb-4 rounded-xl px-3.5 py-2.5 text-xs"></div>

        <form id="store-location-form" method="POST" action="{{ route('admin.pengaturan-toko.update') }}" class="space-y-4">
            @csrf
            @method('PUT')

            <div>
                <label for="nama_toko" class="block text-xs font-semibold text-slate-700 mb-1">Nama Toko *</label>
                <input id="nama_toko" name="nama_toko" type="text" required maxlength="150"
                       value="{{ old('nama_toko', $setting->nama_toko ?? 'ATK Mart Aoen') }}"
                       placeholder="Contoh: ATK Mart Aoen Malang"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-slate-900 focus:outline-none">
            </div>

            <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
                <div>
                    <label for="province_code" class="block text-xs font-semibold text-slate-700 mb-1">1. Provinsi *</label>
                    <select id="province_code" name="province_code" required
                            class="w-full rounded-xl border border-slate-300 bg-white px-3 py-2 text-sm focus:border-slate-900 focus:outline-none">
                        <option value="">-- Pilih Provinsi --</option>
                        @foreach ($provinces as $prov)
                            <option value="{{ $prov['code'] }}"
                                    data-lat="{{ $prov['latitude'] ?? '' }}"
                                    data-lng="{{ $prov['longitude'] ?? '' }}"
                                    {{ (string) $initialProvince === (string) $prov['code'] ? 'selected' : '' }}>
                                {{ $prov['name'] }}
                            </option>
                        @endforeach
                    </select>
                </div>

                <div>
                    <label for="city_code" class="block text-xs font-semibold text-slate-700 mb-1">2. Kota / Kabupaten *</label>
                    <select id="city_code" name="city_code" required disabled
                            class="w-full rounded-xl border border-slate-300 bg-white px-3 py-2 text-sm disabled:bg-slate-100 disabled:text-slate-400 focus:border-slate-900 focus:outline-none">
                        <option value="">-- Pilih Kota/Kabupaten --</option>
                    </select>
                </div>

                <div>
                    <label for="district_code" class="block text-xs font-semibold text-slate-700 mb-1">3. Kecamatan *</label>
                    <select id="district_code" name="district_code" required disabled
                            class="w-full rounded-xl border border-slate-300 bg-white px-3 py-2 text-sm disabled:bg-slate-100 disabled:text-slate-400 focus:border-slate-900 focus:outline-none">
                        <option value="">-- Pilih Kecamatan --</option>
                    </select>
                </div>

                <div>
                    <label for="village_code" class="block text-xs font-semibold text-slate-700 mb-1">4. Kelurahan / Desa *</label>
                    <select id="village_code" name="village_code" required disabled
                            class="w-full rounded-xl border border-slate-300 bg-white px-3 py-2 text-sm disabled:bg-slate-100 disabled:text-slate-400 focus:border-slate-900 focus:outline-none">
                        <option value="">-- Pilih Kelurahan/Desa --</option>
                    </select>
                </div>
            </div>

            <div class="grid grid-cols-1 sm:grid-cols-3 gap-3.5">
                <div class="sm:col-span-2">
                    <label for="alamat_jalan" class="block text-xs font-semibold text-slate-700 mb-1">Alamat Jalan *</label>
                    <input id="alamat_jalan" name="alamat_jalan" type="text" required maxlength="255"
                           value="{{ old('alamat_jalan', $setting->alamat_jalan ?? '') }}"
                           placeholder="Contoh: Jl. Soekarno Hatta"
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-slate-900 focus:outline-none">
                </div>

                <div>
                    <label for="kode_pos" class="block text-xs font-semibold text-slate-700 mb-1">Kode Pos</label>
                    <input id="kode_pos" name="kode_pos" type="text" maxlength="10"
                           value="{{ old('kode_pos', $setting->kode_pos ?? '') }}"
                           placeholder="65141"
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-slate-900 focus:outline-none">
                </div>
            </div>

            <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
                <div>
                    <label for="nomor_rumah" class="block text-xs font-semibold text-slate-700 mb-1">Nomor Rumah / Ruko</label>
                    <input id="nomor_rumah" name="nomor_rumah" type="text" maxlength="30"
                           value="{{ old('nomor_rumah', $setting->nomor_rumah ?? '') }}"
                           placeholder="Contoh: 12A"
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-slate-900 focus:outline-none">
                </div>

                <div>
                    <label for="rt_rw" class="block text-xs font-semibold text-slate-700 mb-1">RT / RW</label>
                    <input id="rt_rw" name="rt_rw" type="text" maxlength="20"
                           value="{{ old('rt_rw', $setting->rt_rw ?? '') }}"
                           placeholder="Contoh: 003/005"
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-slate-900 focus:outline-none">
                </div>
            </div>

            <div>
                <label for="patokan" class="block text-xs font-semibold text-slate-700 mb-1">Patokan / Detail Alamat</label>
                <input id="patokan" name="patokan" type="text" maxlength="255"
                       value="{{ old('patokan', $setting->patokan ?? '') }}"
                       placeholder="Contoh: Sebelah apotek, ruko warna biru"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-slate-900 focus:outline-none">
            </div>

            <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5 pt-2 border-t border-slate-100">
                <div>
                    <label for="latitude" class="block text-xs font-semibold text-slate-700 mb-1">Latitude *</label>
                    <input id="latitude" name="latitude" type="text" required readonly
                           value="{{ $initialLat }}"
                           placeholder="Klik atau geser marker pada peta"
                           class="w-full rounded-xl border border-slate-300 bg-slate-50 px-3.5 py-2 text-sm font-mono text-slate-700">
                </div>

                <div>
                    <label for="longitude" class="block text-xs font-semibold text-slate-700 mb-1">Longitude *</label>
                    <input id="longitude" name="longitude" type="text" required readonly
                           value="{{ $initialLng }}"
                           placeholder="Klik atau geser marker pada peta"
                           class="w-full rounded-xl border border-slate-300 bg-slate-50 px-3.5 py-2 text-sm font-mono text-slate-700">
                </div>
            </div>

            <div class="pt-2 border-t border-slate-100">
                <label for="max_delivery_distance_km" class="block text-xs font-semibold text-slate-700 mb-1">
                    Batas Maksimal Jarak Pengiriman (km) *
                </label>
                <input id="max_delivery_distance_km" name="max_delivery_distance_km" type="number" step="0.01" min="0.1" max="500" required
                       value="{{ old('max_delivery_distance_km', $setting?->max_delivery_distance_km !== null ? number_format((float) $setting->max_delivery_distance_km, 2, '.', '') : ($recommendedMaxDistance !== null ? number_format((float) $recommendedMaxDistance, 2, '.', '') : '10.00')) }}"
                       placeholder="Contoh: 7.99"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm font-mono focus:border-slate-900 focus:outline-none">
                <p class="text-[11px] text-slate-500 mt-1">
                    Pesanan dengan jarak Haversine melebihi batas ini akan ditolak oleh server saat checkout.
                    @if ($recommendedMaxDistance !== null)
                        Nilai tengah demo 2 kelurahan terjauh: <span class="font-semibold">{{ number_format($recommendedMaxDistance, 2, '.', '') }} km</span>.
                    @endif
                </p>
            </div>

            <div class="pt-2 flex items-center justify-between gap-3">
                <p class="text-[11px] text-slate-500">
                    Koordinat diperbarui otomatis saat Anda mengetuk peta atau menggeser pin toko.
                </p>
                <button type="submit" id="btn-save-store"
                        class="shrink-0 rounded-xl bg-slate-900 text-white px-5 py-2.5 text-sm font-semibold hover:bg-slate-800 transition">
                    Simpan Lokasi Toko
                </button>
            </div>
        </form>
    </div>

    <!-- Peta Interaktif Leaflet.js + OpenStreetMap -->
    <div class="lg:col-span-6 bg-white rounded-2xl border border-slate-200 p-6 flex flex-col">
        <div class="mb-3">
            <h3 class="text-base font-semibold text-slate-900">Peta Interaktif Lokasi Toko</h3>
            <p class="text-xs text-slate-500 mt-1">
                Peta otomatis berpindah dan melakukan zoom mengikuti pilihan Provinsi, Kota, Kecamatan, dan Kelurahan.
                Ketuk peta atau geser pin untuk menentukan titik presisi toko.
            </p>
        </div>

        <div id="geocode-status" class="hidden mb-3 rounded-xl px-3.5 py-2 text-xs"></div>

        <div id="store-map" class="rounded-xl border border-slate-200 overflow-hidden"></div>

        <div class="mt-3 flex flex-wrap items-center justify-between gap-2 text-xs text-slate-500">
            <span id="map-zoom-info">Zoom: -</span>
            <span>Sumber peta: OpenStreetMap &amp; Nominatim</span>
        </div>

        @if ($setting)
            <div class="mt-4 rounded-xl bg-slate-50 border border-slate-200 p-3.5 text-xs space-y-1">
                <div class="font-semibold text-slate-700">Alamat Tersimpan Saat Ini:</div>
                <div class="text-slate-600">{{ $setting->alamat_lengkap }}</div>
                <div class="text-slate-500 font-mono">
                    Koordinat: {{ number_format((float) $setting->latitude, 7, '.', '') }}, {{ number_format((float) $setting->longitude, 7, '.', '') }}
                    @if ($setting->max_delivery_distance_km !== null)
                        · Batas Kirim: {{ number_format((float) $setting->max_delivery_distance_km, 2, '.', '') }} km
                    @endif
                </div>
            </div>
        @endif

        @if (!empty($farthestVillages))
            <div class="mt-3 rounded-xl bg-amber-50/70 border border-amber-200 p-3.5 text-xs space-y-2">
                <div class="font-semibold text-amber-900">Referensi 2 Kelurahan Terjauh Kota Malang (Haversine dari Toko):</div>
                <div class="space-y-1.5">
                    @foreach ($farthestVillages as $idx => $fv)
                        <div class="flex items-center justify-between gap-2 text-amber-950">
                            <span>
                                {{ $idx === 0 ? '1. Terjauh (Luar Batas Demo):' : '2. Terjauh Kedua (Dalam Batas Demo):' }}
                                <strong>Kel. {{ $fv['village_name'] }}</strong> (Kec. {{ $fv['district_name'] }})
                            </span>
                            <span class="font-mono font-semibold shrink-0">{{ number_format((float) $fv['distance_km'], 2, '.', '') }} km</span>
                        </div>
                    @endforeach
                </div>
            </div>
        @endif
    </div>
</div>
@endsection

@push('scripts')
<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"
        integrity="sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo="
        crossorigin=""></script>
<script>
(function () {
    const endpoints = {
        cities: @json(route('admin.pengaturan-toko.wilayah.cities')),
        districts: @json(route('admin.pengaturan-toko.wilayah.districts')),
        villages: @json(route('admin.pengaturan-toko.wilayah.villages')),
        reverseGeocode: @json(route('admin.pengaturan-toko.reverse-geocode')),
    };

    const initialState = {
        provinceCode: @json((string) $initialProvince),
        cityCode: @json((string) $initialCity),
        districtCode: @json((string) $initialDistrict),
        villageCode: @json((string) $initialVillage),
        lat: @json($initialLat !== '' ? (float) $initialLat : null),
        lng: @json($initialLng !== '' ? (float) $initialLng : null),
    };

    const elProvince = document.getElementById('province_code');
    const elCity = document.getElementById('city_code');
    const elDistrict = document.getElementById('district_code');
    const elVillage = document.getElementById('village_code');
    const elKodePos = document.getElementById('kode_pos');
    const elJalan = document.getElementById('alamat_jalan');
    const elNomor = document.getElementById('nomor_rumah');
    const elLat = document.getElementById('latitude');
    const elLng = document.getElementById('longitude');
    const elWilayahStatus = document.getElementById('wilayah-status');
    const elGeocodeStatus = document.getElementById('geocode-status');
    const elZoomInfo = document.getElementById('map-zoom-info');

    const DEFAULT_CENTER = [-2.5489, 118.0149]; // Indonesia
    const DEFAULT_ZOOM = 5;

    const ZOOM_LEVELS = {
        province: 8,
        city: 11,
        district: 13,
        village: 15,
        saved: 16,
    };

    let reverseDebounceTimer = null;
    let isSyncingFromReverse = false;
    let storeMarker = null;

    function showStatus(el, type, message) {
        if (!message) {
            el.classList.add('hidden');
            el.textContent = '';
            return;
        }
        el.className = 'mb-3 rounded-xl px-3.5 py-2.5 text-xs border ';
        if (type === 'loading') {
            el.className += 'bg-blue-50 border-blue-200 text-blue-700';
        } else if (type === 'success') {
            el.className += 'bg-emerald-50 border-emerald-200 text-emerald-700';
        } else if (type === 'warning') {
            el.className += 'bg-amber-50 border-amber-200 text-amber-800';
        } else {
            el.className += 'bg-red-50 border-red-200 text-red-700';
        }
        el.textContent = message;
        el.classList.remove('hidden');
    }

    // Inisialisasi Peta Leaflet + OpenStreetMap
    const startCenter = (initialState.lat !== null && initialState.lng !== null)
        ? [initialState.lat, initialState.lng]
        : DEFAULT_CENTER;
    const startZoom = (initialState.lat !== null && initialState.lng !== null)
        ? ZOOM_LEVELS.saved
        : DEFAULT_ZOOM;

    const map = L.map('store-map').setView(startCenter, startZoom);
    L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
        maxZoom: 19,
        attribution: '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a> contributors',
    }).addTo(map);

    function updateZoomLabel() {
        elZoomInfo.textContent = 'Zoom: ' + map.getZoom();
    }
    map.on('zoomend', updateZoomLabel);
    updateZoomLabel();

    function setCoordinateInputs(lat, lng) {
        elLat.value = Number(lat).toFixed(7);
        elLng.value = Number(lng).toFixed(7);
    }

    function placeOrMoveMarker(lat, lng, triggerReverse) {
        const latNum = Number(lat);
        const lngNum = Number(lng);
        if (Number.isNaN(latNum) || Number.isNaN(lngNum)) return;

        if (!storeMarker) {
            storeMarker = L.marker([latNum, lngNum], { draggable: true }).addTo(map);
            storeMarker.bindPopup('Lokasi Toko ATK Mart (geser untuk menyesuaikan)');
            storeMarker.on('dragend', function () {
                const pos = storeMarker.getLatLng();
                setCoordinateInputs(pos.lat, pos.lng);
                scheduleReverseGeocode(pos.lat, pos.lng);
            });
        } else {
            storeMarker.setLatLng([latNum, lngNum]);
        }

        setCoordinateInputs(latNum, lngNum);

        if (triggerReverse) {
            scheduleReverseGeocode(latNum, lngNum);
        }
    }

    if (initialState.lat !== null && initialState.lng !== null) {
        placeOrMoveMarker(initialState.lat, initialState.lng, false);
    }

    map.on('click', function (e) {
        placeOrMoveMarker(e.latlng.lat, e.latlng.lng, true);
    });

    function resetSelect(selectEl, placeholder) {
        selectEl.innerHTML = `<option value="">${placeholder}</option>`;
        selectEl.value = '';
        selectEl.disabled = true;
    }

    function populateSelect(selectEl, items, placeholder, selectedCode = '') {
        let html = `<option value="">${placeholder}</option>`;
        for (const item of items) {
            const sel = String(item.code) === String(selectedCode) ? ' selected' : '';
            const latAttr = item.latitude !== null && item.latitude !== undefined ? ` data-lat="${item.latitude}"` : '';
            const lngAttr = item.longitude !== null && item.longitude !== undefined ? ` data-lng="${item.longitude}"` : '';
            const posAttr = item.kode_pos ? ` data-pos="${item.kode_pos}"` : '';
            html += `<option value="${item.code}"${latAttr}${lngAttr}${posAttr}${sel}>${item.name}</option>`;
        }
        selectEl.innerHTML = html;
        selectEl.disabled = false;
    }

    function focusMapFromSelectedOption(selectEl, zoomLevel, moveMarkerToCenter = false) {
        const opt = selectEl.options[selectEl.selectedIndex];
        if (!opt) return;
        const lat = parseFloat(opt.getAttribute('data-lat') || '');
        const lng = parseFloat(opt.getAttribute('data-lng') || '');
        if (!Number.isNaN(lat) && !Number.isNaN(lng)) {
            map.flyTo([lat, lng], zoomLevel, { duration: 0.6 });
            if (moveMarkerToCenter) {
                placeOrMoveMarker(lat, lng, false);
            }
        }
    }

    async function fetchWilayah(url, loadingText) {
        showStatus(elWilayahStatus, 'loading', loadingText);
        try {
            const resp = await fetch(url, {
                headers: { 'Accept': 'application/json' },
                credentials: 'same-origin',
            });
            const json = await resp.json();
            if (!resp.ok || json.status !== 'sukses') {
                throw new Error(json.message || 'Gagal memuat data wilayah.');
            }
            showStatus(elWilayahStatus, '', '');
            return json.data || [];
        } catch (err) {
            showStatus(elWilayahStatus, 'error', err.message || 'Gagal memuat data wilayah administratif. Periksa koneksi lalu coba lagi.');
            throw err;
        }
    }

    async function loadCities(provinceCode, selectedCityCode = '') {
        resetSelect(elCity, '-- Pilih Kota/Kabupaten --');
        resetSelect(elDistrict, '-- Pilih Kecamatan --');
        resetSelect(elVillage, '-- Pilih Kelurahan/Desa --');
        if (!provinceCode) return [];

        const data = await fetchWilayah(
            `${endpoints.cities}?province_code=${encodeURIComponent(provinceCode)}`,
            'Memuat daftar kota/kabupaten...'
        );
        populateSelect(elCity, data, '-- Pilih Kota/Kabupaten --', selectedCityCode);
        return data;
    }

    async function loadDistricts(cityCode, selectedDistrictCode = '') {
        resetSelect(elDistrict, '-- Pilih Kecamatan --');
        resetSelect(elVillage, '-- Pilih Kelurahan/Desa --');
        if (!cityCode) return [];

        const data = await fetchWilayah(
            `${endpoints.districts}?city_code=${encodeURIComponent(cityCode)}`,
            'Memuat daftar kecamatan...'
        );
        populateSelect(elDistrict, data, '-- Pilih Kecamatan --', selectedDistrictCode);
        return data;
    }

    async function loadVillages(districtCode, selectedVillageCode = '') {
        resetSelect(elVillage, '-- Pilih Kelurahan/Desa --');
        if (!districtCode) return [];

        const data = await fetchWilayah(
            `${endpoints.villages}?district_code=${encodeURIComponent(districtCode)}`,
            'Memuat daftar kelurahan/desa...'
        );
        populateSelect(elVillage, data, '-- Pilih Kelurahan/Desa --', selectedVillageCode);
        return data;
    }

    elProvince.addEventListener('change', async function () {
        if (isSyncingFromReverse) return;
        const code = this.value;
        focusMapFromSelectedOption(this, ZOOM_LEVELS.province, false);
        try {
            await loadCities(code);
        } catch (_) {}
    });

    elCity.addEventListener('change', async function () {
        if (isSyncingFromReverse) return;
        const code = this.value;
        focusMapFromSelectedOption(this, ZOOM_LEVELS.city, false);
        try {
            await loadDistricts(code);
        } catch (_) {}
    });

    elDistrict.addEventListener('change', async function () {
        if (isSyncingFromReverse) return;
        const code = this.value;
        focusMapFromSelectedOption(this, ZOOM_LEVELS.district, false);
        try {
            await loadVillages(code);
        } catch (_) {}
    });

    elVillage.addEventListener('change', function () {
        if (isSyncingFromReverse) return;
        const opt = this.options[this.selectedIndex];
        if (opt) {
            const pos = opt.getAttribute('data-pos');
            if (pos && !elKodePos.value.trim()) {
                elKodePos.value = pos;
            }
        }
        // Mempersempit tampilan peta ke area kelurahan & menempatkan marker awal bila belum ada / mengikuti kelurahan
        focusMapFromSelectedOption(this, ZOOM_LEVELS.village, true);
    });

    function scheduleReverseGeocode(lat, lng) {
        if (reverseDebounceTimer) {
            clearTimeout(reverseDebounceTimer);
        }
        showStatus(elGeocodeStatus, 'loading', 'Mendeteksi alamat dari koordinat marker...');
        reverseDebounceTimer = setTimeout(() => {
            performReverseGeocode(lat, lng);
        }, 700);
    }

    async function performReverseGeocode(lat, lng) {
        try {
            const url = `${endpoints.reverseGeocode}?lat=${encodeURIComponent(lat)}&lng=${encodeURIComponent(lng)}`;
            const resp = await fetch(url, {
                headers: { 'Accept': 'application/json' },
                credentials: 'same-origin',
            });
            const json = await resp.json();
            if (!resp.ok || json.status !== 'sukses' || !json.data) {
                throw new Error(json.message || 'Alamat gagal dideteksi otomatis.');
            }

            const data = json.data;
            const matched = data.matched_region || {};

            if (data.alamat_jalan) {
                elJalan.value = data.alamat_jalan;
            }
            if (data.nomor_rumah) {
                elNomor.value = data.nomor_rumah;
            }
            if (data.kode_pos) {
                elKodePos.value = data.kode_pos;
            }

            // Sinkronkan dropdown wilayah bertingkat berdasarkan hasil reverse geocoding
            isSyncingFromReverse = true;
            try {
                if (matched.province_code) {
                    elProvince.value = String(matched.province_code);
                    await loadCities(matched.province_code, matched.city_code || '');
                    if (matched.city_code) {
                        await loadDistricts(matched.city_code, matched.district_code || '');
                        if (matched.district_code) {
                            await loadVillages(matched.district_code, matched.village_code || '');
                        }
                    }
                }
            } finally {
                isSyncingFromReverse = false;
            }

            showStatus(
                elGeocodeStatus,
                'success',
                'Alamat otomatis diisi dari peta (masih dapat Anda ubah secara manual).'
            );
        } catch (err) {
            showStatus(
                elGeocodeStatus,
                'warning',
                (err.message || 'Reverse geocoding gagal.') + ' Koordinat marker tetap tersimpan; silakan lengkapi wilayah dan alamat secara manual.'
            );
        }
    }

    // Restore dropdown bertingkat ketika halaman dibuka ulang dengan lokasi tersimpan
    (async function restoreInitialDropdowns() {
        if (!initialState.provinceCode) return;
        isSyncingFromReverse = true;
        try {
            await loadCities(initialState.provinceCode, initialState.cityCode);
            if (initialState.cityCode) {
                await loadDistricts(initialState.cityCode, initialState.districtCode);
                if (initialState.districtCode) {
                    await loadVillages(initialState.districtCode, initialState.villageCode);
                }
            }
        } catch (_) {
            // Error sudah ditampilkan di banner status wilayah
        } finally {
            isSyncingFromReverse = false;
        }
    })();
})();
</script>
@endpush
