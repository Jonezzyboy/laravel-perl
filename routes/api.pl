use Illuminate;

Route::prefix('api')->name('api.')->group(sub {
    Route::get('/users', 'Api::UserController@index')->name('users.index');
    Route::get('/users/{id}', 'Api::UserController@show')->name('users.show');
    Route::post('/users', 'Api::UserController@store')->middleware('auth')->name('users.store');
});
