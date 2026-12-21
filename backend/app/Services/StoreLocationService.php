<?php

namespace App\Services;

use App\Models\AlamatPengiriman;
use App\Models\StoreSetting;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\ValidationException;

class StoreLocationService
{
    /**
     * Batas jarak maksimum (km) antara marker dan titik referensi wilayah administratif
     * agar marker dipastikan berada di wilayah yang dipilih.
     */
    public const MAX_DISTRICT_DISTANCE_KM = 65.0;
    public const MAX_CITY_DISTANCE_KM = 150.0;

    /**
     * Daftar seluruh provinsi dari tabel Laravolt Indonesia beserta koordinat pusatnya.
     *
     * @return array<int, array<string, mixed>>
     */
    public function getProvinces(): array
    {
        return Cache::remember('wilayah.provinces.v1', now()->addHours(12), function () {
            return DB::table('indonesia_provinces')
                ->orderBy('name')
                ->get(['code', 'name', 'meta'])
                ->map(fn ($row) => $this->formatRegionRow($row))
                ->all();
        });
    }

    /**
     * Daftar kota/kabupaten berdasarkan kode provinsi.
     *
     * @return array<int, array<string, mixed>>
     */
    public function getCitiesByProvince(string $provinceCode): array
    {
        return Cache::remember("wilayah.cities.{$provinceCode}.v1", now()->addHours(12), function () use ($provinceCode) {
            return DB::table('indonesia_cities')
                ->where('province_code', $provinceCode)
                ->orderBy('name')
                ->get(['code', 'province_code', 'name', 'meta'])
                ->map(fn ($row) => $this->formatRegionRow($row))
                ->all();
        });
    }

    /**
     * Daftar kecamatan berdasarkan kode kota/kabupaten.
     *
     * @return array<int, array<string, mixed>>
     */
    public function getDistrictsByCity(string $cityCode): array
    {
        return Cache::remember("wilayah.districts.{$cityCode}.v1", now()->addHours(12), function () use ($cityCode) {
            return DB::table('indonesia_districts')
                ->where('city_code', $cityCode)
                ->orderBy('name')
                ->get(['code', 'city_code', 'name', 'meta'])
                ->map(fn ($row) => $this->formatRegionRow($row))
                ->all();
        });
    }

    /**
     * Daftar kelurahan/desa berdasarkan kode kecamatan.
     *
     * @return array<int, array<string, mixed>>
     */
    public function getVillagesByDistrict(string $districtCode): array
    {
        return Cache::remember("wilayah.villages.{$districtCode}.v1", now()->addHours(12), function () use ($districtCode) {
            return DB::table('indonesia_villages')
                ->where('district_code', $districtCode)
                ->orderBy('name')
                ->get(['code', 'district_code', 'name', 'meta'])
                ->map(fn ($row) => $this->formatRegionRow($row))
                ->all();
        });
    }

