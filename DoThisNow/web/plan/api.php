<?php
// Holds shared plans and the replies to them for Do This Now. Everything in a
// "box" is locked on the phone or in her browser, so this file, and anyone who
// can read the data folder, only ever sees scrambled text (see PlanBox.swift).
//
// Each request is a POST of one JSON object with "do":
//   share {key, id, expires, box}   the app puts up a plan
//   read  {id}                      the page asks for the plan and its replies
//   reply {id, rid, box}            the page sends a reply
//   take  {key, id}                 the app picks up replies
//   stop  {key, id}                 the app takes the plan down
// The first app to share claims this page: only that key can share after that.
// To start over (a new phone, say), delete data/owner.txt.
declare(strict_types=1);

const PLAN_MAX = 100000;      // characters in a locked plan
const REPLY_MAX = 8000;       // characters in a locked reply
const REPLIES_MAX = 200;      // replies to one plan
const PLANS_MAX = 100;        // plans up at once
const LONGEST = 16 * 86400;   // the furthest ahead a plan may close
const GRACE = 14 * 86400;     // how long replies wait for the app after it closes

header('Content-Type: application/json');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');

function answer(int $status, array $body): void {
    http_response_code($status);
    echo json_encode($body);
    exit;
}

function refuse(int $status, string $why): void {
    answer($status, ['error' => $why]);
}

$folder = getenv('PLAN_DATA') ?: __DIR__ . '/data';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') refuse(405, 'POST only');
$raw = (string) file_get_contents('php://input', false, null, 0, PLAN_MAX + 2000);
$ask = json_decode($raw, true);
if (!is_array($ask)) refuse(400, 'not JSON');

function field(string $name, string $pattern): string {
    global $ask;
    $value = $ask[$name] ?? null;
    if (!is_string($value) || !preg_match($pattern, $value)) refuse(400, "bad $name");
    return $value;
}

function box(int $max): string {
    $box = field('box', '~\A[A-Za-z0-9+/]{38,}={0,2}\z~');
    if (strlen($box) > $max) refuse(413, 'too long');
    return $box;
}

/** Lets only the app that claimed this page through. $claim: the first one may. */
function owner(bool $claim): void {
    global $folder;
    $mark = hash('sha256', field('key', '~\A[0-9a-f]{64}\z~'));
    $file = "$folder/owner.txt";
    if ($claim && ($new = @fopen($file, 'x'))) {
        fwrite($new, $mark);
        fclose($new);
        return;
    }
    if (!hash_equals(trim((string) @file_get_contents($file)), $mark)) refuse(403, 'not yours');
}

/** Opens a plan, holding it so two replies at once can't overwrite each other. */
function hold(string $file) {
    $handle = @fopen($file, 'r+');
    if (!$handle || !flock($handle, LOCK_EX)) refuse(404, 'no plan');
    $plan = json_decode((string) stream_get_contents($handle), true);
    if (!is_array($plan)) refuse(404, 'no plan');
    return [$handle, $plan];
}

function save($handle, array $plan): void {
    $text = json_encode($plan);
    rewind($handle);
    if (fwrite($handle, $text) !== strlen($text)) refuse(507, 'could not save');
    ftruncate($handle, strlen($text));
    fflush($handle);
}

$id = field('id', '~\A[0-9a-f]{32}\z~');
$file = "$folder/$id.json";
$now = time();

switch ($ask['do'] ?? '') {
    case 'share':
        $box = box(PLAN_MAX);
        $expires = $ask['expires'] ?? null;
        if (!is_int($expires) || $expires <= $now || $expires > $now + LONGEST) refuse(400, 'bad expires');
        owner(true);
        // Clears out plans nobody can use any more.
        $up = 0;
        foreach (glob("$folder/*.json") ?: [] as $old) {
            $held = json_decode((string) @file_get_contents($old), true);
            if (is_array($held) && $held['expires'] + GRACE < $now) @unlink($old); else $up++;
        }
        if ($up >= PLANS_MAX) refuse(429, 'too many plans');
        $new = @fopen($file, 'x');
        if (!$new) refuse(409, 'already there, or the data folder can’t be written');
        flock($new, LOCK_EX);
        save($new, ['expires' => $expires, 'box' => $box, 'replies' => []]);
        answer(200, ['ok' => true]);

    case 'read':
        [, $plan] = hold($file);
        if ($plan['expires'] <= $now) refuse(410, 'closed');
        answer(200, ['box' => $plan['box'], 'replies' => $plan['replies']]);

    case 'reply':
        $box = box(REPLY_MAX);
        $rid = field('rid', '~\A[0-9a-f]{16}\z~');
        [$handle, $plan] = hold($file);
        if ($plan['expires'] <= $now) refuse(410, 'closed');
        foreach ($plan['replies'] as $reply) {
            // Sent again after the answer got lost.
            if ($reply['id'] === $rid) answer(200, ['at' => $reply['at']]);
        }
        if (count($plan['replies']) >= REPLIES_MAX) refuse(429, 'too many replies');
        $plan['replies'][] = ['id' => $rid, 'at' => $now, 'box' => $box];
        save($handle, $plan);
        answer(200, ['at' => $now]);

    case 'take':
        owner(false);
        [, $plan] = hold($file);
        answer(200, ['replies' => $plan['replies']]);

    case 'stop':
        owner(false);
        @unlink($file);
        answer(200, ['ok' => true]);

    default:
        refuse(400, 'unknown request');
}
