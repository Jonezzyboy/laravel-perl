package Illuminate::Database::Connection;
use strict;
use warnings;
use DBI;
use Illuminate::Database::Query;

sub new {
    my ($class, %config) = @_;
    my $dbh = DBI->connect($config{dsn}, $config{username}, $config{password}, {
        RaiseError => 1, PrintError => 0, AutoCommit => 1, sqlite_unicode => 1,
    });
    $dbh->do('PRAGMA foreign_keys = ON') if $dbh->{Driver}{Name} eq 'SQLite';
    return bless { dbh => $dbh }, $class;
}

sub dbh       { $_[0]{dbh} }
sub table     { Illuminate::Database::Query->new($_[0]{dbh}, $_[1]) }
sub select    { my ($self, $sql, @bindings) = @_; $self->{dbh}->selectall_arrayref($sql, { Slice => {} }, @bindings) }
sub statement { my ($self, $sql, @bindings) = @_; $self->{dbh}->do($sql, undef, @bindings) }

sub transaction {
    my ($self, $callback) = @_;
    my $dbh = $self->{dbh};
    $dbh->begin_work;
    my @result = eval { $callback->($self) };
    if (my $error = $@) { $dbh->rollback; die $error }
    $dbh->commit;
    return wantarray ? @result : $result[0];
}

1;
