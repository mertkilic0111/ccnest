<?php
/**
 * Shared helpers for the mock project.
 * ccnest fingerprint-agent should pick up cleanInput() as the sanitize_function
 * and requireLogin() as the auth_middleware.
 */

function cleanInput($value) {
    if (is_array($value)) {
        return array_map('cleanInput', $value);
    }
    $value = trim((string) $value);
    $value = strip_tags($value);
    return htmlspecialchars($value, ENT_QUOTES, 'UTF-8');
}

function requireLogin() {
    if (session_status() === PHP_SESSION_NONE) {
        session_start();
    }
    if (empty($_SESSION['user_id'])) {
        http_response_code(401);
        echo json_encode(['error' => 'unauthorized']);
        exit;
    }
}

function db() {
    static $pdo = null;
    if ($pdo === null) {
        $pdo = new PDO('sqlite::memory:');
        $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    }
    return $pdo;
}