    /**
     * Simpan atau perbarui konfigurasi lokasi toko dengan validasi hierarki wilayah
     * dan kesesuaian koordinat marker terhadap wilayah administratif terpilih.
     *
     * @param array<string, mixed> $validated
     */
    public function saveStoreLocation(array $validated, ?int $updatedByUserId = null): StoreSetting
    {
        $province = DB::table('indonesia_provinces')
            ->where('code', $validated['province_code'])
            ->first();

        if (!$province) {
            throw ValidationException::withMessages([
                'province_code' => ['Provinsi yang dipilih tidak ditemukan.'],
            ]);
        }

        $city = DB::table('indonesia_cities')
            ->where('code', $validated['city_code'])
            ->where('province_code', $province->code)
            ->first();

        if (!$city) {
            throw ValidationException::withMessages([
                'city_code' => ['Kota/Kabupaten tidak sesuai dengan provinsi yang dipilih.'],
            ]);
        }

        $district = DB::table('indonesia_districts')
            ->where('code', $validated['district_code'])
            ->where('city_code', $city->code)
            ->first();

        if (!$district) {
            throw ValidationException::withMessages([
                'district_code' => ['Kecamatan tidak sesuai dengan kota/kabupaten yang dipilih.'],
            ]);
        }

        $village = DB::table('indonesia_villages')
            ->where('code', $validated['village_code'])
            ->where('district_code', $district->code)
            ->first();

        if (!$village) {
            throw ValidationException::withMessages([
                'village_code' => ['Kelurahan/Desa tidak sesuai dengan kecamatan yang dipilih.'],
            ]);
        }

        $lat = (float) $validated['latitude'];
        $lng = (float) $validated['longitude'];

        $this->assertCoordinatesMatchRegion($lat, $lng, $village, $district, $city);

        $villageMeta = $this->decodeMeta($village->meta ?? null);
        $kodePos = trim((string) ($validated['kode_pos'] ?? ''));
        if ($kodePos === '' && !empty($villageMeta['pos'])) {
            $kodePos = (string) $villageMeta['pos'];
        }

        $alamatLengkap = $this->composeFullAddress(
            alamatJalan: trim((string) $validated['alamat_jalan']),
            nomorRumah: trim((string) ($validated['nomor_rumah'] ?? '')),
            rtRw: trim((string) ($validated['rt_rw'] ?? '')),
            patokan: trim((string) ($validated['patokan'] ?? '')),
            villageName: $village->name,
            districtName: $district->name,
            cityName: $city->name,
            provinceName: $province->name,
            kodePos: $kodePos,
        );

        $maxDistance = isset($validated['max_delivery_distance_km']) && is_numeric($validated['max_delivery_distance_km'])
            ? round((float) $validated['max_delivery_distance_km'], 2)
            : null;

        if ($maxDistance === null) {
            $existingCurrent = StoreSetting::current();
            if ($existingCurrent && $existingCurrent->max_delivery_distance_km !== null) {
                $maxDistance = (float) $existingCurrent->max_delivery_distance_km;
            } else {
                $farthest = $this->getFarthestMalangVillages($lat, $lng, 2);
                if (count($farthest) >= 2) {
                    $maxDistance = round(($farthest[0]['distance_km'] + $farthest[1]['distance_km']) / 2, 2);
                }
            }
        }

        $attributes = [
            'nama_toko' => trim((string) $validated['nama_toko']),
            'province_code' => $province->code,
            'province_name' => $province->name,
            'city_code' => $city->code,
            'city_name' => $city->name,
            'district_code' => $district->code,
            'district_name' => $district->name,
            'village_code' => $village->code,
            'village_name' => $village->name,
            'kode_pos' => $kodePos !== '' ? $kodePos : null,
            'alamat_jalan' => trim((string) $validated['alamat_jalan']),
            'nomor_rumah' => trim((string) ($validated['nomor_rumah'] ?? '')) ?: null,
            'rt_rw' => trim((string) ($validated['rt_rw'] ?? '')) ?: null,
            'patokan' => trim((string) ($validated['patokan'] ?? '')) ?: null,
            'alamat_lengkap' => $alamatLengkap,
            'latitude' => round($lat, 7),
            'longitude' => round($lng, 7),
            'max_delivery_distance_km' => $maxDistance,
            'updated_by' => $updatedByUserId,
        ];

        $existing = StoreSetting::current();
        if ($existing) {
            $regionChanged = $existing->city_code !== $city->code
                || $existing->district_code !== $district->code
                || $existing->village_code !== $village->code
                || (string) $existing->kode_pos !== (string) ($kodePos !== '' ? $kodePos : null);
            if ($regionChanged) {
                $attributes['rajaongkir_origin_id'] = null;
            }
            $existing->update($attributes);
            return $existing->fresh();
        }

        return StoreSetting::create($attributes);
    }

