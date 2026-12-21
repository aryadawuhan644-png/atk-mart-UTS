<?php

namespace App\Services;

use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class ProductImageService
{
    /**
     * Normalisasi path gambar produk menjadi path relatif terhadap disk 'public'
     * (contoh: "produk/abc.webp"), mendukung data lama berawalan "/storage/".
     */
    public static function normalizePath(?string $path): ?string
    {
        if ($path === null) {
            return null;
        }

        $clean = trim(str_replace('\\', '/', $path));
        if ($clean === '') {
            return null;
        }

        $clean = ltrim($clean, '/');

        if (str_starts_with($clean, 'storage/')) {
            $clean = substr($clean, strlen('storage/'));
        } elseif (str_starts_with($clean, 'public/')) {
            $clean = substr($clean, strlen('public/'));
        }

        $clean = ltrim($clean, '/');

        if ($clean === '' || str_contains($clean, '..')) {
            return null;
        }

        return $clean;
    }

    /**
     * Mengembalikan path thumbnail relatif disk 'public' untuk gambar di folder "produk/".
     */
    public static function thumbPath(?string $path): ?string
    {
        $normalized = self::normalizePath($path);
        if ($normalized === null || !str_starts_with($normalized, 'produk/')) {
            return null;
        }

        $filename = substr($normalized, strlen('produk/'));
        if ($filename === '' || str_contains($filename, '/')) {
            return null;
        }

        return "produk/thumbs/{$filename}";
    }

    /**
     * URL relatif publik ("/storage/...") untuk ditampilkan di Web Admin.
     * Menggunakan thumbnail bila file fisiknya tersedia.
     */
    public static function publicUrl(?string $path, bool $preferThumb = false): ?string
    {
        $normalized = self::normalizePath($path);
        if ($normalized === null) {
            return null;
        }

        if ($preferThumb) {
            $thumb = self::thumbPath($normalized);
            if ($thumb !== null && Storage::disk('public')->exists($thumb)) {
                return '/storage/' . $thumb;
            }
        }

        return '/storage/' . $normalized;
    }

    /**
     * Menghapus file gambar utama dan thumbnail (jika ada) pada disk 'public'
     * secara backward-compatible terhadap path lama berawalan "/storage/".
     */
    public static function deleteStoredImage(?string $path): void
    {
        $normalized = self::normalizePath($path);
        if ($normalized === null) {
            return;
        }

        $disk = Storage::disk('public');
        if ($disk->exists($normalized)) {
            $disk->delete($normalized);
        }

        $thumb = self::thumbPath($normalized);
        if ($thumb !== null && $disk->exists($thumb)) {
            $disk->delete($thumb);
        }
    }

    /**
     * Resize & kompres gambar utama (maks 1200 px) serta buat thumbnail (maks 500 px).
     * Mengembalikan path relatif disk 'public' (tanpa prefix "/storage/").
     *
     * @return array{main: string, thumb: string}
     */
    public function processAndStore(UploadedFile $file): array
    {
        $uuid = (string) Str::uuid();
        $useWebp = function_exists('imagewebp');
        $ext = $useWebp ? 'webp' : 'jpg';

        $mainRel = "produk/{$uuid}.{$ext}";
        $thumbRel = "produk/thumbs/{$uuid}.{$ext}";

        $raw = file_get_contents($file->getRealPath());
        $src = $raw !== false ? @imagecreatefromstring($raw) : false;

        if ($src === false) {
            $stored = Storage::disk('public')->putFile('produk', $file);
            if ($stored === false) {
                throw new \RuntimeException('Gagal menyimpan file gambar produk.');
            }
            return ['main' => $stored, 'thumb' => $stored];
        }

        try {
            $this->saveResized($src, 1200, $mainRel, $useWebp, 82);
            $this->saveResized($src, 500, $thumbRel, $useWebp, 78);
        } finally {
            imagedestroy($src);
        }

        return [
            'main' => $mainRel,
            'thumb' => $thumbRel,
        ];
    }

    private function saveResized($src, int $maxDim, string $relPath, bool $useWebp, int $quality): void
    {
        $w = imagesx($src);
        $h = imagesy($src);
        $scale = min(1.0, $maxDim / max(1, max($w, $h)));
        $nw = max(1, (int) round($w * $scale));
        $nh = max(1, (int) round($h * $scale));

        $dst = imagecreatetruecolor($nw, $nh);
        imagealphablending($dst, false);
        imagesavealpha($dst, true);
        imagecopyresampled($dst, $src, 0, 0, 0, 0, $nw, $nh, $w, $h);

        ob_start();
        if ($useWebp) {
            imagewebp($dst, null, $quality);
        } else {
            imagejpeg($dst, null, $quality);
        }
        $bytes = ob_get_clean();
        imagedestroy($dst);

        if ($bytes === false || !Storage::disk('public')->put($relPath, $bytes)) {
            throw new \RuntimeException("Gagal menulis file gambar ke storage: {$relPath}");
        }
    }
}
