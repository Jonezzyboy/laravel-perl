use Illuminate;

Route::get('/', sub { view('welcome') })->name('home');

Route::get('/users', 'UserController@index')->name('users.index');
