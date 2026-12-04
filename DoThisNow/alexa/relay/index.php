<?php
// Do This Now relay for Alexa. The phone POSTs a locked (AES-GCM) snapshot,
// and the Alexa skill GETs it. Both send the secret token in X-DTN-Token
// (not Authorization, which Bluehost's PHP setup can drop). The relay never
// sees the encryption key, so what it stores can't be read here.
//
// Files: config.php (made by alexa/tools/setup.mjs, never committed) holds
// the token's SHA-256. Snapshots go in data/, which .htaccess locks.

header('Cache-Control: no-store');
header('X-Robots-Tag: noindex, nofollow');
header('Content-Type: application/json');

function reply($code, $body) {
    http_response_code($code);
    echo json_encode($body);
    exit;
}

$configFile = __DIR__ . '/config.php';
if (!is_file($configFile)) reply(500, ['error' => 'not set up']);
$config = require $configFile;
$expected = $config['token_sha256'] ?? '';

$token = $_SERVER['HTTP_X_DTN_TOKEN'] ?? '';
if ($expected === '' || $token === '' || !hash_equals($expected, hash('sha256', $token))) {
    // A little wait makes guessing slow.
    usleep(300000);
    reply(403, ['error' => 'no']);
}

$dir = __DIR__ . '/data';
if (!is_dir($dir)) mkdir($dir, 0700);
$file = $dir . '/snapshot.bin';
$max = 2 * 1024 * 1024;

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
if ($method === 'POST' || $method === 'PUT') {
    $body = file_get_contents('php://input', false, null, 0, $max + 1);
    if ($body === false || strlen($body) < 29) reply(400, ['error' => 'empty']);
    if (strlen($body) > $max) reply(413, ['error' => 'too big']);
    $tmp = $file . '.tmp';
    if (file_put_contents($tmp, $body, LOCK_EX) === false || !rename($tmp, $file)) {
        reply(500, ['error' => 'could not save']);
    }
    reply(200, ['ok' => true, 'bytes' => strlen($body), 'at' => time()]);
}

if ($method === 'GET') {
    if (!is_file($file)) reply(404, ['error' => 'no snapshot yet']);
    header('Content-Type: application/octet-stream');
    header('X-DTN-Saved-At: ' . filemtime($file));
    readfile($file);
    exit;
}

reply(405, ['error' => 'method']);
