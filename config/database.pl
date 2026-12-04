use Illuminate;

return {
    dsn      => env('DB_DSN', 'dbi:SQLite:dbname=' . base_path('database', 'database.sqlite')),
    username => env('DB_USERNAME', ''),
    password => env('DB_PASSWORD', ''),
};