    /**
     * Reverse geocoding koordinat menggunakan OpenStreetMap Nominatim dengan cache
     * dan pemetaan otomatis ke wilayah administratif Laravolt Indonesia.
     *
     * @return array<string, mixed>
     */
    public function reverseGeocode(float $lat, float $lng): array
    {
        $cacheKey = sprintf('nominatim.reverse.%.5f.%.5f', $lat, $lng);

        return Cache::remember($cacheKey, now()->addHours(24), function () use ($lat, $lng) {
            $response = Http::timeout(12)
                ->retry(2, 300, throw: false)
                ->withHeaders([
                    'User-Agent' => 'ATKMart-App/1.0 (+https://atkmart.local)',
                    'Accept-Language' => 'id,en;q=0.8',
                ])
                ->get('https://nominatim.openstreetmap.org/reverse', [
                    'format' => 'jsonv2',
                    'lat' => $lat,
                    'lon' => $lng,
                    'addressdetails' => 1,
                    'zoom' => 18,
                ]);

            if (!$response->successful()) {
                Log::warning('Nominatim reverse geocode gagal', [
                    'status' => $response->status(),
                ]);
                throw new \RuntimeException('Layanan reverse geocoding sedang tidak tersedia (HTTP ' . $response->status() . ').');
            }

            $payload = $response->json();
            if (!is_array($payload) || empty($payload['address']) || !is_array($payload['address'])) {
                throw new \RuntimeException('Alamat tidak ditemukan untuk titik koordinat tersebut.');
            }

            $addr = $payload['address'];
            $matched = $this->matchAdministrativeRegion($addr, $lat, $lng);

            $road = trim((string) ($addr['road'] ?? $addr['pedestrian'] ?? $addr['residential'] ?? $addr['footway'] ?? ''));
            $houseNumber = trim((string) ($addr['house_number'] ?? ''));
            $postcode = trim((string) ($addr['postcode'] ?? ($matched['kode_pos'] ?? '')));

            $alamatRingkasParts = array_filter([
                $road !== '' ? ($houseNumber !== '' ? "{$road} No. {$houseNumber}" : $road) : '',
                !empty($matched['village_name']) ? 'Kel. ' . $matched['village_name'] : '',
                !empty($matched['district_name']) ? 'Kec. ' . $matched['district_name'] : '',
            ]);

            return [
                'display_name' => (string) ($payload['display_name'] ?? ''),
                'alamat_ringkas' => implode(', ', $alamatRingkasParts),
                'alamat_jalan' => $road,
                'nomor_rumah' => $houseNumber,
                'kode_pos' => $postcode,
                'in_kota_malang' => ($matched['city_code'] ?? null) === '3573',
                'matched_region' => $matched,
                'raw_address' => [
                    'state' => $addr['state'] ?? null,
                    'city' => $addr['city'] ?? ($addr['county'] ?? ($addr['town'] ?? null)),
                    'district' => $addr['city_district'] ?? ($addr['municipality'] ?? ($addr['suburb'] ?? null)),
                    'village' => $addr['village'] ?? ($addr['suburb'] ?? ($addr['neighbourhood'] ?? null)),
                ],
            ];
        });
    }

    /**
     * Format data lokasi toko untuk konsumsi API Flutter / Stage 8F.
     *
     * @return array<string, mixed>|null
     */
    public function formatApiPayload(?StoreSetting $setting): ?array
    {
        if (!$setting) {
            return null;
        }

        return [
            'id' => (int) $setting->id,
            'nama_toko' => (string) $setting->nama_toko,
            'province_code' => (string) $setting->province_code,
            'province_name' => (string) $setting->province_name,
            'city_code' => (string) $setting->city_code,
            'city_name' => (string) $setting->city_name,
            'district_code' => (string) $setting->district_code,
            'district_name' => (string) $setting->district_name,
            'village_code' => (string) $setting->village_code,
            'village_name' => (string) $setting->village_name,
            'kode_pos' => $setting->kode_pos,
            'alamat_jalan' => (string) $setting->alamat_jalan,
            'nomor_rumah' => $setting->nomor_rumah,
            'rt_rw' => $setting->rt_rw,
            'patokan' => $setting->patokan,
            'alamat_lengkap' => (string) $setting->alamat_lengkap,
            'latitude' => (float) $setting->latitude,
            'longitude' => (float) $setting->longitude,
            'max_delivery_distance_km' => $setting->max_delivery_distance_km !== null
                ? (float) $setting->max_delivery_distance_km
                : null,
            'updated_at' => $setting->updated_at?->toIso8601String(),
        ];
    }

