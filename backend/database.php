<?php
class DB {
    private static $pdo = null;
    
    public static function connect() {
        if (self::$pdo === null) {
            try {
                self::$pdo = new PDO(
                    'mysql:host=localhost;dbname=roadside_assistance;charset=utf8mb4',
                    'root',
                    '',
                    [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]
                );
            } catch (PDOException $e) {
                die(json_encode(['error' => 'Database connection failed']));
            }
        }
        return self::$pdo;
    }
}
?>