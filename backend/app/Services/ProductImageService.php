<?php

namespace App\Services;

use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class ProductImageService
{
    /**
     * Resize & kompres gambar utama (maks 1200 px) serta buat thumbnail (maks 500 px).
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
            return ['main' => '/storage/' . $stored, 'thumb' => '/storage/' . $stored];
        }

        $this->saveResized($src, 1200, $mainRel, $useWebp, 82);
        $this->saveResized($src, 500, $thumbRel, $useWebp, 78);
        imagedestroy($src);

        return [
            'main' => '/storage/' . $mainRel,
            'thumb' => '/storage/' . $thumbRel,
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

        if ($bytes !== false) {
            Storage::disk('public')->put($relPath, $bytes);
        }
    }
}