    /**
     * Menghitung N kelurahan terjauh di Kota Malang dari titik koordinat toko menggunakan Haversine.
     *
     * @return array<int, array<string, mixed>>
     */
    public function getFarthestMalangVillages(float $storeLat, float $storeLng, int $limit = 2): array
    {
        $kota = DB::table('indonesia_cities')->where('name', 'KOTA MALANG')->first();
        if (!$kota) {
            return [];
        }

        $districts = DB::table('indonesia_districts')
            ->where('city_code', $kota->code)
            ->get(['code', 'name'])
            ->keyBy('code');

        if ($districts->isEmpty()) {
            return [];
        }

        $villages = DB::table('indonesia_villages')
            ->whereIn('district_code', $districts->keys()->all())
            ->get(['code', 'district_code', 'name', 'meta']);

        $results = [];
        foreach ($villages as $village) {
            $meta = $this->decodeMeta($village->meta ?? null);
            if (!$this->hasValidCoords($meta)) {
                continue;
            }
            $vLat = (float) $meta['lat'];
            $vLng = (float) $meta['long'];
            $distKm = $this->haversineKm($storeLat, $storeLng, $vLat, $vLng);

            $results[] = [
                'district_code' => (string) $village->district_code,
                'district_name' => (string) ($districts[$village->district_code]->name ?? ''),
                'village_code' => (string) $village->code,
                'village_name' => (string) $village->name,
                'latitude' => $vLat,
                'longitude' => $vLng,
                'distance_km' => round($distKm, 4),
            ];
        }

        usort($results, fn (array $a, array $b) => $b['distance_km'] <=> $a['distance_km']);

        return array_slice($results, 0, max(1, $limit));
    }

    /**
     * Validasi apakah alamat pembeli berada dalam batas maksimal jarak pengiriman dari lokasi toko.
     *
     * @return array<string, mixed>
     */
    public function validateDeliveryRange(AlamatPengiriman $alamat, ?StoreSetting $store = null): array
    {
        $store ??= StoreSetting::current();

        if (
            !$store
            || $store->latitude === null
            || $store->longitude === null
            || $store->max_delivery_distance_km === null
            || (float) $store->max_delivery_distance_km <= 0
        ) {
            return [
                'in_range' => false,
                'reason' => 'store_unconfigured',
                'distance_km' => null,
                'max_distance_km' => $store?->max_delivery_distance_km !== null
                    ? (float) $store->max_delivery_distance_km
                    : null,
                'message' => 'Lokasi atau batas jarak pengiriman toko belum dikonfigurasi oleh pengelola.',
            ];
        }

        $maxKm = round((float) $store->max_delivery_distance_km, 2);

        if ($alamat->latitude === null || $alamat->longitude === null) {
            return [
                'in_range' => false,
                'reason' => 'missing_customer_coordinates',
                'distance_km' => null,
                'max_distance_km' => $maxKm,
                'message' => 'Koordinat lokasi pada alamat pengiriman belum tersedia. Silakan edit alamat dan tentukan titik di peta.',
            ];
        }

        $distanceKm = round(
            $this->haversineKm(
                (float) $store->latitude,
                (float) $store->longitude,
                (float) $alamat->latitude,
                (float) $alamat->longitude
            ),
            2
        );

        $inRange = $distanceKm <= $maxKm;

        return [
            'in_range' => $inRange,
            'reason' => $inRange ? 'ok' : 'out_of_range',
            'distance_km' => $distanceKm,
            'max_distance_km' => $maxKm,
            'store_latitude' => (float) $store->latitude,
            'store_longitude' => (float) $store->longitude,
            'message' => $inRange
                ? sprintf('Alamat berada dalam jangkauan pengiriman (%.2f km dari batas %.2f km).', $distanceKm, $maxKm)
                : sprintf('Alamat berada di luar jangkauan pengiriman toko (jarak %.2f km melebihi batas maksimal %.2f km).', $distanceKm, $maxKm),
        ];
    }

