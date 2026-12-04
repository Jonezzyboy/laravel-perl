# Laravel Perl

A Laravel-style web framework for Perl 5. The framework lives in `lib/Illuminate`, and the rest of the repo is an
application skeleton laid out like `laravel/laravel`. It needs only core Perl plus `DBI` and `DBD::SQLite`.

```sh
cp .env.example .env
./artisan migrate
./artisan serve            # http://127.0.0.1:8000
prove -l t/                # tests
```

For production, run `app.psgi` under any PSGI server, for example `plackup app.psgi`.

## Tour

**Routes** (`routes/*.pl`)

```perl
use Illuminate;

Route::get('/', sub { view('welcome') })->name('home');
Route::get('/users/{id}', 'UserController@show');          # or ['UserController', 'show']

Route::prefix('api')->middleware('auth')->name('api.')->group(sub {
    Route::post('/users', 'Api::UserController@store')->name('users.store');
});
```

Route parameters are passed to the action after the request: `sub show { my ($self, $request, $id) = @_ }`.
A string return value is sent as HTML. A hashref, arrayref or model is sent as JSON. A `response(...)` object
is sent as it is.

**Middleware** is an onion. Each layer receives `($request, $next, @params)`. Register global middleware with
`$app->middleware(...)` and aliases with `$app->alias_middleware(auth => ...)` in `bootstrap/app.pl`. Parameters
use the same syntax as Laravel: `'throttle:60,1'`.

**Container**: use `$app->bind`, `$app->singleton`, `$app->instance` and `app('name')`. An unbound class name
resolves itself. Service providers (`register`/`boot`) are listed in `bootstrap/app.pl`.

**Blade views** (`resources/views/*.blade.html`, where the name `users.index` maps to `users/index.blade.html`):
`{{ $escaped }}`, `{!! $raw !!}`, `{{-- comment --}}`, `@if/@elseif/@else/@endif`, `@unless`,
`@foreach($items as $item)`, `@for`, `@while`, `@php ... @endphp`, `@extends`, `@section/@endsection`,
`@yield('name', 'default')` and `@include('partial', { extra => 1 })`. Expressions are written in Perl.

**Database**: use `DB::table('users')->where('votes', '>', 100)->order_by('name')->get`, `DB::select($sql, @bind)`
and `DB::transaction(sub { ... })`.

**Models**

```perl
package App::Models::User;
use Illuminate;
use parent 'Illuminate::Database::Model';

sub fillable { qw(name email) }
sub hidden   { qw(password) }
sub posts    { $_[0]->has_many('App::Models::Post') }
```

`User->find($id)`, `User->find_or_fail($id)` (404), `User->create({...})`, `$user->name`, `$user->save`,
`$user->delete` and `$user->posts->get`. Created and updated timestamps are maintained automatically.

**Validation**: `$request->validate({ email => 'required|email|unique:users' })` returns only the validated
fields. On failure it responds with 422 and an `errors` object. Available rules are `required`, `string`,
`numeric`, `integer`, `email`, `min`, `max`, `in` and `unique`.

**Helpers**: `use Illuminate;` turns on `strict` and `warnings` and imports `app config env view response
redirect abort request route base_path e`.

**Artisan**: `serve`, `route:list`, `migrate` (runs `database/migrations/*.sql` in order) and
`make:controller|model|middleware|provider`.

## Not included

Sessions, CSRF protection, cookies, authentication guards, queues, events, caching, `Route::resource`,
eager loading and a schema builder.
