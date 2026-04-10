<?php
require_once __DIR__ . '/../lib/func.php';

requireLogin();

$payload = cleanInput($_POST);

$stmt = db()->prepare('INSERT INTO audit_log (action, payload) VALUES (?, ?)');
$stmt->execute(['sessions_create', json_encode($payload)]);

echo json_encode([
    'ok'     => true,
    'action' => 'sessions_create',
    'echo'   => $payload,
]);