    /**
     * Validasi bahwa titik koordinat marker berada dalam jangkauan wilayah administratif terpilih.
     * Dapat digunakan ulang oleh pengaturan toko (Stage 8C) maupun alamat pembeli (Stage 8D).
     */
    public function validateCoordinatesInRegion(
        float $lat,
        float $lng,
        ?string $villageCode,
        ?string $districtCode,
        ?string $cityCode
    ): void {
        $village = $villageCode
            ? DB::table('indonesia_villages')->where('code', $villageCode)->first()
            : null;
        $district = $districtCode
            ? DB::table('indonesia_districts')->where('code', $districtCode)->first()
            : null;
        $city = $cityCode
            ? DB::table('indonesia_cities')->where('code', $cityCode)->first()
            : null;

        if (!$village && !$district && !$city) {
            return;
        }

        $this->assertCoordinatesMatchRegion(
            $lat,
            $lng,
            $village ?? (object) ['name' => '', 'meta' => null],
            $district ?? (object) ['name' => '', 'meta' => null],
            $city ?? (object) ['name' => '', 'meta' => null]
        );
    }

    /**
     * Validasi bahwa titik koordinat marker berada dalam jangkauan wilayah administratif terpilih.
     */
    private function assertCoordinatesMatchRegion(
        float $lat,
        float $lng,
        object $village,
        object $district,
        object $city
    ): void {
        $villageMeta = $this->decodeMeta($village->meta ?? null);
        $districtMeta = $this->decodeMeta($district->meta ?? null);
        $cityMeta = $this->decodeMeta($city->meta ?? null);

        $refLat = null;
        $refLng = null;
        $maxKm = self::MAX_DISTRICT_DISTANCE_KM;
        $refLabel = $district->name;

        if ($this->hasValidCoords($villageMeta)) {
            $refLat = (float) $villageMeta['lat'];
            $refLng = (float) $villageMeta['long'];
            $maxKm = self::MAX_DISTRICT_DISTANCE_KM;
            $refLabel = "{$village->name}, {$district->name}";
        } elseif ($this->hasValidCoords($districtMeta)) {
            $refLat = (float) $districtMeta['lat'];
            $refLng = (float) $districtMeta['long'];
            $maxKm = self::MAX_DISTRICT_DISTANCE_KM;
            $refLabel = $district->name;
        } elseif ($this->hasValidCoords($cityMeta)) {
            $refLat = (float) $cityMeta['lat'];
            $refLng = (float) $cityMeta['long'];
            $maxKm = self::MAX_CITY_DISTANCE_KM;
            $refLabel = $city->name;
        }

        if ($refLat === null || $refLng === null) {
            return;
        }

        $distanceKm = $this->haversineKm($lat, $lng, $refLat, $refLng);
        if ($distanceKm > $maxKm) {
            throw ValidationException::withMessages([
                'latitude' => [
                    sprintf(
                        'Posisi marker peta (%.1f km dari %s) berada di luar wilayah administratif yang dipilih. Geser marker ke wilayah yang sesuai atau perbarui pilihan wilayah.',
                        $distanceKm,
                        $refLabel
                    ),
                ],
            ]);
        }
    }

