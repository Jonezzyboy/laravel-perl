package Illuminate::Database::Query;
use strict;
use warnings;
use Carp 'croak';

my %OPERATORS = map { $_ => 1 } ('=', '!=', '<>', '<', '>', '<=', '>=', 'like', 'not like');

sub new {
    my ($class, $dbh, $table, $model) = @_;
    return bless { dbh => $dbh, table => $table, model => $model, wheres => [], bindings => [], orders => [] }, $class;
}

sub where {
    my ($self, $column, @rest) = @_;
    if (ref $column eq 'HASH') {
        $self->where($_, $column->{$_}) for sort keys %$column;
        return $self;
    }
    my ($operator, $value) = @rest == 1 ? ('=', $rest[0]) : @rest;
    croak "Invalid operator [$operator]" unless $OPERATORS{ lc $operator };
    my $wrapped = $self->_wrap($column);
    if (defined $value) {
        push @{ $self->{wheres} },   "$wrapped $operator ?";
        push @{ $self->{bindings} }, $value;
    } else {
        croak "Cannot compare NULL with [$operator]" unless $operator =~ /^(?:=|!=|<>)$/;
        push @{ $self->{wheres} }, $operator eq '=' ? "$wrapped IS NULL" : "$wrapped IS NOT NULL";
    }
    return $self;
}

sub where_in {
    my ($self, $column, $values) = @_;
    push @{ $self->{wheres} }, @$values ? $self->_wrap($column) . ' IN (' . join(', ', ('?') x @$values) . ')' : '0 = 1';
    push @{ $self->{bindings} }, @$values;
    return $self;
}

sub order_by {
    my ($self, $column, $direction) = @_;
    push @{ $self->{orders} }, $self->_wrap($column) . (lc($direction // '') eq 'desc' ? ' DESC' : ' ASC');
    return $self;
}

sub limit  { $_[0]{limit}  = int $_[1]; $_[0] }
sub offset { $_[0]{offset} = int $_[1]; $_[0] }

sub get {
    my $self = shift;
    my $rows = $self->{dbh}->selectall_arrayref($self->_select('*'), { Slice => {} }, @{ $self->{bindings} });
    return $self->{model} ? [ map { $self->{model}->new_from_db($_) } @$rows ] : $rows;
}

sub first  { $_[0]->limit(1)->get->[0] }
sub count  { my $self = shift; ($self->{dbh}->selectrow_array($self->_select('COUNT(*)'), undef, @{ $self->{bindings} }))[0] }
sub exists { $_[0]->count > 0 }

sub pluck {
    my ($self, $column) = @_;
    return $self->{dbh}->selectcol_arrayref($self->_select($self->_wrap($column)), undef, @{ $self->{bindings} });
}

sub find {
    my ($self, $id) = @_;
    return $self->where($self->{model} ? $self->{model}->primary_key : 'id', $id)->first;
}

sub find_or_fail {
    my ($self, $id) = @_;
    return $self->find($id) // do {
        require Illuminate::Http::Exception;
        Illuminate::Http::Exception->throw(status => 404);
    };
}

sub insert {
    my ($self, $values) = @_;
    my @columns = sort keys %$values;
    my $sql = sprintf 'INSERT INTO %s (%s) VALUES (%s)', $self->_wrap($self->{table}),
        join(', ', map { $self->_wrap($_) } @columns), join(', ', ('?') x @columns);
    $self->{dbh}->do($sql, undef, @$values{@columns});
    return $self->{dbh}->last_insert_id(undef, undef, $self->{table}, undef);
}

sub update {
    my ($self, $values) = @_;
    my @columns = sort keys %$values;
    my $sql = sprintf 'UPDATE %s SET %s%s', $self->_wrap($self->{table}),
        join(', ', map { $self->_wrap($_) . ' = ?' } @columns), $self->_where;
    return 0 + $self->{dbh}->do($sql, undef, @$values{@columns}, @{ $self->{bindings} });
}

sub delete {
    my $self = shift;
    return 0 + $self->{dbh}->do('DELETE FROM ' . $self->_wrap($self->{table}) . $self->_where, undef, @{ $self->{bindings} });
}

sub _select {
    my ($self, $columns) = @_;
    my $sql = "SELECT $columns FROM " . $self->_wrap($self->{table}) . $self->_where;
    $sql .= ' ORDER BY ' . join(', ', @{ $self->{orders} }) if @{ $self->{orders} };
    $sql .= " LIMIT $self->{limit}"   if defined $self->{limit};
    $sql .= " OFFSET $self->{offset}" if defined $self->{offset};
    return $sql;
}

sub _where { @{ $_[0]{wheres} } ? ' WHERE ' . join(' AND ', @{ $_[0]{wheres} }) : '' }

sub _wrap {
    my ($self, $identifier) = @_;
    croak "Invalid identifier [$identifier]" unless $identifier =~ /^\w+(?:\.\w+)?$/;
    return join '.', map { $self->{dbh}->quote_identifier($_) } split /\./, $identifier;
}

1;
