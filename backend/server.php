<?php

$publicPath = getcwd();
$uri = urldecode(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?? '');

// Fast-path untuk endpoint gambar produk /api/produk/{id}/gambar
// Melayani gambar dalam 1ms langsung tanpa booting framework & tanpa memblokir thread tunggal PHP.
if (preg_match('#^/api/produk/(\d+)/gambar$#', $uri, $matches)) {
    $prodId = (string) $matches[1];
    $baseDir = dirname($publicPath);
    $jsonPath = $baseDir . '/storage/framework/product_images.json';
    if (file_exists($jsonPath)) {
        $imgMap = json_decode(file_get_contents($jsonPath), true);
        if (is_array($imgMap) && isset($imgMap[$prodId])) {
            $relPath = ltrim(str_replace('\\', '/', (string) $imgMap[$prodId]), '/');
            if (str_starts_with($relPath, 'storage/')) {
                $relPath = substr($relPath, strlen('storage/'));
            } elseif (str_starts_with($relPath, 'public/')) {
                $relPath = substr($relPath, strlen('public/'));
            }
            $storageRoot = realpath($baseDir . '/storage/app/public');
            $fullPath = ($relPath !== '' && !str_contains($relPath, '..'))
                ? realpath($baseDir . '/storage/app/public/' . $relPath)
                : false;
            $inStorageRoot = $storageRoot !== false
                && $fullPath !== false
                && str_starts_with(strtolower($fullPath), strtolower($storageRoot . DIRECTORY_SEPARATOR));
            if ($inStorageRoot && is_file($fullPath)) {
                $origin = $_SERVER['HTTP_ORIGIN'] ?? '*';
                header("Access-Control-Allow-Origin: {$origin}");
                header('Access-Control-Allow-Methods: GET, OPTIONS');
                header('Access-Control-Allow-Headers: *');
                header('Vary: Origin');

                $mtime = filemtime($fullPath);
                $size = filesize($fullPath);
                $etag = sprintf('"%x-%x"', $mtime, $size);
                header("ETag: {$etag}");
                header('Cache-Control: public, max-age=86400, must-revalidate');

                $ifNoneMatch = $_SERVER['HTTP_IF_NONE_MATCH'] ?? '';
                if ($ifNoneMatch && trim($ifNoneMatch, '"') === trim($etag, '"')) {
                    http_response_code(304);
                    exit;
                }

                $ext = strtolower(pathinfo($fullPath, PATHINFO_EXTENSION));
                $mime = match($ext) {
                    'jpg', 'jpeg' => 'image/jpeg',
                    'png' => 'image/png',
                    'webp' => 'image/webp',
                    'gif' => 'image/gif',
                    default => mime_content_type($fullPath) ?: 'application/octet-stream',
                };
                header("Content-Type: {$mime}");
                header("Content-Length: {$size}");
                if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'HEAD') {
                    readfile($fullPath);
                }
                exit;
            }
        }
    }
}

if ($uri !== '/' && file_exists($publicPath.$uri)) {
    if (str_starts_with($uri, '/storage/')) {
        $storagePath = realpath($publicPath.'/storage');
        $filePath = realpath($publicPath.$uri);
        $storagePrefix = $storagePath === false
            ? ''
            : strtolower($storagePath.DIRECTORY_SEPARATOR);

        if (
            $filePath !== false
            && is_file($filePath)
            && $storagePrefix !== ''
            && str_starts_with(strtolower($filePath), $storagePrefix)
        ) {
            $origin = $_SERVER['HTTP_ORIGIN'] ?? '';

            if (preg_match('/^http:\/\/(?:localhost|127\.0\.0\.1)(?::\d+)?$/D', $origin)) {
                header("Access-Control-Allow-Origin: {$origin}");
                header('Vary: Origin');
            }

            $contentType = mime_content_type($filePath);
            header('Content-Type: '.($contentType ?: 'application/octet-stream'));

            $contentLength = filesize($filePath);
            if ($contentLength !== false) {
                header('Content-Length: '.$contentLength);
            }

            if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'HEAD') {
                readfile($filePath);
            }

            exit;
        }
    }

    return false;
}

require_once $publicPath.'/index.php';