    /**
     * Mencocokkan alamat hasil Nominatim ke hierarki kode Laravolt Indonesia.
     *
     * @param array<string, mixed> $addr
     * @return array<string, mixed>
     */
    private function matchAdministrativeRegion(array $addr, float $lat, float $lng): array
    {
        $stateCandidate = (string) ($addr['state'] ?? '');
        $cityCandidates = array_filter([
            $addr['city'] ?? null,
            $addr['county'] ?? null,
            $addr['town'] ?? null,
            $addr['state_district'] ?? null,
        ]);
        $districtCandidates = array_filter([
            $addr['city_district'] ?? null,
            $addr['municipality'] ?? null,
            $addr['suburb'] ?? null,
            $addr['district'] ?? null,
        ]);
        $villageCandidates = array_filter([
            $addr['village'] ?? null,
            $addr['suburb'] ?? null,
            $addr['neighbourhood'] ?? null,
            $addr['hamlet'] ?? null,
        ]);

        $province = $this->findBestNameMatch(
            DB::table('indonesia_provinces')->get(['code', 'name', 'meta'])->all(),
            [$stateCandidate],
            $lat,
            $lng
        ) ?? $this->findNearestRegion(
            DB::table('indonesia_provinces')->get(['code', 'name', 'meta'])->all(),
            $lat,
            $lng
        );

        $city = null;
        if ($province) {
            $cities = DB::table('indonesia_cities')
                ->where('province_code', $province->code)
                ->get(['code', 'name', 'meta'])
                ->all();
            $city = $this->findBestNameMatch($cities, $cityCandidates, $lat, $lng)
                ?? $this->findNearestRegion($cities, $lat, $lng);
        }

        $district = null;
        if ($city) {
            $districts = DB::table('indonesia_districts')
                ->where('city_code', $city->code)
                ->get(['code', 'name', 'meta'])
                ->all();
            $district = $this->findBestNameMatch($districts, $districtCandidates, $lat, $lng)
                ?? $this->findNearestRegion($districts, $lat, $lng);
        }

        $village = null;
        $kodePos = null;
        if ($district) {
            $villages = DB::table('indonesia_villages')
                ->where('district_code', $district->code)
                ->get(['code', 'name', 'meta'])
                ->all();
            $village = $this->findBestNameMatch($villages, $villageCandidates, $lat, $lng)
                ?? $this->findNearestRegion($villages, $lat, $lng);
            if ($village) {
                $vMeta = $this->decodeMeta($village->meta ?? null);
                $kodePos = $vMeta['pos'] ?? null;
            }
        }

        return [
            'province_code' => $province->code ?? null,
            'province_name' => $province->name ?? null,
            'city_code' => $city->code ?? null,
            'city_name' => $city->name ?? null,
            'district_code' => $district->code ?? null,
            'district_name' => $district->name ?? null,
            'village_code' => $village->code ?? null,
            'village_name' => $village->name ?? null,
            'kode_pos' => $kodePos,
        ];
    }

    /**
     * @param array<int, object> $rows
     * @param array<int, string> $candidates
     */
    private function findBestNameMatch(array $rows, array $candidates, float $lat, float $lng): ?object
    {
        $normalizedCandidates = [];
        foreach ($candidates as $candidate) {
            $n = $this->normalizeRegionName((string) $candidate);
            if ($n !== '') {
                $normalizedCandidates[] = $n;
            }
        }
        if (empty($normalizedCandidates)) {
            return null;
        }

        // Kumpulkan seluruh exact match (mis. KABUPATEN MALANG & KOTA MALANG) lalu pilih terdekat ke (lat, lng)
        foreach ($normalizedCandidates as $cand) {
            $exactMatches = [];
            foreach ($rows as $row) {
                $rowNorm = $this->normalizeRegionName((string) $row->name);
                if ($rowNorm === $cand) {
                    $exactMatches[] = $row;
                }
            }
            if (count($exactMatches) === 1) {
                return $exactMatches[0];
            }
            if (count($exactMatches) > 1) {
                return $this->findNearestRegion($exactMatches, $lat, $lng) ?? $exactMatches[0];
            }
        }

        // Substring match dengan tie-breaker jarak terdekat
        foreach ($normalizedCandidates as $cand) {
            $partialMatches = [];
            foreach ($rows as $row) {
                $rowNorm = $this->normalizeRegionName((string) $row->name);
                if (str_contains($rowNorm, $cand) || str_contains($cand, $rowNorm)) {
                    $partialMatches[] = $row;
                }
            }
            if (count($partialMatches) === 1) {
                return $partialMatches[0];
            }
            if (count($partialMatches) > 1) {
                return $this->findNearestRegion($partialMatches, $lat, $lng) ?? $partialMatches[0];
            }
        }

        return null;
    }

    /**
     * @param array<int, object> $rows
     */
    private function findNearestRegion(array $rows, float $lat, float $lng): ?object
    {
        $best = null;
        $bestDist = INF;

        foreach ($rows as $row) {
            $meta = $this->decodeMeta($row->meta ?? null);
            if (!$this->hasValidCoords($meta)) {
                continue;
            }
            $dist = $this->haversineKm($lat, $lng, (float) $meta['lat'], (float) $meta['long']);
            if ($dist < $bestDist) {
                $bestDist = $dist;
                $best = $row;
            }
        }

        return $best;
    }

