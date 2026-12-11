<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

class UpdateStoreLocationRequest extends FormRequest
{
    public function authorize(): bool
    {
        $user = $this->user();
        return $user !== null && ($user->role ?? '') === 'pengelola';
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'nama_toko' => ['required', 'string', 'max:150'],
            'province_code' => ['required', 'string', 'max:10'],
            'city_code' => ['required', 'string', 'max:10'],
            'district_code' => ['required', 'string', 'max:12'],
            'village_code' => ['required', 'string', 'max:15'],
            'kode_pos' => ['nullable', 'string', 'max:10'],
            'alamat_jalan' => ['required', 'string', 'max:255'],
            'nomor_rumah' => ['nullable', 'string', 'max:30'],
            'rt_rw' => ['nullable', 'string', 'max:20'],
            'patokan' => ['nullable', 'string', 'max:255'],
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
            'max_delivery_distance_km' => ['required', 'numeric', 'min:0.1', 'max:500'],
        ];
    }

    /**
     * @return array<string, string>
     */
    public function messages(): array
    {
        return [
            'nama_toko.required' => 'Nama toko wajib diisi.',
            'province_code.required' => 'Provinsi wajib dipilih.',
            'city_code.required' => 'Kota/Kabupaten wajib dipilih.',
            'district_code.required' => 'Kecamatan wajib dipilih.',
            'village_code.required' => 'Kelurahan/Desa wajib dipilih.',
            'alamat_jalan.required' => 'Alamat jalan wajib diisi.',
            'latitude.required' => 'Koordinat latitude wajib ditentukan pada peta.',
            'latitude.between' => 'Latitude harus berada pada rentang -90 sampai 90.',
            'longitude.required' => 'Koordinat longitude wajib ditentukan pada peta.',
            'longitude.between' => 'Longitude harus berada pada rentang -180 sampai 180.',
            'max_delivery_distance_km.required' => 'Batas maksimal jarak pengiriman wajib diisi.',
            'max_delivery_distance_km.numeric' => 'Batas maksimal jarak pengiriman harus berupa angka.',
            'max_delivery_distance_km.min' => 'Batas maksimal jarak pengiriman minimal 0.1 km.',
            'max_delivery_distance_km.max' => 'Batas maksimal jarak pengiriman maksimal 500 km.',
        ];
    }
}