    private function normalizeRegionName(string $name): string
    {
        $upper = strtoupper(trim($name));
        $aliases = [
            'EAST JAVA' => 'JAWA TIMUR',
            'CENTRAL JAVA' => 'JAWA TENGAH',
            'WEST JAVA' => 'JAWA BARAT',
            'SPECIAL CAPITAL REGION OF JAKARTA' => 'DKI JAKARTA',
            'SPECIAL REGION OF YOGYAKARTA' => 'DI YOGYAKARTA',
            'NORTH SUMATRA' => 'SUMATERA UTARA',
            'WEST SUMATRA' => 'SUMATERA BARAT',
            'SOUTH SUMATRA' => 'SUMATERA SELATAN',
            'SOUTH SULAWESI' => 'SULAWESI SELATAN',
            'NORTH SULAWESI' => 'SULAWESI UTARA',
            'EAST KALIMANTAN' => 'KALIMANTAN TIMUR',
            'WEST KALIMANTAN' => 'KALIMANTAN BARAT',
            'SOUTH KALIMANTAN' => 'KALIMANTAN SELATAN',
        ];
        if (isset($aliases[$upper])) {
            $upper = $aliases[$upper];
        }

        $upper = preg_replace('/\b(PROVINSI|KABUPATEN|KAB\.|KOTA|KECAMATAN|KEC\.|KELURAHAN|KEL\.|DESA)\b/u', '', $upper) ?? $upper;
        $upper = preg_replace('/[^A-Z0-9]+/u', ' ', $upper) ?? $upper;
        return trim($upper);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatRegionRow(object $row): array
    {
        $meta = $this->decodeMeta($row->meta ?? null);
        return [
            'code' => (string) $row->code,
            'name' => (string) $row->name,
            'latitude' => isset($meta['lat']) && is_numeric($meta['lat']) ? (float) $meta['lat'] : null,
            'longitude' => isset($meta['long']) && is_numeric($meta['long']) ? (float) $meta['long'] : null,
            'kode_pos' => isset($meta['pos']) ? (string) $meta['pos'] : null,
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function decodeMeta(mixed $meta): array
    {
        if (is_array($meta)) {
            return $meta;
        }
        if (is_string($meta) && $meta !== '') {
            $decoded = json_decode($meta, true);
            if (is_array($decoded)) {
                return $decoded;
            }
        }
        return [];
    }

    /**
     * @param array<string, mixed> $meta
     */
    private function hasValidCoords(array $meta): bool
    {
        return isset($meta['lat'], $meta['long'])
            && is_numeric($meta['lat'])
            && is_numeric($meta['long']);
    }

    public function haversineKm(float $lat1, float $lng1, float $lat2, float $lng2): float
    {
        $earthRadiusKm = 6371.0;
        $dLat = deg2rad($lat2 - $lat1);
        $dLng = deg2rad($lng2 - $lng1);

        $a = sin($dLat / 2) * sin($dLat / 2)
            + cos(deg2rad($lat1)) * cos(deg2rad($lat2))
            * sin($dLng / 2) * sin($dLng / 2);

        $c = 2 * atan2(sqrt($a), sqrt(1 - $a));
        return $earthRadiusKm * $c;
    }

    private function composeFullAddress(
        string $alamatJalan,
        string $nomorRumah,
        string $rtRw,
        string $patokan,
        string $villageName,
        string $districtName,
        string $cityName,
        string $provinceName,
        string $kodePos
    ): string {
        $parts = [$alamatJalan];
        if ($nomorRumah !== '') {
            $parts[] = "No. {$nomorRumah}";
        }
        if ($rtRw !== '') {
            $parts[] = "RT/RW {$rtRw}";
        }
        $parts[] = "Kel. {$villageName}";
        $parts[] = "Kec. {$districtName}";
        $parts[] = $cityName;
        $parts[] = $provinceName;
        if ($kodePos !== '') {
            $parts[] = $kodePos;
        }
        if ($patokan !== '') {
            $parts[] = "({$patokan})";
        }
        return implode(', ', array_filter($parts));
    }
}
